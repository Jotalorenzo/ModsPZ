SurvivalInventoryOverhaul = SurvivalInventoryOverhaul or {}

local SIO = SurvivalInventoryOverhaul

SIO.VERSION = 9
SIO.RELEASE_VERSION = "0.7.48"
SIO.MOD_ID = "SurvivalInventoryOverhaul"
SIO.COMPATIBILITY_API_VERSION = 1
SIO.itemShapes = SIO.itemShapes or {}
SIO.containerRules = SIO.containerRules or {}
SIO.carryRules = SIO.carryRules or {}
SIO.itemRuleProviders = SIO.itemRuleProviders or {}
SIO.containerRuleProviders = SIO.containerRuleProviders or {}
SIO.compatibilityAdapters = SIO.compatibilityAdapters or {}
SIO.listeners = SIO.listeners or {}
SIO.virtualContainerTypes = SIO.virtualContainerTypes or {}
SIO.pendingEquipItems = SIO.pendingEquipItems or setmetatable({}, { __mode = "k" })
SIO.pendingEquipIds = SIO.pendingEquipIds or {}
SIO.ClientSettings = SIO.ClientSettings or {}

local function sandboxValue(name, fallback)
    local root = SandboxVars and SandboxVars.SurvivalInventoryOverhaul
    local value = root and root[name]
    if value == nil then return fallback end
    return value
end

local function clientValue(name, fallback)
    local value = SIO.ClientSettings[name]
    if value == nil then return fallback end
    return value
end

SIO.Settings = SIO.Settings or {}

function SIO.Settings.playerBaseTiles()
    return math.max(5, math.floor(sandboxValue("PlayerBaseTiles", 15)))
end

function SIO.Settings.playerGridWidth()
    -- Player storage now shares the same stable seven-cell row width as
    -- physical world storage.  Keeping this fixed also lets old five-column
    -- layouts reconcile deterministically when a save is first loaded.
    return 7
end

function SIO.Settings.floorTiles()
    return math.max(25, math.floor(sandboxValue("FloorTiles", 100)))
end

function SIO.Settings.maximumReduction()
    return math.max(0, math.min(0.90, sandboxValue("MaximumReduction", 90) / 100.0))
end

function SIO.Settings.autoRotateLoot()
    return sandboxValue("AutoRotatePickup", false)
end

function SIO.Settings.useTransferTime()
    return sandboxValue("UseTransferTime", true)
end

function SIO.Settings.debugLogging()
    return sandboxValue("DebugLogging", false)
end

function SIO.Settings.bagCapacityMultiplier()
    return math.max(0.25, math.min(3.0, sandboxValue("BagCapacityMultiplier", 100) / 100.0))
end

function SIO.Settings.pocketCapacityMultiplier()
    return math.max(0, math.min(3.0, sandboxValue("PocketCapacityMultiplier", 100) / 100.0))
end

function SIO.Settings.reductionMultiplier()
    return math.max(0, math.min(3.0, sandboxValue("ReductionMultiplier", 100) / 100.0))
end

function SIO.Settings.tileScalePreset()
    return math.max(1, math.min(3, math.floor(clientValue("TileScalePreset", sandboxValue("TileScalePreset", 2)))))
end

function SIO.Settings.tileSize()
    local preset = SIO.Settings.tileScalePreset()
    if preset == 1 then return 35 end
    if preset == 2 then return 53 end
    return 70
end

function SIO.Settings.autoLootSystem()
    return sandboxValue("EnableAutoLootSystem", true)
end

function SIO.Settings.useCategoryColors()
    return clientValue("UseCategoryColors", sandboxValue("UseCategoryColors", true))
end

function SIO.Settings.smartUnknownSizing()
    return sandboxValue("SmartUnknownSizing", true)
end

function SIO.Settings.unknownItemDefaultSize()
    return math.max(1, math.min(2, math.floor(sandboxValue("UnknownItemDefaultSize", 1))))
end

function SIO.Settings.equipmentPanelWidth()
    return math.max(370, math.min(460, math.floor(clientValue("EquipmentPanelWidth", sandboxValue("EquipmentPanelWidth", 390)))))
end

