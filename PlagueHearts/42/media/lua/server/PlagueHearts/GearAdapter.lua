-- Reads worn clothing into the plain table core/Protection works with, and wears out filters and oxygen.
local Config = require "PlagueHearts/Config"

local GearAdapter = {}

local function isMask(item)
    return item:hasTag(ItemTag.GAS_MASK) or item:hasTag(ItemTag.RESPIRATOR) or item:hasTag(ItemTag.IMPROVISED_GAS_MASK)
end

local function isFullBody(location)
    return location == ItemBodyLocation.BOILERSUIT or location == ItemBodyLocation.FULL_SUIT
        or location == ItemBodyLocation.FULL_SUIT_HEAD or location == ItemBodyLocation.FULL_SUIT_HEAD_SCBA
end

-- "mask", "gloves", "fullBody", "hazmat", "scba" (stand-alone breathing set) or nil.
function GearAdapter.kind(item)
    if not instanceof(item, "Clothing") then return nil end
    local listed = Config.GEAR_TYPES[item:getFullType()]
    if listed then return listed end
    if item:hasTag(ItemTag.HAZMAT_SUIT) then return "hazmat" end
    if isMask(item) then return "mask" end
    if item:hasTag(ItemTag.SCBA) then return "scba" end
    local location = item:getBodyLocation()
    if location == ItemBodyLocation.HANDS and not item:getFullType():find("Fingerless") then return "gloves" end
    if isFullBody(location) then return "fullBody" end
    return nil
end

local function filterWorks(item) return item:hasFilter() and item:getUsedDelta() > 0 end
local function oxygenWorks(item) return item:hasTank() and item:isActivated() and item:getUsedDelta() > 0 end

function GearAdapter.isBreached(item) return item:getModData().ph_breached == true or item:getHolesNumber() > 0 end

-- Calls fn(item, kind) for each worn protective piece.
function GearAdapter.each(player, fn)
    local worn = player:getWornItems()
    for i = 0, worn:size() - 1 do
        local item = worn:getItemByIndex(i)
        local kind = item and GearAdapter.kind(item)
        if kind then fn(item, kind) end
    end
end

function GearAdapter.read(player)
    local gear = { mask = false, maskActive = false, gloves = false, fullBody = false, hazmat = false,
        hazmatActive = false, hazmatIncludesMask = false, breached = {} }
    GearAdapter.each(player, function(item, kind)
        if kind == "mask" then
            gear.mask = true
            gear.maskActive = gear.maskActive or filterWorks(item)
        elseif kind == "scba" then
            gear.mask = true
            gear.maskActive = gear.maskActive or oxygenWorks(item)
        else
            gear[kind] = true
            if GearAdapter.isBreached(item) then gear.breached[kind] = true end
            if kind == "hazmat" and item:hasTag(ItemTag.SCBA) then
                -- Vanilla: the suit carries its own tank and cannot be worn over a gas mask.
                gear.hazmatIncludesMask = true
                gear.hazmatActive = oxygenWorks(item)
            end
        end
    end)
    return gear
end

local function useDelta(itemType)
    local script = itemType and getScriptManager():getItem(itemType)
    return script and script:getUseDelta() or 0
end

-- Wear for `minutes` real minutes inside a zone. The game already drains oxygen by itself while the valve is
-- open, so tanks only get the difference; filters are only drained by this mod (and by corpses).
function GearAdapter.drain(player, mult, minutes)
    GearAdapter.each(player, function(item, kind)
        local amount
        if kind == "mask" and filterWorks(item) then amount = useDelta(item:getFilterType()) * mult
        elseif (kind == "scba" or kind == "hazmat") and oxygenWorks(item) then amount = useDelta(item:getTankType()) * (mult - 1) end
        if amount and amount ~= 0 then
            local left = item:getUsedDelta() - amount * Config.DRAIN_PER_MIN * minutes
            item:setUsedDelta(math.max(0, math.min(1, left)))
            item:syncItemFields()
        end
    end)
end

-- Acid eats through the outermost intact piece. Returns its kind, or nil with nothing left to breach.
function GearAdapter.breachOutermost(player)
    local found = {}
    GearAdapter.each(player, function(item, kind)
        if not GearAdapter.isBreached(item) then found[kind] = item end
    end)
    for _, kind in ipairs({ "hazmat", "fullBody", "gloves" }) do
        if found[kind] then
            found[kind]:getModData().ph_breached = true
            syncItemModData(player, found[kind])
            return kind
        end
    end
    return nil
end

-- Undoes breachOutermost and any ordinary hole (vanilla cannot patch a hazmat suit).
function GearAdapter.seal(player, item)
    item:getModData().ph_breached = nil
    syncItemModData(player, item)
    if item:getHolesNumber() > 0 then
        for part = 0, BloodBodyPartType.MAX:index() - 1 do item:getVisual():removeHole(part) end
        item:syncItemFields()
        syncVisuals(player)
    end
end

return GearAdapter
