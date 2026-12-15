require("TimedActions/ISUnequipAction")
require("TimedActions/ISWearClothing")
require("TimedActions/ISTransferAction")
require("TimedActions/ISEquipWeaponAction")
require("TimedActions/ISAttachItemHotbar")
require("TimedActions/ISDetachItemHotbar")
require("TimedActions/ISInventoryTransferUtil")
require("TimedActions/ISTimedActionQueue")
require("ISUI/ISInventoryPage")

local SIO = require("SIO/SIO_Core")
local Compatibility = require("SIO/SIO_Compatibility")
local hardConflicts = Compatibility.getConflicts()
if #hardConflicts > 0 then return {} end

local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local ItemRules = require("SIO/SIO_ItemRules")
local Hooks = require("SIO/SIO_HookManager")
local unpackValues = table.unpack or unpack

local Equipment = {}

local function markPendingEquip(item)
    SIO.setPendingEquip(item, true)
end

local function clearPendingEquip(action)
    if action and action.item then SIO.setPendingEquip(action.item, false) end
    if action and action.character then Grid.reconcile(action.character:getInventory()) end
end

local function stagePendingOnConstruction(nextFunction)
    return function(actionType, character, item, ...)
        markPendingEquip(item)
        local results = { pcall(nextFunction, actionType, character, item, ...) }
        if not results[1] then SIO.setPendingEquip(item, false); error(results[2]) end
        return unpackValues(results, 2)
    end
end

Hooks.install(ISWearClothing, "new", "equipment-stage-wear-action", stagePendingOnConstruction)
Hooks.install(ISEquipWeaponAction, "new", "equipment-stage-held-action", stagePendingOnConstruction)
Hooks.install(ISAttachItemHotbar, "new", "equipment-stage-hotbar-action", stagePendingOnConstruction)

local function clearPendingAfter(nextFunction)
    return function(self, ...)
        local results = { pcall(nextFunction, self, ...) }
        clearPendingEquip(self)
        if not results[1] then error(results[2]) end
        return unpackValues(results, 2)
    end
end

Hooks.install(ISWearClothing, "complete", "equipment-clear-wear-complete", clearPendingAfter)
Hooks.install(ISWearClothing, "stop", "equipment-clear-wear-stop", clearPendingAfter)
Hooks.install(ISEquipWeaponAction, "complete", "equipment-clear-held-complete", clearPendingAfter)
Hooks.install(ISEquipWeaponAction, "stop", "equipment-clear-held-stop", clearPendingAfter)
Hooks.install(ISAttachItemHotbar, "perform", "equipment-clear-hotbar-perform", clearPendingAfter)
Hooks.install(ISAttachItemHotbar, "stop", "equipment-clear-hotbar-stop", clearPendingAfter)
Hooks.install(ISDetachItemHotbar, "perform", "equipment-reconcile-hotbar-detach", clearPendingAfter)

local function itemSet(items)
    local result = {}
    for _, item in ipairs(items or {}) do result[SIO.itemId(item)] = true end
    return result
end

local function withoutSet(items, excluded)
    local result = {}
    for _, item in ipairs(items or {}) do
        if not excluded[SIO.itemId(item)] then table.insert(result, item) end
    end
    return result
end

local function removeItem(items, target)
    local result = {}
    for _, item in ipairs(items or {}) do
        if item ~= target then table.insert(result, item) end
    end
    return result
end

local function itemArea(item)
    local definition = ItemRules.getDefinition(item)
    return definition.width * definition.height
end

local function playerSpec(player, slots)
    return { slots = slots, width = SIO.Settings.playerGridWidth(), kind = "player", player = player }
end

local function canPack(container, items, spec)
    if Grid.simulate then
        local fits, preservedLayout = Grid.simulate(container, items, spec, true)
        if fits then return true, preservedLayout end
    end
    if Grid.canPackItems then return Grid.canPackItems(container, items, spec) end
    return Grid.simulate(container, items, spec)
end

local function queueTransferAfter(previousAction, character, item, destination)
    local source = item and item:getContainer() or nil
    if not previousAction or not character or not source or not destination or source == destination then
        return previousAction, false
    end
    local time = SIO.Settings.useTransferTime() and nil or 1
    local action = ISInventoryTransferUtil.newInventoryTransferAction(character, item, source, destination, time)
    if not action then return previousAction, false end
    local _, added = ISTimedActionQueue.addAfter(previousAction, action)
    return added or previousAction, added ~= nil