function SIO.Settings.showConditionPercent()
    return clientValue("ShowConditionPercent", sandboxValue("ShowConditionPercent", true))
end

function SIO.Settings.autoSwap()
    return clientValue("AutoSwap", sandboxValue("AutoSwap", true))
end

function SIO.Settings.inventoryOnRight()
    return clientValue("InventoryOnRight", sandboxValue("InventoryOnRight", true))
end

function SIO.Settings.showEquipmentPanel()
    return clientValue("ShowEquipmentPanel", sandboxValue("ShowEquipmentPanel", true))
end

function SIO.Settings.allowLockedManualDrag()
    return clientValue("AllowLockedManualDrag", sandboxValue("AllowLockedManualDrag", true))
end

function SIO.Settings.showWelcomeGuide()
    return clientValue("ShowWelcomeGuide", true)
end

function SIO.log(message)
    if SIO.Settings.debugLogging() then
        print("[SurvivalInventoryOverhaul] " .. tostring(message))
    end
end

function SIO.warn(message)
    print("[SurvivalInventoryOverhaul] WARNING: " .. tostring(message))
end

function SIO.getText(key, fallback)
    local value = getText and getText(key) or nil
    if not value or value == key then return fallback or key end
    return value
end

-- Project Zomboid formats translated strings inside getText(). Fetching a
-- value with % placeholders without arguments logs a warning before Lua can
-- call string.format(), so all formatted translations use this safe path.
function SIO.formatText(key, fallback, ...)
    local value = getText and getText(key, ...) or nil
    if value and value ~= key then return value end
    return string.format(fallback or key, ...)
end

function SIO.notify(player, text)
    if HaloTextHelper and player then
        HaloTextHelper.addTextWithArrow(player, text, false, HaloTextHelper.getColorRed())
    elseif player and player.Say then
        player:Say(text)
    else
        SIO.warn(text)
    end
end

function SIO.itemId(item)
    if not item then return "nil" end
    local id = item.getID and item:getID() or nil
    if id ~= nil then return tostring(id) end
    return tostring(item)
end

local function pruneExpiredPendingEquip()
    local now = getTimestampMs and getTimestampMs() or 0
    for item, expires in pairs(SIO.pendingEquipItems or {}) do
        if expires == nil or now > expires then SIO.pendingEquipItems[item] = nil end
    end
    for id, expires in pairs(SIO.pendingEquipIds or {}) do
        if expires == nil or now > expires then SIO.pendingEquipIds[id] = nil end
    end
end

function SIO.setPendingEquip(item, pending)
    if not item then return end
    pruneExpiredPendingEquip()
    local id = SIO.itemId(item)
    if pending then
        local expires = (getTimestampMs and getTimestampMs() or 0) + 300000
        SIO.pendingEquipItems[item] = expires
        SIO.pendingEquipIds[id] = expires
    else
        SIO.pendingEquipItems[item] = nil
        SIO.pendingEquipIds[id] = nil
    end
end

function SIO.isPendingEquip(item)
    if not item then return false end
    pruneExpiredPendingEquip()
    local expires = SIO.pendingEquipItems[item] or SIO.pendingEquipIds[SIO.itemId(item)]
    if not expires then return false end
    local now = getTimestampMs and getTimestampMs() or 0
    if now > expires then
        SIO.setPendingEquip(item, false)
        return false
    end
    return true
end

function SIO.copyTable(source)
    local copy = {}
    if source then
        for key, value in pairs(source) do copy[key] = value end
    end
    return copy
end

function SIO.registerItemShape(fullType, width, height, stackLimit, rotatable, options)
    assert(type(fullType) == "string", "fullType is required")
    if type(width) == "table" then
        local definition = width
        width, height = definition.width, definition.height
        stackLimit, rotatable, options = definition.stackLimit, definition.rotatable, definition
    end
    assert(width and width >= 1 and height and height >= 1, "valid dimensions are required")
    options = options or {}
    SIO.itemShapes[fullType] = {
        width = math.floor(width),
        height = math.floor(height),
        stackLimit = math.max(1, math.floor(stackLimit or 1)),
        rotatable = rotatable ~= false,
        category = options.category,
        source = options.source or "registry",
    }
end

SIO.registerItemDefinition = SIO.registerItemShape

