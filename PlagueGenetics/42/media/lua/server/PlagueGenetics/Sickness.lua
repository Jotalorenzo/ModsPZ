-- The sickness of a rejected injection: nausea and bad stamina until pdata.sickness.untilHour (in-game hours of the world).
-- The stamina comes from Catalog.sickness through PlayerEffects. The nausea is the game's food sickness, never let under a number
-- that gives the "nauseous" moodle and takes no health away.
--   pdata.sickness = {untilHour, base, left}: base = the sickness the character would have by himself, which goes on underneath
--   and is what remains at the end; left = what the last pass wrote. Saved, so a reconnection or a restart goes on from there.
--   pdata.nausea = {base, left}: the same two of a sickness that a reset took away before its nausea was.
if isClient() then return end

local Config = require "PlagueGenetics/Config"
local Effects = require "PlagueGenetics/core/Effects"
local Init = require "PlagueGenetics/Init"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local Sickness = {}

local nauseous = {} -- [username] = {player, base, left}: whose nausea is ours right now

local function now() return getGameTime():getWorldAgeHours() end

function Sickness.start(username)
    local pdata = State.player(username)
    pdata.sickness = pdata.sickness or pdata.nausea or {}
    pdata.nausea = nil
    pdata.sickness.untilHour = now() + Config.get().rejectionSicknessDays * 24
    State.changed(username)
end

-- In-game hours left, rounded up, or nil.
function Sickness.hoursLeft(pdata)
    return pdata.sickness and math.max(1, math.ceil(pdata.sickness.untilHour - now())) or nil
end

-- The first pass of a character begins from what was saved.
local function follow(player, sickness, nausea)
    local username, stats = player:getUsername(), player:getStats()
    local mine = nauseous[username]
    if not mine or mine.player ~= player then mine = { player = player, base = sickness.base, left = sickness.left } end
    local actual, value = stats:get(CharacterStat.FOOD_SICKNESS), nil
    mine.base, value = Effects.floor(mine.base, mine.left, actual, nausea)
    if value ~= actual then stats:set(CharacterStat.FOOD_SICKNESS, value) end
    mine.left, nauseous[username] = value, mine
    sickness.base, sickness.left = mine.base, mine.left
end

-- It is over, or the record was wiped: only what the character had by himself remains.
-- saved: what was written down of it, for when this server has not followed that character.
local function release(player, saved)
    local username = player:getUsername()
    local mine = nauseous[username]
    nauseous[username] = nil
    if not mine or mine.player ~= player then mine = saved end
    if not mine then return end
    local stats = player:getStats()
    local base = Effects.floor(mine.base, mine.left, stats:get(CharacterStat.FOOD_SICKNESS), 0)
    stats:set(CharacterStat.FOOD_SICKNESS, base)
end

function Sickness.check(player)
    local username = player:getUsername()
    local pdata = State.player(username)
    local sickness = pdata.sickness
    if not sickness then
        local saved = pdata.nausea
        pdata.nausea = nil
        return release(player, saved)
    end
    local hour, longest = now(), Config.get().rejectionSicknessDays * 24
    sickness.untilHour = math.min(sickness.untilHour, hour + longest) -- the clock was set back, or the option shortened
    if hour < sickness.untilHour then return follow(player, sickness, PlayerEffects.of(username).nausea) end
    if not nauseous[username] and sickness.base then follow(player, sickness, 0) end -- it ended while he was away
    pdata.sickness = nil
    release(player)
    State.changed(username)
end

PlayerEffects.onPass("sickness", Sickness.check)
PlayerEffects.afterPass("sickness of who left", function(here)
    local gone = {}
    for username in pairs(nauseous) do if not here[username] then gone[#gone + 1] = username end end
    for i = 1, #gone do nauseous[gone[i]] = nil end
end)

-- It dies with the character.
function Sickness.onDeath(character)
    if not instanceof(character, "IsoPlayer") then return end
    local username = character:getUsername()
    local pdata = username and State.get().players[username]
    if not pdata then return end
    pdata.sickness, pdata.nausea, nauseous[username] = nil, nil, nil
end

Init.onReady(function() Events.OnCharacterDeath.Add(World.guard("death", Sickness.onDeath)) end)

return Sickness