end

function Equipment.planEquipmentRemoval(player, carrier, dropping)
    if not player or not carrier then return { moveToCarrier = {}, moveToFloor = {}, repack = false } end
    local playerInventory = player:getInventory()
    local isContainer = carrier:IsInventoryContainer()
    local inner = isContainer and carrier:getInventory() or nil
    local innerItems = inner and Capacity.collectItems(inner) or {}
    local current = Capacity.collectItems(playerInventory)
    local prospective = withoutSet(current, itemSet(innerItems))
    if not dropping then table.insert(prospective, carrier) end

    local slots = Capacity.getPlayerCapacityExcluding(player, carrier)
    local targetSpec = playerSpec(player, slots)
    local fits, playerLayout = canPack(playerInventory, prospective, targetSpec)
    if fits then
        return {
            moveToCarrier = {}, moveToFloor = {},
            playerLayout = playerLayout, playerSpec = targetSpec,
        }
    end
    if not inner then return nil end

    local candidates = {}
    for _, item in ipairs(prospective) do
        if item ~= carrier and not ItemRules.isLocked(item) and not Capacity.isEquippedItem(item, player) and Capacity.canNestItem(inner, item) then
            table.insert(candidates, item)
        end
    end
    table.sort(candidates, function(a, b)
        if a:isFavorite() ~= b:isFavorite() then return not a:isFavorite() end
        local areaA, areaB = itemArea(a), itemArea(b)
        if areaA ~= areaB then return areaA > areaB end
        return a:getActualWeight() > b:getActualWeight()
    end)

    local plannedBagItems = {}
    for _, item in ipairs(innerItems) do table.insert(plannedBagItems, item) end
    local moveToCarrier, carrierLayout = {}, nil
    for _, candidate in ipairs(candidates) do
        local trialBag = {}
        for _, item in ipairs(plannedBagItems) do table.insert(trialBag, item) end
        table.insert(trialBag, candidate)
        local bagFits, trialCarrierLayout = canPack(inner, trialBag)
        if bagFits then
            plannedBagItems = trialBag
            carrierLayout = trialCarrierLayout
            prospective = removeItem(prospective, candidate)
            table.insert(moveToCarrier, candidate)
            fits, playerLayout = canPack(playerInventory, prospective, targetSpec)
            if fits then
                return {
                    moveToCarrier = moveToCarrier, moveToFloor = {},
                    carrierLayout = carrierLayout,
                    playerLayout = playerLayout, playerSpec = targetSpec,
                }
            end
        end
    end

    -- A carrier removal must never trap the player in their equipment.  If the
    -- bag and reduced player grid still cannot hold everything, safely place
    -- the least important loose items at the player's feet.
    local moveToFloor = {}
    for _, candidate in ipairs(candidates) do
        local stillCarried = false
        for _, item in ipairs(prospective) do if item == candidate then stillCarried = true break end end
        if stillCarried then
            prospective = removeItem(prospective, candidate)
            table.insert(moveToFloor, candidate)
            fits, playerLayout = canPack(playerInventory, prospective, targetSpec)
            if fits then
                return {
                    moveToCarrier = moveToCarrier, moveToFloor = moveToFloor,
                    carrierLayout = carrierLayout,
                    playerLayout = playerLayout, playerSpec = targetSpec,
                }
            end
        end
    end
    return nil
end

function Equipment.canWearEquipment(player, carrier)
    if not player or not carrier then return true end
    local current = removeItem(Capacity.collectItems(player:getInventory()), carrier)
    if carrier:IsInventoryContainer() then
        for _, item in ipairs(Capacity.collectItems(carrier:getInventory())) do table.insert(current, item) end
    end
    local slots = Capacity.getPlayerCapacityIncluding(player, carrier)
    return canPack(player:getInventory(), current, playerSpec(player, slots))
end

Hooks.install(ISUnequipAction, "isValid", "equipment-unequip-valid", function(nextFunction)
    return function(self, ...)
        if self.item and ItemRules.isLocked(self.item) then return false end
        if not nextFunction(self, ...) then return false end
        if not self.item then return true end
        if not self.SIO_planComputed then
            local dropping = self.reason == "drop" or self.reason == "place"
            self.SIO_plan = Equipment.planEquipmentRemoval(self.character, self.item, dropping)
            self.SIO_planComputed = true
        end
        if self.SIO_plan then return true end
        if not self.SIO_notified then
            SIO.notify(self.character, SIO.getText("UI_SIO_CannotRemoveCarrier", "Cannot remove this carrier: its items will not fit."))
            self.SIO_notified = true
        end
        return false
    end
end)