function SIO.registerStackRule(fullType, stackLimit)
    assert(type(fullType) == "string", "fullType is required")
    local existing = SIO.itemShapes[fullType]
    if existing then
        existing.stackLimit = math.max(1, math.floor(stackLimit or 1))
    else
        SIO.itemShapes[fullType] = { stackLimit = math.max(1, math.floor(stackLimit or 1)), source = "registry-partial" }
    end
end

function SIO.registerContainerGrid(matcher, tileCount, width, acceptItem)
    table.insert(SIO.containerRules, {
        matcher = matcher,
        tileCount = math.max(1, math.floor(tileCount)),
        width = width and math.max(1, math.floor(width)) or nil,
        acceptItem = type(acceptItem) == "function" and acceptItem or nil,
    })
end

function SIO.registerCarryEquipment(fullType, bonusTiles, reductionPercent)
    SIO.carryRules[fullType] = {
        bonusTiles = math.max(0, math.floor(bonusTiles or 0)),
        reduction = math.max(0, math.min(0.20, (reductionPercent or 0) / 100.0)),
    }
end

function SIO.registerVirtualContainerType(containerType, options)
    assert(type(containerType) == "string" and containerType ~= "", "container type is required")
    local rule = SIO.virtualContainerTypes[containerType] or {}
    for key, value in pairs(options or {}) do rule[key] = value end
    SIO.virtualContainerTypes[containerType] = rule
    return rule
end

function SIO.getVirtualContainerRule(container)
    if not container or not container.getType then return nil end
    local ok, containerType = pcall(container.getType, container)
    if not ok or containerType == nil then return nil end
    return SIO.virtualContainerTypes[tostring(containerType)]
end

function SIO.isVirtualContainer(container)
    return SIO.getVirtualContainerRule(container) ~= nil
end

-- Known aggregate-container identifiers. Their owning mods still control how
-- the lists are populated and how remote transfers are routed.
SIO.registerVirtualContainerType("proxInv", { labelKey = "UI_SIO_NearbyItems", label = "Nearby items" })
SIO.registerVirtualContainerType("proximityInv", { labelKey = "UI_SIO_NearbyItems", label = "Nearby items" })
SIO.registerVirtualContainerType("safehouseInv", { labelKey = "UI_SIO_SafehouseItems", label = "Safehouse items" })
SIO.registerVirtualContainerType("safehouseInvZone", { labelKey = "UI_SIO_SafehouseItems", label = "Safehouse items" })
SIO.registerVirtualContainerType("safehouseInvCraft", { labelKey = "UI_SIO_SafehouseItems", label = "Safehouse items", internal = true })


SIO.registerPocketEquipment = SIO.registerCarryEquipment

local function upsertProvider(list, id, priority, callback)
    assert(type(id) == "string" and id ~= "", "provider id is required")
    assert(type(callback) == "function", "provider callback is required")
    for index = #list, 1, -1 do
        if list[index].id == id then table.remove(list, index) end
    end
    table.insert(list, { id = id, priority = tonumber(priority) or 0, resolve = callback })
    table.sort(list, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        return a.id < b.id
    end)
end

function SIO.registerItemRuleProvider(id, priority, callback)
    if type(priority) == "function" then callback, priority = priority, 0 end
    upsertProvider(SIO.itemRuleProviders, id, priority, callback)
end

function SIO.registerContainerRuleProvider(id, priority, callback)
    if type(priority) == "function" then callback, priority = priority, 0 end
    upsertProvider(SIO.containerRuleProviders, id, priority, callback)
end

function SIO.registerCompatibilityAdapter(modId, callback)
    assert(type(modId) == "string" and modId ~= "", "mod id is required")
    assert(type(callback) == "function", "adapter callback is required")
    SIO.compatibilityAdapters[modId] = callback
    if SIO.Compatibility and SIO.Compatibility.activateAdapters then SIO.Compatibility.activateAdapters() end
end

function SIO.onInvalidated(callback)
    table.insert(SIO.listeners, callback)
end

function SIO.fireInvalidated(container)
    for _, callback in ipairs(SIO.listeners) do
        local ok, err = pcall(callback, container)
        if not ok then SIO.warn(err) end
    end
end

return SIO
