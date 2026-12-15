-- Personal tree on the server: the buyPerk command and the playerState message. The rules are in core/PlayerTree.lua.
--   buyPerk {perkId, category, lifeId}   -> playerState, or notify("rejected", {reason, perkId}) and nothing changes
--   playerState {points, spentPoints, perks, view, levelCosts, combatCategory, maxTierParticipated, mutations,
--     rejectionEffects, sickHours, lifeId, effects}. mutations and rejectionEffects: {[id] = true}; sickHours: in-game hours left
--     of the sickness of a rejection, or nil
-- The state is sent on requestSync, after a purchase, whenever State.changed(username) says the record changed and, in the loop of
-- 10 s of PlayerEffects, when it is no longer what that client was told (an admin changed a sandbox option).
if isClient() then return end

local Catalog = require "PlagueGenetics/Catalog"
local Commands = require "PlagueGenetics/Commands"
local Config = require "PlagueGenetics/Config"
local Effects = require "PlagueGenetics/core/Effects"
local Init = require "PlagueGenetics/Init"
local Net = require "PlagueGenetics/Net"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local PlayerTree = require "PlagueGenetics/core/PlayerTree"
local Sickness = require "PlagueGenetics/Sickness"
local State = require "PlagueGenetics/State"
local Tables = require "PlagueGenetics/core/Tables"
local World = require "PlagueGenetics/World"

local PlayerTreeServer = {}

-- Config.get() does not know the API: the server says which one it runs.
local function config()
    local cfg, api = Config.get(), Init.getApi()
    cfg.apiVersion = api and api.VERSION or 1
    return cfg
end

-- What the client needs to draw the tree, and in effects what it applies itself (Effects.forClient; {} without perks).
-- Tables are copied: in single player the client gets the very same table the server holds.
function PlayerTreeServer.stateOf(pdata, cfg)
    cfg = cfg or config()
    return {
        points = pdata.points, spentPoints = pdata.spentPoints, perks = Tables.copy(pdata.perks),
        view = PlayerTree.view(pdata, cfg, Catalog), levelCosts = Tables.copy(cfg.levelCosts),
        combatCategory = pdata.combatCategory, maxTierParticipated = pdata.maxTierParticipated,
        mutations = Tables.copy(pdata.mutations), rejectionEffects = Tables.copy(pdata.rejectionEffects),
        sickHours = Sickness.hoursLeft(pdata), lifeId = pdata.lifeId,
        effects = Effects.forClient(Effects.forPlayer(pdata, Catalog, cfg)),
    }
end

local told = {} -- [username] = the last state sent to him

local function tell(player, state)
    told[player:getUsername()] = state
    Net.send(player, "playerState", state)
end

function PlayerTreeServer.send(player) tell(player, PlayerTreeServer.stateOf(State.player(player:getUsername()))) end

-- Who has not asked for his state yet gets it when he does.
PlayerEffects.onPass("state of the window", function(player)
    local username = player:getUsername()
    if not told[username] then return end
    local state = PlayerTreeServer.stateOf(State.player(username))
    if not Tables.same(state, told[username]) then tell(player, state) end
end)

-- Who comes back starts with nothing: he asks for his state when he is in the world.
PlayerEffects.afterPass("forgetting who left", function(here)
    local gone = {}
    for username in pairs(told) do if not here[username] then gone[#gone + 1] = username end end
    for i = 1, #gone do told[gone[i]] = nil end
end)

-- The id is echoed only when it is a perk: the client never gets its own garbage back.
local function reject(player, reason, perkId)
    local known = type(perkId) == "string" and Catalog.perk(perkId) and perkId or nil
    Net.notify(player, "rejected", { reason = reason, perkId = known })
end

Commands.register("buyPerk", function(player, args)
    local pdata = State.player(player:getUsername())
    if player:isDead() then return reject(player, "dead", args.perkId) end
    if args.lifeId ~= pdata.lifeId then return reject(player, "stale", args.perkId) end -- a request of a previous character
    local ok, reason = PlayerTree.buy(pdata, args.perkId, args.category, config(), Catalog)
    if not ok then return reject(player, reason, args.perkId) end
    World.guard("effects of " .. player:getUsername(), PlayerEffects.apply)(player, pdata)
    PlayerTreeServer.send(player)
end)

State.onChanged(function(username)
    local player = World.playerNamed(username)
    if player then PlayerTreeServer.send(player) end
end)

return PlayerTreeServer
