local SIO = require("SIO/SIO_Core")

local Compatibility = {}
Compatibility.activatedAdapters = Compatibility.activatedAdapters or {}
local itemMetadataCache = setmetatable({}, { __mode = "k" })

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function copyKnown(target, source)
    if type(source) ~= "table" then return target end
    local aliases = {
        width = { "width", "tileWidth", "SIOWidth" },
        height = { "height", "tileHeight", "SIOHeight" },
        stackLimit = { "stackLimit", "SIOStackLimit" },
        rotatable = { "rotatable", "SIORotatable" },
        category = { "category", "SIOCategory" },
        bonusTiles = { "bonusTiles", "pocketTiles", "SIOBonusTiles" },
        reductionPercent = { "reductionPercent", "SIOReductionPercent" },
        containerTiles = { "containerTiles", "SIOContainerTiles" },
        containerWidth = { "containerWidth", "SIOContainerWidth" },
    }
    for destination, keys in pairs(aliases) do
        for _, key in ipairs(keys) do
            if source[key] ~= nil then target[destination] = source[key]; break end
        end
    end
    return target
end

local function normalizedTag(value)
    return string.lower(tostring(value or "")):gsub("[^%w]+", "_")
end

local function applyTag(metadata, raw)
    local tag = normalizedTag(raw)
    local width, height = string.match(tag, "uti_tile_(%d+)x(%d+)")
    if width and height then metadata.width, metadata.height = tonumber(width), tonumber(height) end
    local stack = string.match(tag, "uti_stack_(%d+)")
    if stack then metadata.stackLimit = tonumber(stack) end
    local pockets = string.match(tag, "uti_pockets_(%d+)")
    if pockets then metadata.bonusTiles = tonumber(pockets) end
    local reduction = string.match(tag, "uti_reduction_(%d+)")
    if reduction then metadata.reductionPercent = tonumber(reduction) end
    local containerTiles, containerWidth = string.match(tag, "uti_container_(%d+)x(%d+)")
    if containerTiles and containerWidth then
        metadata.containerTiles, metadata.containerWidth = tonumber(containerTiles), tonumber(containerWidth)
    end
    local category = string.match(tag, "uti_category_([%w]+)")
    if category then metadata.category = category end
    if string.find(tag, "uti_no_rotate", 1, true) then metadata.rotatable = false end
end

local function readTags(metadata, object)
    local tags = safeCall(object, "getTags", nil)
    if not tags then return end
    if tags.size and tags.get then
        for index = 0, tags:size() - 1 do applyTag(metadata, tags:get(index)) end
    elseif tags.toArray then
        local ok, values = pcall(tags.toArray, tags)
        if ok and values then for _, tag in ipairs(values) do applyTag(metadata, tag) end end
    end
end

local function normalize(metadata)
    if not metadata then return nil end
    local numeric = { "width", "height", "stackLimit", "bonusTiles", "reductionPercent", "containerTiles", "containerWidth" }
    for _, key in ipairs(numeric) do
        if metadata[key] ~= nil then metadata[key] = tonumber(metadata[key]) end
    end
    if metadata.rotatable ~= nil then
        metadata.rotatable = metadata.rotatable == true or tostring(metadata.rotatable):lower() == "true" or tonumber(metadata.rotatable) == 1
    end
    if metadata.category ~= nil then
        local categories = {
            container = "Container", clothing = "Clothing", fluid = "Fluid", food = "Food",
            ranged = "Ranged", melee = "Melee", moveable = "Moveable", literature = "Literature",
            electronics = "Electronics", tool = "Tool", misc = "Misc",
        }
        local categoryText = tostring(metadata.category)
        metadata.category = categories[string.lower(categoryText)] or categoryText
    end
    if metadata.width then metadata.width = math.max(1, math.min(8, math.floor(metadata.width))) end
    if metadata.height then metadata.height = math.max(1, math.min(8, math.floor(metadata.height))) end
    if metadata.stackLimit then metadata.stackLimit = math.max(1, math.floor(metadata.stackLimit)) end
    if metadata.bonusTiles then metadata.bonusTiles = math.max(0, math.floor(metadata.bonusTiles)) end
    if metadata.reductionPercent then metadata.reductionPercent = math.max(0, math.min(20, metadata.reductionPercent)) end
    if metadata.containerTiles then metadata.containerTiles = math.max(1, math.floor(metadata.containerTiles)) end
    if metadata.containerWidth then metadata.containerWidth = math.max(1, math.min(20, math.floor(metadata.containerWidth))) end
    -- Build 42.20's Kahlua environment may not expose Lua's global `next`.
    -- `pairs` is available and gives us the same non-empty-table check.
    for _ in pairs(metadata) do return metadata end
    return nil
