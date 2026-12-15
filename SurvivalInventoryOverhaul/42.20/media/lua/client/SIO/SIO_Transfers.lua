require("TimedActions/ISInventoryTransferUtil")
require("TimedActions/ISTimedActionQueue")
require("TimedActions/ISUnequipAction")
require("TimedActions/ISDetachItemHotbar")

local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local ItemRules = require("SIO/SIO_ItemRules")

local Transfers = {}

local function admissionMessage(reason)
    if reason == "nesting" then
        return SIO.getText("UI_SIO_NoNesting", "Filled containers cannot be nested.")
    elseif reason == "invalid" then
        return SIO.getText("UI_SIO_KeychainOnly", "Only keys can be stored in a key ring.")
    end
    return SIO.getText("UI_SIO_NoRoom", "No tile space available.")
end

function Transfers.resolvePlayerDestination(player)
    return player and player:getInventory() or nil
end

function Transfers.resolveOppositeDestination(panel)
    local player = getSpecificPlayer(panel.playerNum or 0)
    if not player then return nil end
    if panel.isPlayerInventory then
        local lootPage = getPlayerLoot(player:getPlayerNum())
        return lootPage and lootPage.inventoryPane and lootPage.inventoryPane.inventory or nil
    end
    return player:getInventory()
end

local function queueOne(player, item, destination)
    local source = item and item:getContainer() or nil
    if not source or source == destination then return false end
    local time = SIO.Settings.useTransferTime() and nil or 1
    local action = ISInventoryTransferUtil.newInventoryTransferAction(player, item, source, destination, time)
    if not action then return false end
    ISTimedActionQueue.add(action)
    return true
end

function Transfers.queueItems(player, items, destination)
    if not player or not destination then return 0 end
    local sourceItems = items or {}
    local notifyLocked = #sourceItems == 1
    local virtualRule = SIO.getVirtualContainerRule(destination)
    if virtualRule then
        if not virtualRule.handleDrop then return 0 end
        local unlocked = {}
        for _, item in ipairs(sourceItems) do
            if ItemRules.isLocked(item) then
                if notifyLocked then SIO.notify(player, SIO.getText("UI_SIO_Locked", "This item is locked in place.")) end
            else
                table.insert(unlocked, item)
            end
        end
        if #unlocked == 0 then return 0 end
        return virtualRule.handleDrop(destination, player:getPlayerNum(), unlocked) and #unlocked or 0
    end
    local accepted, count = {}, 0
    for _, item in ipairs(sourceItems) do
        if ItemRules.isLocked(item) then
            if notifyLocked then SIO.notify(player, SIO.getText("UI_SIO_Locked", "This item is locked in place.")) end
        else
            local candidates = {}
            for _, acceptedItem in ipairs(accepted) do table.insert(candidates, acceptedItem) end
            table.insert(candidates, item)
            local canFit, reason = Grid.canAcceptItems(destination, candidates)
            if canFit then
                if item:isFavorite() and not Capacity.isPlayerContainer(destination, player) then
                    break
                end
                table.insert(accepted, item)
            else
                SIO.notify(player, admissionMessage(reason))
                break
            end
        end
    end

    if #accepted > 0 then
        local first = accepted[1]
        local destinationCarried = destination == player:getInventory()
            or (destination.isInCharacterInventory and destination:isInCharacterInventory(player))
        if not destinationCarried then
            if not luautils.walkToContainer(destination, player:getPlayerNum()) then return 0 end
        elseif first:getContainer() and not first:getContainer():isInCharacterInventory(player) then
            if not luautils.walkToContainer(first:getContainer(), player:getPlayerNum()) then return 0 end
        end
    end

    for _, item in ipairs(accepted) do
        if queueOne(player, item, destination) then count = count + 1 end
    end
    return count
end

-- Equipment-panel drags need one ordered transaction: reach the destination,
-- detach from the hotbar if necessary, unequip from hands/body, then perform
-- the normal synchronized inventory transfer.  The destination is checked
-- before any equipment action is queued so a rejected drop changes nothing.
function Transfers.queueEquipmentItem(player, item, destination)
    if not player or not item or not destination then return false end
    if ItemRules.isLocked(item) then
        SIO.notify(player, SIO.getText("UI_SIO_Locked", "This item is locked in place."))
        return false
    end

    local source = item:getContainer()
    if not source or source == destination then return false end
    local virtualRule = SIO.getVirtualContainerRule(destination)
    if virtualRule and not virtualRule.handleDrop then return false end
    if not virtualRule then
        local canFit, reason = Grid.canAcceptItems(destination, { item })
        if not canFit then
            SIO.notify(player, admissionMessage(reason))
            return false
        end
    end
    if item:isFavorite() and not Capacity.isPlayerContainer(destination, player) then return false end

    local destinationCarried = destination == player:getInventory()
        or (destination.isInCharacterInventory and destination:isInCharacterInventory(player))
    if not destinationCarried and not virtualRule then
        if not luautils.walkToContainer(destination, player:getPlayerNum()) then return false end
    end

    local hotbar = getPlayerHotbar and getPlayerHotbar(player:getPlayerNum()) or nil
    if hotbar and hotbar.isItemAttached and hotbar:isItemAttached(item) then
        ISTimedActionQueue.add(ISDetachItemHotbar:new(player, item))
    end
    if player:isEquipped(item) then
        -- `place` lets SIO plan carrier removal against the final destination,
        -- rather than requiring the removed item itself to fit in the player grid.
        ISTimedActionQueue.add(ISUnequipAction:new(player, item, 50, "place"))
    end

    if virtualRule then
        return virtualRule.handleDrop
            and virtualRule.handleDrop(destination, player:getPlayerNum(), { item }) == true
            or false
    end
    return queueOne(player, item, destination)
end

function Transfers.quickMove(panel, entry)
    if not panel or not entry then return 0 end
    if entry.locked then SIO.notify(getSpecificPlayer(panel.playerNum or 0), SIO.getText("UI_SIO_Locked", "This item is locked in place.")); return 0 end
    local player = getSpecificPlayer(panel.playerNum or 0)
    if not player then return 0 end
    if panel.isPlayerInventory then
        local destination = Transfers.resolveOppositeDestination(panel)
        if destination then return Transfers.queueItems(player, entry.items, destination) end
        if panel.inventoryPane and panel.inventoryPane.doContextualDblClick then
            panel.inventoryPane:doContextualDblClick(entry.item)
        end
        return 0
    end
    return Transfers.queueItems(player, entry.items, player:getInventory())
end

function Transfers.quickMoveEntries(panel, entries)
    if not panel then return 0 end
    local player = getSpecificPlayer(panel.playerNum or 0)
    local destination = Transfers.resolveOppositeDestination(panel)
    if not player or not destination then return 0 end
    local items = {}
    for _, entry in ipairs(entries or {}) do
        for _, item in ipairs(entry.items or {}) do table.insert(items, item) end
    end
    return Transfers.queueItems(player, items, destination)
end

return Transfers
