-- Workshop: building faster inside the area. A simulation, see core/BuildTime.lua: the server works out the time in Java, with the
-- level of Carpentry of the player, right after it makes the building object (ISBuildIsoEntity:new) and in the same tick. So the
-- level is another one from then until the next OnTick. Only that number changes: no experience, nothing is sent to anybody. The
-- client's bar follows the time that the server sends.
--
-- The level must not outlive that tick. Each raised level is an entry {player, level, raised}, and each is put back in its own
-- guarded call, taken off the list first (so one that fails neither keeps the others raised nor is tried again), and only if the
-- level is still the raised one: a change made meanwhile (a level gained, an admin) is kept. It is put back on the next OnTick,
-- before another building by the same player, when the character dies (OnCharacterDeath, which fires on a dedicated server) and on
-- OnSave (it exists in the game's event list; that it fires on a dedicated server is not verified).
-- Remaining risk, closed after the fact: there is no server-side event for a player who disconnects (OnDisconnect is client only),
-- and the game may save the player in the very tick of the building, before OnTick, with the raised level. So while a level is
-- raised the real one is also written in the server state (raisedLevels[username] = {level, raised}, saved with the world) and
-- cleared when it is put back. If an entry is still there when the player asks for his sync (Commands.onSync, when his character
-- appears), the level is put back if it still equals the raised one, and the entry is cleared.
-- The position that decides the speed is the player's: ISBuildIsoEntity:new(character, objectInfo, nSprite, containers, logic)
-- is not given the square of the building (that only arrives with :create, after the time is worked out).
if isClient() then return end

local BaseEffects = require "PlagueGenetics/BaseEffects"
local BuildTime = require "PlagueGenetics/core/BuildTime"
local Init = require "PlagueGenetics/Init"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"
local Commands = require "PlagueGenetics/Commands"

local raised = {} -- list of {player, level, raised}

local function pending()
    local s = State.get()
    s.raisedLevels = s.raisedLevels or {}
    return s.raisedLevels
end

local function restoreOne(entry)
    pending()[entry.player:getUsername()] = nil -- first: whatever happens next, it is not tried from the state again
    if entry.player:getPerkLevel(Perks.Woodwork) == entry.raised then
        entry.player:setPerkLevelDebug(Perks.Woodwork, entry.level)
    end
end
local guardedRestore = World.guard("the level of who builds", restoreOne)

-- Of everybody, or only of `player`.
local function restore(player)
    if #raised == 0 then return end
    local list, kept = raised, {}
    raised = {}
    for i = 1, #list do
        if player == nil or list[i].player == player then guardedRestore(list[i]) else kept[#kept + 1] = list[i] end
    end
    raised = kept
end

local hurry = World.guard("building faster", function(player)
    if not instanceof(player, "IsoPlayer") then return end
    local speed = BaseEffects.buildSpeedAt(player:getX(), player:getY())
    if speed <= 1 then return end
    local level = player:getPerkLevel(Perks.Woodwork)
    local to = BuildTime.levelFor(level, player:hasTrait(CharacterTrait.HANDY), speed)
    if to == level then return end
    raised[#raised + 1] = { player = player, level = level, raised = to }
    pending()[player:getUsername()] = { level = level, raised = to }
    player:setPerkLevelDebug(Perks.Woodwork, to)
end)

-- The player appears (or comes back) with a level that was saved while raised.
local function afterSave(player)
    local username = player:getUsername()
    restore(player)
    local entry = pending()[username]
    if not entry then return end
    pending()[username] = nil
    if player:getPerkLevel(Perks.Woodwork) == entry.raised then player:setPerkLevelDebug(Perks.Woodwork, entry.level) end
end

Init.onReady(function()
    Commands.onSync("the level of who builds", afterSave)
    if isServer() then
        Events.OnTick.Add(function() restore() end)
        Events.OnCharacterDeath.Add(function(character) restore(character) end)
        Events.OnSave.Add(function() restore() end)
        World.wrap("ISBuildIsoEntity", "new", function(original, self, character, ...)
            restore(character) -- two buildings in one tick
            local result = original(self, character, ...)
            hurry(character)
            return result
        end)
    else
        World.wrap("ISBuildAction", "new", function(original, self, character, ...)
            local action = original(self, character, ...)
            action.maxTime = action.maxTime / BaseEffects.buildSpeedAt(character:getX(), character:getY())
            return action
        end)
    end
end)
