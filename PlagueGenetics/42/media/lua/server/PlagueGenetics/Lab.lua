-- The laboratory on the server: making an injection next to a station of PlagueHearts, and injecting it. Both are called from
-- complete() of their timed actions, which the server runs and times by itself. The rules are in core/Mutations.lua.
--   refusals: notify("rejected", {reason, lab = true}) to who did it; nothing is spent
--   injected: playerState and notify("mutation", {mutId, username}) to the one injected (username: who did it, nil if he himself),
--             notify("injected", {mutId, username}) to who injected another, notify("rejection", {outcome, effectId}) if there was one
if isClient() then return end

local Catalog = require "PlagueGenetics/Catalog"
local Config = require "PlagueGenetics/Config"
local Init = require "PlagueGenetics/Init"
local Items = require "PlagueGenetics/Items"
local LabItems = require "PlagueGenetics/LabItems"
local Mutations = require "PlagueGenetics/core/Mutations"
local Net = require "PlagueGenetics/Net"
local Sickness = require "PlagueGenetics/Sickness"
local State = require "PlagueGenetics/State"
local TraitEffects = require "PlagueGenetics/TraitEffects"
local World = require "PlagueGenetics/World"

local Lab = {}

local function refuse(player, reason)
    Net.notify(player, "rejected", { reason = reason, lab = true })
    return false
end

-- Only for servers with version 1 of the API, which does not know its stations: looks for their object.
local function stationAround(player, range)
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    for sx = x - range, x + range do
        for sy = y - range, y + range do
            local square = World.square(sx, sy, z)
            local objects = square and square:getObjects()
            for i = 0, (objects and objects:size() or 0) - 1 do
                if objects:get(i):getName() == LabItems.STATION then return true end
            end
        end
    end
    return false
end

function Lab.nearStation(player)
    local api, range = Init.getApi(), Config.get().labRange
    if api and api.VERSION >= 2 then return api.isNearLabStation(player, range) end
    return stationAround(player, range)
end

-- Takes away that many of each type, or nothing: if one resists, those already taken go back. list = {{type, count}}.
local function spend(inventory, list)
    local chosen, taken = {}, {}
    for _, entry in ipairs(list) do
        local items = inventory:getAllTypeRecurse(entry[1])
        for i = 0, entry[2] - 1 do chosen[#chosen + 1] = items:get(i) end
    end
    for i = 1, #chosen do
        World.guard("taking a material", Items.take)(chosen[i])
        if chosen[i]:getContainer() ~= nil then
            for k = 1, #taken do Items.give(inventory, taken[k]) end
            return false
        end
        taken[i] = chosen[i]
    end
    return true
end

function Lab.synthesize(player, mutId)
    if player:isDead() then return refuse(player, "dead") end
    if not Catalog.mutation(mutId) then return refuse(player, "unknown") end
    if not Lab.nearStation(player) then return refuse(player, "no_station") end
    local cfg, inventory = Config.get(), player:getInventory()
    local missing = Mutations.missing(LabItems.carried(inventory), cfg)
    if missing then return refuse(player, missing) end
    local injection = Items.injection(mutId) -- made first: if the game cannot, nothing has been spent
    local cost = { { LabItems.FRAGMENT, cfg.mutationFragments }, { LabItems.TISSUE, cfg.mutationTissue }, { LabItems.SYRINGE, 1 } }
    if not spend(inventory, cost) then return refuse(player, "other") end
    Items.give(inventory, injection)
    World.log(player:getUsername() .. " synthesized " .. mutId)
    return true
end

-- The rejection effects that are nothing but a trait this character already had (or had before a perk took it away).
local function pointless(target, pdata)
    local skip = {}
    for _, rejection in ipairs(Catalog.rejectionEffects) do
        for _, id in ipairs(rejection.unless or {}) do
            if TraitEffects.had(target, pdata, id) then skip[rejection.id] = true end
        end
    end
    return skip
end

local function distance(a, b)
    if math.floor(a:getZ()) ~= math.floor(b:getZ()) then return math.huge end
    local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

-- lifeId: the one `user` believes to have (core/PlayerTree.lua has the same rule). targetLifeId: the one of the target when the
-- action began, if it is known. Nothing here waits for anything, so two requests never see the same item or the same free place.
function Lab.inject(user, target, mutId, lifeId, targetLifeId)
    if user:isDead() then return refuse(user, "dead") end
    if not Catalog.mutation(mutId) then return refuse(user, "unknown") end
    if not target or not instanceof(target, "IsoPlayer") or World.playerNamed(target:getUsername()) ~= target then return refuse(user, "range") end
    local cfg, from, to = Config.get(), user:getUsername(), target:getUsername()
    local pdata = State.player(to)
    local sameLives = lifeId == State.player(from).lifeId and (targetLifeId == nil or targetLifeId == pdata.lifeId)
    local ok, reason = Mutations.canInject({ alive = not target:isDead(), mutations = pdata.mutations,
        distance = distance(user, target), lifeIdMatch = sameLives }, mutId, cfg)
    if not ok then return refuse(user, reason) end
    local inventory, injection = user:getInventory(), LabItems.injection(mutId)
    if inventory:getAllTypeRecurse(injection):size() == 0 then return refuse(user, "no_injection") end
    if not spend(inventory, { { injection, 1 } }) then return refuse(user, "other") end

    local result = Mutations.inject(pdata, mutId, World.random, cfg, Catalog, pointless(target, pdata))
    World.log(from .. " injected " .. mutId .. " into " .. to .. ": " .. result.outcome .. " " .. (result.effectId or ""))
    if result.outcome == "sickness" then Sickness.start(to) else State.changed(to) end
    Net.notify(target, "mutation", { mutId = mutId, username = target ~= user and from or nil })
    if target ~= user then Net.notify(user, "injected", { mutId = mutId, username = to }) end
    if result.rejected then Net.notify(target, "rejection", { outcome = result.outcome, effectId = result.effectId }) end
    return true
end

-- The life of that player now, for the timed action to remember when it begins.
function Lab.lifeOf(player) return State.player(player:getUsername()).lifeId end

return Lab
