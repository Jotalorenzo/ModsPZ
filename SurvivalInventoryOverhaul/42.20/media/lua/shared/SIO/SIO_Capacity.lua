local SIO = require("SIO/SIO_Core")
local CarryRules = require("SIO/SIO_CarryRules")
local Compatibility = require("SIO/SIO_Compatibility")
require("SIO/SIO_Keychain")

local Capacity = {}
local temporaryStates = setmetatable({}, { __mode = "k" })

function Capacity.hasPackMule(player)
    if not player then return false end
    local trait = SurvivalInventoryOverhaul_PackMuleTrait
    if trait and player.hasTrait then
        local ok, value = pcall(player.hasTrait, player, trait)
        if ok and value then return true end
    end
    local traits = player.getTraits and player:getTraits() or nil
    if traits and traits.contains then
        if trait and traits:contains(trait) then return true end
        local ok, value = pcall(traits.contains, traits, "SurvivalInventoryOverhaul:packmule")
        if ok and value then return true end
    end
    return false
end

local function playerBaseTiles(player)
    return SIO.Settings.playerBaseTiles()
end

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

function Capacity.getOrganizationMultiplier(player)
    if not player or not player.hasTrait or not CharacterTrait then return 1.0, nil end
    if CharacterTrait.ORGANIZED and safeCall(player, "hasTrait", false, CharacterTrait.ORGANIZED) then
        return 1.30, "organized"
    end
    if CharacterTrait.DISORGANIZED and safeCall(player, "hasTrait", false, CharacterTrait.DISORGANIZED) then
        return 0.70, "disorganized"
    end
    return 1.0, nil
end

function Capacity.adjustStorageTiles(tiles, player)
    tiles = math.max(0, math.floor(tonumber(tiles) or 0))
    if tiles == 0 then return 0 end
    local multiplier, trait = Capacity.getOrganizationMultiplier(player)
    if trait == "organized" then
        -- Match ItemContainer:getEffectiveCapacity in Build 42.20.2:
        -- +30%, truncated, with a guaranteed increase of at least one.
        return math.max(math.floor(tiles * multiplier), tiles + 1)
    elseif trait == "disorganized" then
        return math.max(math.floor(tiles * multiplier), 1)
    end
    return tiles
end

function Capacity.isPlayerContainer(container, player)
    if not container then return false end
    player = player or (getPlayer and getPlayer())
    if player and container == player:getInventory() then return true end
    local parent = safeCall(container, "getParent", nil)
    return parent and instanceof and instanceof(parent, "IsoPlayer") or false
end

function Capacity.getPlayerForContainer(container)
    local parent = safeCall(container, "getParent", nil)
    if parent and instanceof and instanceof(parent, "IsoPlayer") then return parent end
    local player = getPlayer and getPlayer() or nil
    if player and container == player:getInventory() then return player end
    return nil
end

function Capacity.isVehicleContainer(container)
    return safeCall(container, "getVehiclePart", nil) ~= nil
end

function Capacity.isWorldStorageContainer(container)
    if not container or Capacity.getPlayerForContainer(container) then return false end
    local containerType = string.lower(tostring(safeCall(container, "getType", "")))
    if containerType == "floor" or SIO.getVirtualContainerRule(container) then return false end
    if safeCall(container, "getContainingItem", nil) then return false end
    if Capacity.isVehicleContainer(container) then return true end
    return safeCall(container, "getParent", nil) ~= nil
end

function Capacity.isCorpseContainer(container)
    if not container or Capacity.getPlayerForContainer(container) then return false end
    local containerType = string.lower(tostring(safeCall(container, "getType", "")))
    if containerType == "inventorymale" or containerType == "inventoryfemale"
    or string.find(containerType, "corpse", 1, true) then
        return true
    end
    local parent = safeCall(container, "getParent", nil)
    if parent and instanceof and instanceof(parent, "IsoDeadBody") then return true end
    local parentText = string.lower(table.concat({
        tostring(safeCall(parent, "getObjectName", "")),
        tostring(safeCall(parent, "getName", "")),
        tostring(safeCall(parent, "getType", "")),
    }, " "))
    return string.find(parentText, "isodeadbody", 1, true) ~= nil
        or string.find(parentText, "corpse", 1, true) ~= nil
end

local WORLD_GRID_WIDTH = 7

local function normalizeWorldGrid(container, slots, width)
    slots = math.max(1, math.floor(tonumber(slots) or 1))
    if not Capacity.isWorldStorageContainer(container) then return slots, width end
    -- Every physical world container uses complete seven-cell rows. Character
    -- organization traits affect only the unified player inventory.
    return math.max(WORLD_GRID_WIDTH, math.ceil(slots / WORLD_GRID_WIDTH) * WORLD_GRID_WIDTH), WORLD_GRID_WIDTH
