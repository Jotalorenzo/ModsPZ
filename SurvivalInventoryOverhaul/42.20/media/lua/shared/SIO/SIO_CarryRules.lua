local SIO = require("SIO/SIO_Core")

local CarryRules = {}

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function itemText(item)
    return string.lower(table.concat({
        tostring(safeCall(item, "getFullType", "")),
        tostring(safeCall(item, "getDisplayName", "")),
        tostring(safeCall(item, "getBodyLocation", "")),
        tostring(safeCall(item, "canBeEquipped", "")),
    }, " "))
end

local function contains(text, ...)
    for index = 1, select("#", ...) do
        if string.find(text, tostring(select(index, ...)), 1, true) then return true end
    end
    return false
end

function CarryRules.getPocketRule(item)
    if not item or not safeCall(item, "IsClothing", false) or safeCall(item, "IsInventoryContainer", false) then
        return { bonusTiles = 0, reduction = 0, source = "none" }
    end

    local text = itemText(item)
    local tiles = 0
    if contains(text, "pants", "trouser") and contains(text, "cargo", "camo", "military", "army", "tactical", "police", "fireman") then
        tiles = 8
    elseif contains(text, "cargo") and contains(text, "short") then
        tiles = 6
    elseif contains(text, "coverall", "overall", "dungaree", "boilersuit") then
        tiles = 6
    elseif contains(text, "pants", "trouser", "jeans", "denim_legs") then
        tiles = 4
    elseif contains(text, "short") and not contains(text, "short sleeve", "short_sleeve") then
        tiles = 2
    elseif contains(text, "military", "army", "tactical", "police", "ranger", "hunter", "hunting", "fireman")
        and contains(text, "jacket", "coat", "vest", "shirt") then
        tiles = 6
    elseif contains(text, "jacket", "coat", "parka", "windbreaker", "hoodie") then
        tiles = 4
    elseif contains(text, "vest") and not contains(text, "sweater vest") then
        tiles = 3
    elseif contains(text, "apron", "bathrobe") then
        tiles = 2
    elseif contains(text, "flannel", "lumberjack", "denimshirt", "denim shirt") then
        tiles = 2
    elseif contains(text, "shirt") and not contains(text, "tshirt", "t-shirt", "tank", "sweater") then
        tiles = 1
    end

    tiles = math.max(0, math.floor(tiles * SIO.Settings.pocketCapacityMultiplier() + 0.5))
    local reduction = math.min(0.20, math.min(0.04, tiles * 0.005) * SIO.Settings.reductionMultiplier())
    return { bonusTiles = tiles, reduction = reduction, source = "pockets" }
end

return CarryRules