end

local METADATA_KEYS = {
    "width", "tileWidth", "SIOWidth", "height", "tileHeight", "SIOHeight",
    "stackLimit", "SIOStackLimit", "rotatable", "SIORotatable", "category", "SIOCategory",
    "bonusTiles", "pocketTiles", "SIOBonusTiles", "reductionPercent", "SIOReductionPercent",
    "containerTiles", "SIOContainerTiles", "containerWidth", "SIOContainerWidth",
}

local function metadataStamp(item)
    local data = safeCall(item, "getModData", nil)
    if not data then return "" end
    local nested = type(data.SIOCompatibility) == "table" and data.SIOCompatibility or nil
    local parts = {}
    for _, key in ipairs(METADATA_KEYS) do
        table.insert(parts, tostring(data[key]))
        table.insert(parts, tostring(nested and nested[key] or nil))
    end
    return table.concat(parts, "|")
end

function Compatibility.getItemMetadata(item)
    if not item then return nil end
    local providers = SIO.itemRuleProviders or {}
    local stamp = metadataStamp(item)
    local cached = #providers == 0 and itemMetadataCache[item] or nil
    if cached and cached.stamp == stamp then return cached.value or nil end
    local metadata = {}
    local data = safeCall(item, "getModData", nil)
    if data then
        copyKnown(metadata, data)
        copyKnown(metadata, data.SIOCompatibility)
    end
    readTags(metadata, item)
    readTags(metadata, safeCall(item, "getScriptItem", nil))

    for _, provider in ipairs(providers) do
        local ok, result = pcall(provider.resolve, item, metadata)
        if ok and type(result) == "table" then copyKnown(metadata, result) end
        if not ok then SIO.warn("Item compatibility provider '" .. provider.id .. "' failed: " .. tostring(result)) end
    end
    local normalized = normalize(metadata)
    if #providers == 0 then itemMetadataCache[item] = { stamp = stamp, value = normalized or false } end
    return normalized
end

function Compatibility.getContainerMetadata(container)
    if not container then return nil end
    local metadata = {}
    local containingItem = safeCall(container, "getContainingItem", nil)
    local parent = safeCall(container, "getParent", nil)
    copyKnown(metadata, safeCall(container, "getModData", nil))
    copyKnown(metadata, safeCall(containingItem, "getModData", nil))
    copyKnown(metadata, safeCall(parent, "getModData", nil))
    local itemMetadata = Compatibility.getItemMetadata(containingItem)
    copyKnown(metadata, itemMetadata)
    for _, provider in ipairs(SIO.containerRuleProviders or {}) do
        local ok, result = pcall(provider.resolve, container, metadata)
        if ok and type(result) == "table" then copyKnown(metadata, result) end
        if not ok then SIO.warn("Container compatibility provider '" .. provider.id .. "' failed: " .. tostring(result)) end
    end
    return normalize(metadata)
end

function Compatibility.getCarryMetadata(item)
    local metadata = Compatibility.getItemMetadata(item)
    if not metadata or (metadata.bonusTiles == nil and metadata.reductionPercent == nil) then return nil end
    return metadata
end

function Compatibility.isModActive(modId)
    local mods = getActivatedMods and getActivatedMods() or nil
    return mods and mods:contains(modId) or false
end

function Compatibility.activateAdapters()
    for modId, callback in pairs(SIO.compatibilityAdapters or {}) do
        if not Compatibility.activatedAdapters[modId] and Compatibility.isModActive(modId) then
            local ok, errorMessage = pcall(callback, SIO, Compatibility)
            if ok then Compatibility.activatedAdapters[modId] = true
            else SIO.warn("Compatibility adapter for '" .. modId .. "' failed: " .. tostring(errorMessage)) end
        end
    end
end

function Compatibility.getConflicts()
    local hard, soft = {}, {}
    for _, modId in ipairs({ "INVENTORY_TETRIS", "InventoryTetris", "TetrisInventory" }) do
        if Compatibility.isModActive(modId) then table.insert(hard, modId) end
    end
    for _, modId in ipairs({ "EQUIPMENT_UI", "UI_equipment" }) do
        if Compatibility.isModActive(modId) then table.insert(soft, modId) end
    end
    return hard, soft
end

SIO.Compatibility = Compatibility
return Compatibility