end

local function storageSlots(container, baseSlots, player)
    baseSlots = math.max(1, math.floor(tonumber(baseSlots) or 1))
    return baseSlots
end

function Capacity.getActiveCarriers(player)
    local result, seen = {}, {}
    if not player then return result end
    local worn = player:getWornItems()
    if worn then
        for index = 0, worn:size() - 1 do
            local wrapper = worn:get(index)
            local item = wrapper and wrapper:getItem() or nil
            if item and safeCall(item, "IsInventoryContainer", false) then
                local inventory = safeCall(item, "getInventory", nil)
                if inventory then table.insert(result, item); seen[item] = true end
            end
        end
    end
    local secondary = player:getSecondaryHandItem()
    if secondary and not seen[secondary] and safeCall(secondary, "IsInventoryContainer", false) and safeCall(secondary, "getInventory", nil) then
        table.insert(result, secondary)
    end
    return result
end

Capacity.getWornCarriers = Capacity.getActiveCarriers

function Capacity.isEquippedItem(item, player)
    if not item or not player then return false end
    if player:getPrimaryHandItem() == item or player:getSecondaryHandItem() == item then return true end
    local worn = player:getWornItems()
    if worn and worn:contains(item) then return true end
    local hotbar = getPlayerHotbar and getPlayerHotbar(player:getPlayerNum()) or nil
    if hotbar and hotbar.attachedItems then
        for _, attached in pairs(hotbar.attachedItems) do
            if attached == item then return true end
        end
    end
    return false
end

local function appendContainerItems(result, seen, container, player, excludeEquipped)
    if not container then return end
    local items = container:getItems()
    for index = 0, items:size() - 1 do
        local item = items:get(index)
        local id = SIO.itemId(item)
        if not seen[id] and (not excludeEquipped or (not Capacity.isEquippedItem(item, player) and not SIO.isPendingEquip(item))) then
            seen[id] = true
            table.insert(result, item)
        end
    end
end

function Capacity.collectItems(container)
    local result, seen = {}, {}
    local player = Capacity.getPlayerForContainer(container)
    if not player then
        appendContainerItems(result, seen, container, nil, false)
        return result
    end

    appendContainerItems(result, seen, player:getInventory(), player, true)
    for _, carrier in ipairs(Capacity.getActiveCarriers(player)) do
        appendContainerItems(result, seen, carrier:getInventory(), player, true)
    end
    return result
end

function Capacity.getCarrierRule(item, player)
    if not item then return { bonusTiles = 0, reduction = 0 } end
    local fullType = safeCall(item, "getFullType", "")
    local override = SIO.carryRules[fullType]
    if override then
        return SIO.copyTable(override)
    end

    local inventory = safeCall(item, "getInventory", nil)
    local nativeCapacity = safeCall(inventory, "getCapacity", 0)
    local tiles
    if nativeCapacity >= 10 then
        tiles = math.max(5, math.floor((nativeCapacity + 2.5) / 5) * 5)
    else
        tiles = math.max(0, math.floor(nativeCapacity + 0.5))
    end

    local vanillaReduction = safeCall(item, "getWeightReduction", 0)
    local reduction = 0
    if tiles > 0 then
        reduction = math.max(0.01, math.min(0.20, (vanillaReduction * 0.20) / 100.0))
    end
    tiles = math.max(0, math.floor(tiles * SIO.Settings.bagCapacityMultiplier() + 0.5))
    reduction = math.min(0.20, reduction * SIO.Settings.reductionMultiplier())
    local metadata = Compatibility.getCarryMetadata(item)
    if metadata then
        if metadata.bonusTiles ~= nil then
            tiles = math.max(0, math.floor(metadata.bonusTiles * SIO.Settings.bagCapacityMultiplier() + 0.5))
        end
        if metadata.reductionPercent ~= nil then
            reduction = math.min(0.20, metadata.reductionPercent / 100.0 * SIO.Settings.reductionMultiplier())
        end
    end
    return {
        bonusTiles = tiles,
        reduction = reduction,
        source = metadata and "metadata" or "carrier",
    }
end

function Capacity.getEquipmentRule(item, player)
    if not item then return { bonusTiles = 0, reduction = 0, source = "none" } end
    local fullType = safeCall(item, "getFullType", "")
    if SIO.carryRules[fullType] or safeCall(item, "IsInventoryContainer", false) then
        return Capacity.getCarrierRule(item, player)
    end
    local rule = CarryRules.getPocketRule(item)
    local metadata = Compatibility.getCarryMetadata(item)
    if metadata then
        if metadata.bonusTiles ~= nil then
            rule.bonusTiles = math.max(0, math.floor(metadata.bonusTiles * SIO.Settings.pocketCapacityMultiplier() + 0.5))
        end
        if metadata.reductionPercent ~= nil then
            rule.reduction = math.min(0.20, metadata.reductionPercent / 100.0 * SIO.Settings.reductionMultiplier())
        end
        rule.source = "metadata"
    end
    return rule