Hooks.install(ISUnequipAction, "complete", "equipment-unequip-complete", function(nextFunction)
    return function(self, ...)
        local result = nextFunction(self, ...)
        local multiplayerClient = isClient and isClient()
        local previousAction = self
        local queuedTransfers = false
        if result and self.SIO_plan and self.item and self.item:IsInventoryContainer() then
            local destination = self.item:getInventory()
            for _, item in ipairs(self.SIO_plan.moveToCarrier or {}) do
                local source = item:getContainer()
                if source and source ~= destination and source:contains(item) then
                    if multiplayerClient then
                        local queued
                        previousAction, queued = queueTransferAfter(previousAction, self.character, item, destination)
                        queuedTransfers = queuedTransfers or queued
                    else
                        ISTransferAction:transferItem(self.character, item, source, destination, nil)
                    end
                end
            end
            if not multiplayerClient then
                if not Grid.applyPackedLayout(destination, self.SIO_plan.carrierLayout) then Grid.reconcile(destination) end
            end
        end
        if result and self.SIO_plan and #(self.SIO_plan.moveToFloor or {}) > 0 then
            local square = self.character:getCurrentSquare()
            local floorContainer = multiplayerClient and ISInventoryPage.GetFloorContainer(self.character:getPlayerNum()) or nil
            for _, item in ipairs(self.SIO_plan.moveToFloor) do
                local source = item:getContainer()
                if square and source and source:contains(item) then
                    if multiplayerClient and floorContainer then
                        local queued
                        previousAction, queued = queueTransferAfter(previousAction, self.character, item, floorContainer)
                        queuedTransfers = queuedTransfers or queued
                    elseif not multiplayerClient then
                        source:DoRemoveItem(item)
                        local x, y = ZombRandFloat(0.20, 0.80), ZombRandFloat(0.20, 0.80)
                        local z = square:getApparentZ(x, y) - square:getZ()
                        square:AddWorldInventoryItem(item, x, y, z)
                    end
                end
            end
            SIO.notify(self.character, SIO.getText("UI_SIO_CarrierOverflowFloor", "Carrier removed; items that could not fit were placed on the floor."))
        end
        if result and self.character then
            if multiplayerClient and queuedTransfers then
                -- Each queued vanilla transfer reconciles both containers when
                -- it completes, after the server accepts its transaction.
                Grid.reconcile(self.character:getInventory())
            else
                local applied = self.SIO_plan and Grid.applyPackedLayout(
                    self.character:getInventory(), self.SIO_plan.playerLayout, self.SIO_plan.playerSpec
                )
                if not applied then Grid.reconcile(self.character:getInventory()) end
            end
        end
        return result
    end
end)

Hooks.install(ISWearClothing, "isValid", "equipment-wear-valid", function(nextFunction)
    return function(self, ...)
        if not self.item then return true end
        if ItemRules.isLocked(self.item) then return false end
        local source = self.item:getContainer()
        local inCharacterInventory = source and source.isInCharacterInventory and source:isInCharacterInventory(self.character)
        if not nextFunction(self, ...) and not inCharacterInventory then return false end
        local fits = Equipment.canWearEquipment(self.character, self.item)
        if fits then return true end
        if not self.SIO_notified then
            SIO.notify(self.character, SIO.getText("UI_SIO_CannotWearCarrier", "Cannot equip this carrier: its contents will not fit."))
            self.SIO_notified = true
        end
        return false
    end
end)

Hooks.install(ISEquipWeaponAction, "isValid", "equipment-held-lock-valid", function(nextFunction)
    return function(self, ...)
        if self.item and ItemRules.isLocked(self.item) then return false end
        return nextFunction(self, ...)
    end
end)

Hooks.install(ISAttachItemHotbar, "isValid", "equipment-attach-lock-valid", function(nextFunction)
    return function(self, ...)
        if self.item and ItemRules.isLocked(self.item) then return false end
        return nextFunction(self, ...)
    end
end)

Hooks.install(ISDetachItemHotbar, "isValid", "equipment-detach-lock-valid", function(nextFunction)
    return function(self, ...)
        if self.item and ItemRules.isLocked(self.item) then return false end
        return nextFunction(self, ...)
    end
end)

return Equipment
