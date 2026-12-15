-- Field lab of a base (design §7.5), the part that needs the world:
--   radar          the living hearts near the table, in baseState.radar = {{dx, dy, distance, tier?}} nearest first, tier only at
--                  level 5, and radarTotal. It is worked out when somebody opens the table, every game hour and when a heart is born,
--                  evolves or dies; the rest of the time the last answer is read. The state reaches the clients with the pass of 10 s.
--   early warning  (level 4) a heart born or evolved within heartAlert tiles of a table: the connected members get the notice
--                  "heart_alert", and everything that happens within Config alertGap seconds is told together, once.
--   hazmat         command repairSuit {communityId, itemId}: takes ph_breached and the holes off a protective garment of
--                  the inventory.
-- Events come through PlagueHearts.API.on: OnPlagueHeartSpawned(heart), OnPlagueHeartTierChanged(heart, oldTier, newTier),
-- OnPlagueHeartDestroyed(heart, participants).
if isClient() then return end

local BaseEffects = require "PlagueGenetics/BaseEffects"
local BaseTable = require "PlagueGenetics/BaseTable"
local Commands = require "PlagueGenetics/Commands"
local Config = require "PlagueGenetics/Config"
local Init = require "PlagueGenetics/Init"
local Net = require "PlagueGenetics/Net"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local Rules = require "PlagueGenetics/core/FieldLab"
local State = require "PlagueGenetics/State"
local Tables = require "PlagueGenetics/core/Tables"
local World = require "PlagueGenetics/World"

local FieldLab = {}

local cache = {}   -- [communityId] = {key, list}: the last radar
local pending = {} -- [communityId] = what the early warning has to tell, see Rules.addAlert
local toldAt = {}  -- [communityId] = timestamp of the last notice

-- The radar of a community: list of {dx, dy, distance, tier}, or nil without the upgrade or the table.
function FieldLab.radarOf(id)
    local base, api = State.get().bases[id], Init.getApi()
    if not base or not base.table or not api then return nil end
    local e = BaseEffects.of(id)
    if e.radar <= 0 then return nil end
    local withTier = e.radarTier == true
    local key = base.table.x .. "," .. base.table.y .. "," .. e.radar .. "," .. tostring(withTier)
    if not cache[id] or cache[id].key ~= key then
        cache[id] = { key = key, list = Rules.radar(base.table, api.getHeartsNear(base.table.x, base.table.y, e.radar), e.radar, withTier) }
    end
    return cache[id].list
end

local function forget() cache = {} end

BaseTable.addToState(function(id, state)
    local e = BaseEffects.of(id)
    state.suitRepair = e.suitRepair == true or nil
    local list = FieldLab.radarOf(id)
    if not list then return end
    local shown = {}
    for i = 1, math.min(#list, Config.get().radarListMax) do shown[i] = Tables.copy(list[i]) end
    state.radar, state.radarTotal = shown, #list
end)
BaseTable.onOpen(function(id) cache[id] = nil end)

-- ---- Early warning ----

local function heardOf(kind, heart)
    for _, at in ipairs(BaseTable.inUse()) do
        local range = BaseEffects.of(at.id).heartAlert
        if Rules.inRange(at, heart, range) then
            pending[at.id] = Rules.addAlert(pending[at.id], kind, Rules.distance(at, heart))
        end
    end
end

-- Whoever of the community is connected is told, if the last notice is old enough; else it waits, adding up.
local function tell(here)
    local now, gap = getTimestampMs(), Config.get().alertGap * 1000
    for id, alert in pairs(pending) do
        local base = State.get().bases[id]
        if not base then
            pending[id] = nil
        elseif not toldAt[id] or now - toldAt[id] >= gap then
            local players = World.players()
            for i = 1, #players do
                if Tables.has(base.members, players[i]:getUsername()) then
                    pending[id], toldAt[id] = nil, now
                    Net.notify(players[i], "heart_alert", alert)
                end
            end
        end
    end
end

-- ---- Hazmat ----

local function reject(player, reason) Net.notify(player, "rejected", { reason = reason, base = true }) end

-- What the game keeps of a garment; the same marks as PlagueHearts (GearAdapter.isBreached and seal). As in its menu, holes count
-- only in a hazmat suit: an ordinary torn garment is for tailoring.
local function describe(item)
    local clothing = instanceof(item, "Clothing")
    return { clothing = clothing, breached = item:getModData().ph_breached == true, 
        holes = clothing and item:hasTag(ItemTag.HAZMAT_SUIT) and item:getHolesNumber() or 0 }
end

local function seal(player, item)
    item:getModData().ph_breached = nil
    syncItemModData(player, item)
    if item:getHolesNumber() > 0 then
        for part = 0, BloodBodyPartType.MAX:index() - 1 do item:getVisual():removeHole(part) end
        item:syncItemFields()
        syncVisuals(player)
    end
end

Commands.register("repairSuit", function(player, args)
    local base, reason = BaseTable.baseFor(player, args.communityId)
    if not base then return reject(player, reason) end
    local itemId = args.itemId
    local item = type(itemId) == "number" and itemId == itemId and player:getInventory():getItemById(itemId) or nil
    local ok, why = Rules.canRepair(BaseEffects.of(args.communityId).suitRepair == true, item and describe(item) or nil)
    if not ok then return reject(player, why) end
    seal(player, item)
    Net.notify(player, "suit_repaired", {})
end)

Init.onReady(function(api)
    api.on("OnPlagueHeartSpawned", World.guard("early warning, born", function(heart) forget(); heardOf("born", heart) end))
    api.on("OnPlagueHeartTierChanged", World.guard("early warning, evolved", function(heart) forget(); heardOf("evolved", heart) end))
    api.on("OnPlagueHeartDestroyed", World.guard("radar, destroyed", forget))
    Events.EveryHours.Add(World.guard("radar, hourly", forget))
    PlayerEffects.afterPass("early warning", tell)
end)

return FieldLab