end

function Capacity.getWornProviders(player)
    local result = {}
    if not player then return result end
    local worn = player:getWornItems()
    if worn then
        for index = 0, worn:size() - 1 do
            local wrapper = worn:get(index)
            local item = wrapper and wrapper:getItem() or nil
            local rule = Capacity.getEquipmentRule(item, player)
            if item and (rule.bonusTiles > 0 or rule.reduction > 0) then table.insert(result, item) end
        end
    end
    local secondary = player:getSecondaryHandItem()
    if secondary then
        local rule = Capacity.getEquipmentRule(secondary, player)
        if rule.bonusTiles > 0 or rule.reduction > 0 then
            local already = false
            for _, item in ipairs(result) do if item == secondary then already = true break end end
            if not already then table.insert(result, secondary) end
        end
    end
    return result
end

function Capacity.getPlayerCapacity(player)
    local tiles = playerBaseTiles(player)
    local remainingWeightFraction = 1.0
    for _, carrier in ipairs(Capacity.getWornProviders(player)) do
        local rule = Capacity.getEquipmentRule(carrier, player)
        tiles = tiles + rule.bonusTiles
        remainingWeightFraction = remainingWeightFraction * (1.0 - rule.reduction)
    end
    local reduction = math.min(SIO.Settings.maximumReduction(), 1.0 - remainingWeightFraction)
    return Capacity.adjustStorageTiles(tiles, player), reduction
end

local function capacityWithCarrierFilter(player, excludedCarrier, includedCarrier)
    local tiles = playerBaseTiles(player)
    local remainingWeightFraction = 1.0
    local seen = {}
    for _, carrier in ipairs(Capacity.getWornProviders(player)) do
        if carrier ~= excludedCarrier then
            seen[carrier] = true
            local rule = Capacity.getEquipmentRule(carrier, player)
            tiles = tiles + rule.bonusTiles
            remainingWeightFraction = remainingWeightFraction * (1.0 - rule.reduction)
        end
    end
    if includedCarrier and not seen[includedCarrier] then
        local rule = Capacity.getEquipmentRule(includedCarrier, player)
        tiles = tiles + rule.bonusTiles
        remainingWeightFraction = remainingWeightFraction * (1.0 - rule.reduction)
    end
    local reduction = math.min(SIO.Settings.maximumReduction(), 1.0 - remainingWeightFraction)
    return Capacity.adjustStorageTiles(tiles, player), reduction
end

function Capacity.getPlayerCapacityExcluding(player, carrier)
    return capacityWithCarrierFilter(player, carrier, nil)
end

function Capacity.getPlayerCapacityIncluding(player, carrier)
    return capacityWithCarrierFilter(player, nil, carrier)
end

function Capacity.getBaseMaxWeight(player)
    if not player then return 8 end
    local _, reduction = Capacity.getPlayerCapacity(player)
    local effective = safeCall(player, "getMaxWeight", 8)
    return effective * math.max(0.10, 1.0 - reduction)
end

function Capacity.getEffectiveMaxWeight(player)
    local _, reduction = Capacity.getPlayerCapacity(player)
    return safeCall(player, "getMaxWeight", 8), reduction
end

local function matchesContainerRule(rule, container)
    if type(rule.matcher) == "function" then
        local ok, result = pcall(rule.matcher, container)
        return ok and result
    end
    return tostring(rule.matcher) == tostring(safeCall(container, "getType", ""))
end

function Capacity.getGridSpec(container, capacityPlayer)
    local containerType = tostring(safeCall(container, "getType", ""))
    local virtualRule = SIO.getVirtualContainerRule(container)
    if virtualRule then
        local count = safeCall(safeCall(container, "getItems", nil), "size", 0)
        local data = safeCall(container, "getModData", nil)
        local requestedSlots = data and tonumber(data.SIOVirtualTiles) or nil
        -- Virtual aggregate views are bulk-unlimited, but they do not need a
        -- huge permanently empty canvas. Grid.build() expands this compact
        -- starting size from the actual item shapes as needed.
        local slots = math.max(40, requestedSlots or count)
        return {
            slots = slots,
            width = virtualRule.width or 8,
            kind = "virtual",
            virtualLabel = SIO.getText(virtualRule.labelKey, virtualRule.label),
            virtualType = containerType,
            virtualMinimumSlots = requestedSlots,
        }
    end
    local player = Capacity.getPlayerForContainer(container)
    if player then
        local slots = Capacity.getPlayerCapacity(player)
        return { slots = slots, width = SIO.Settings.playerGridWidth(), kind = "player", player = player }
    end

    capacityPlayer = capacityPlayer or (getPlayer and getPlayer()) or nil

    if string.lower(containerType) == "floor" then
        return { slots = SIO.Settings.floorTiles(), width = 10, kind = "floor" }
    end

    if Capacity.isCorpseContainer(container) then
        local itemCount = safeCall(safeCall(container, "getItems", nil), "size", 0)
        local baseSlots = math.max(1, math.floor(safeCall(container, "getCapacity", 12) + 0.5))
        local scaledSlots = storageSlots(container, baseSlots, capacityPlayer)
        -- Vanilla corpses report only 8-12 capacity despite carrying multiple
        -- bulky clothing layers. Reserve generous slack per generated item so
        -- initial reconciliation cannot eject worn gear onto the ground.
        local requestedSlots = math.max(105, scaledSlots, itemCount * 14)
        local slots, width = normalizeWorldGrid(container, requestedSlots, WORLD_GRID_WIDTH)
        return { slots = slots, width = width, kind = "world", source = "corpse" }
    end

    for _, rule in ipairs(SIO.containerRules) do
        if matchesContainerRule(rule, container) then
            local slots, width = normalizeWorldGrid(
                container,
                storageSlots(container, rule.tileCount, capacityPlayer),
                rule.width or 5)
            return {
                slots = slots,
                width = width,
                kind = "world",
                acceptItem = rule.acceptItem,
            }
        end
    end

    local metadata = Compatibility.getContainerMetadata(container)
    if metadata and metadata.containerTiles then
        local baseSlots = metadata.containerTiles
        local width = metadata.containerWidth or (baseSlots > 64 and 10 or (baseSlots > 30 and 8 or 5))
        local slots
        slots, width = normalizeWorldGrid(container, storageSlots(container, baseSlots, capacityPlayer), width)
        return {
            slots = slots,
            width = width,
            kind = "world",
            source = "metadata",
        }
    end

    local baseSlots = math.max(1, math.floor(safeCall(container, "getCapacity", 15) + 0.5))
    local width = 5
    if baseSlots > 64 then width = 10 elseif baseSlots > 30 then width = 8 end
    local slots
    slots, width = normalizeWorldGrid(container, storageSlots(container, baseSlots, capacityPlayer), width)
    return { slots = slots, width = width, kind = "world" }
end

local function floorKey(container)
    local square = safeCall(container, "getSourceGrid", nil)
    if not square then return nil end
    return table.concat({ square:getX(), square:getY(), square:getZ() }, ":")
end

local function objectContainerKey(parent, container)
    local containerType = tostring(safeCall(container, "getType", "container"))
    local count = safeCall(parent, "getContainerCount", 0)
    for index = 0, count - 1 do
        if safeCall(parent, "getContainerByIndex", nil, index) == container then
            return containerType .. "#" .. tostring(index), containerType, index
        end
    end
    return containerType, containerType, -1
end

function Capacity.getStateTable(container)
    local player = Capacity.getPlayerForContainer(container)
    if player then
        local modData = player:getModData()
        modData.SIO = modData.SIO or {}
        return modData.SIO, "player"
    end

    local containingItem = safeCall(container, "getContainingItem", nil)
    if containingItem then
        local modData = containingItem:getModData()
        modData.SIO = modData.SIO or {}
        return modData.SIO, "item"
    end

    local parent = safeCall(container, "getParent", nil)
    if parent and parent.getModData then
        local modData = parent:getModData()
        modData.SIOContainers = modData.SIOContainers or {}
        local key, legacyKey, index = objectContainerKey(parent, container)
        -- Preserve layouts made before indexed object-container keys were
        -- introduced. Only container zero can safely inherit the old key.
        if not modData.SIOContainers[key] and index == 0 and modData.SIOContainers[legacyKey] then
            modData.SIOContainers[key] = modData.SIOContainers[legacyKey]
        end
        modData.SIOContainers[key] = modData.SIOContainers[key] or {}
        return modData.SIOContainers[key], "object"
    end

    local key = floorKey(container)
    if key and ModData and ModData.getOrCreate then
        local all = ModData.getOrCreate("SurvivalInventoryOverhaul_Floor")
        all[key] = all[key] or {}
        return all[key], "floor"
    end

    temporaryStates[container] = temporaryStates[container] or {}
    return temporaryStates[container], "temporary"
end

function Capacity.canNestItem(destination, item)
    if not item or not safeCall(item, "IsInventoryContainer", false) then return true end
    local inner = safeCall(item, "getInventory", nil)
    if not inner or inner:getItems():isEmpty() then return true end
    return safeCall(destination, "getContainingItem", nil) == nil
end

return Capacity
