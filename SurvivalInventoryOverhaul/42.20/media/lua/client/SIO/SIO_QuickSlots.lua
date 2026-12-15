require("ISUI/ISInventoryPane")
require("ISUI/ISInventoryPaneContextMenu")

local SIO = require("SIO/SIO_Core")

local QuickSlots = {}
local SLOT_COUNT = 9
local BINDING_PREFIX = "SIO Quick Slot "

local DEFAULT_KEYS = {
    Keyboard.KEY_1, Keyboard.KEY_2, Keyboard.KEY_3,
    Keyboard.KEY_4, Keyboard.KEY_5, Keyboard.KEY_6,
    Keyboard.KEY_7, Keyboard.KEY_8, Keyboard.KEY_9,
}

local function registerKeyBindings()
    if type(keyBinding) ~= "table" then return end
    local existing = {}
    for _, binding in ipairs(keyBinding) do existing[binding.value] = true end
    if not existing["[Survival Inventory Overhaul]"] then
        table.insert(keyBinding, { value = "[Survival Inventory Overhaul]" })
    end
    for index = 1, SLOT_COUNT do
        local name = BINDING_PREFIX .. tostring(index)
        if not existing[name] then
            table.insert(keyBinding, { value = name, key = DEFAULT_KEYS[index], shift = true })
        end
    end
end

registerKeyBindings()
if Events.OnGameBoot then Events.OnGameBoot.Add(registerKeyBindings) end

local function playerData(player, create)
    if not player then return nil end
    local modData = player:getModData()
    local data = modData.SIOQuickSlots
    if not data and create then
        data = { version = 1, slots = {} }
        modData.SIOQuickSlots = data
    end
    if data and not data.slots then data.slots = {} end
    return data
end

local function syncPlayerData(player)
    if isClient and isClient() and player and player.transmitModData then player:transmitModData() end
end

function QuickSlots.getAssignment(player, index)
    local data = playerData(player, false)
    return data and data.slots and data.slots[tostring(index)] or nil
end

function QuickSlots.assign(player, index, item)
    if not player or not item or index < 1 or index > SLOT_COUNT then return false end
    local fullType = item.getFullType and item:getFullType() or nil
    if not fullType or fullType == "" then return false end
    local data = playerData(player, true)
    data.slots[tostring(index)] = {
        fullType = fullType,
        name = item.getDisplayName and item:getDisplayName() or fullType,
    }
    syncPlayerData(player)
    SIO.notify(player, SIO.formatText(
        "UI_SIO_QuickSlotAssignedFormat", "Quick Slot %d assigned to %s.",
        index, data.slots[tostring(index)].name
    ))
    return true
end

function QuickSlots.clear(player, index)
    local data = playerData(player, false)
    if not data or not data.slots then return false end
    data.slots[tostring(index)] = nil
    syncPlayerData(player)
    SIO.notify(player, SIO.formatText(
        "UI_SIO_QuickSlotClearedFormat", "Quick Slot %d cleared.", index
    ))
    return true
end

local function usableMatch(item)
    if not item then return false end
    if item.isBroken and item:isBroken() then return false end
    if item.IsDrainable and item:IsDrainable() and item.getCurrentUsesFloat and item:getCurrentUsesFloat() <= 0 then return false end
    return true
end

local function findAssignedItem(player, assignment)
    local inventory = player and player:getInventory() or nil
    if not inventory or not assignment or not assignment.fullType then return nil end
    if inventory.getFirstTypeEvalRecurse then
        local item = inventory:getFirstTypeEvalRecurse(assignment.fullType, usableMatch)
        if item then return item end
    end
    return inventory:getFirstTypeRecurse(assignment.fullType)
end

local function inventoryPane(playerNum)
    local page = getPlayerInventory and getPlayerInventory(playerNum) or nil
    if page and page.inventoryPane then return page.inventoryPane end
    for _, panel in ipairs(SIO.panels or {}) do
        if panel.playerNum == playerNum and panel.isPlayerInventory and panel.inventoryPane then return panel.inventoryPane end
    end
    return nil
end

local function activateSmokable(item, playerNum)
    if not item or not item.hasTag or not ItemTag or not ItemTag.SMOKABLE then return false end
    if not item:hasTag(ItemTag.SMOKABLE) then return false end

    -- B42's contextual double-click only eats Food items with a negative
    -- hunger value.  Cigarettes are Food items with HungerChange = 0, so
    -- they need to enter the same vanilla path used by the "Smoke" option.
    if instanceof(item, "Food")
    and ISInventoryPaneContextMenu
    and ISInventoryPaneContextMenu.onEatItems then
        ISInventoryPaneContextMenu.onEatItems({ item }, 1, playerNum)
        return true
    end

    return false
end

function QuickSlots.activate(playerNum, index)
    local player = getSpecificPlayer(playerNum or 0)
    if not player or player:isDead() or (isGamePaused and isGamePaused()) then return false end
    local assignment = QuickSlots.getAssignment(player, index)
    if not assignment then
        SIO.notify(player, SIO.formatText(
            "UI_SIO_QuickSlotEmptyFormat", "Quick Slot %d is not assigned.", index
        ))
        return false
    end
    local item = findAssignedItem(player, assignment)
    if not item then
        SIO.notify(player, SIO.formatText(
            "UI_SIO_QuickSlotMissingFormat", "No %s is available for Quick Slot %d.",
            assignment.name or assignment.fullType, index
        ))
        return false
    end
    if activateSmokable(item, player:getPlayerNum()) then return true end
    local pane = inventoryPane(player:getPlayerNum())
    if not pane or not pane.doContextualDblClick then return false end
    pane:doContextualDblClick(item)
    return true
end

function QuickSlots:onMenuChoice(playerNum, index, item)
    local player = getSpecificPlayer(playerNum or 0)
    local assignment = QuickSlots.getAssignment(player, index)
    local fullType = item and item.getFullType and item:getFullType() or nil
    if assignment and assignment.fullType == fullType then
        QuickSlots.clear(player, index)
    else
        QuickSlots.assign(player, index, item)
    end
end

function QuickSlots.addContextMenu(context, playerNum, item)
    if not context or not item then return end
    local player = getSpecificPlayer(playerNum or 0)
    if not player then return end
    local root = context:addOption(SIO.getText("UI_SIO_QuickSlots", "Quick Slots"))
    local submenu = context:getNew(context)
    context:addSubMenu(root, submenu)
    local fullType = item.getFullType and item:getFullType() or ""
    for index = 1, SLOT_COUNT do
        local assignment = QuickSlots.getAssignment(player, index)
        local label
        if assignment and assignment.fullType == fullType then
            label = SIO.formatText("UI_SIO_ClearQuickSlotFormat", "Clear Quick Slot %d", index)
        elseif assignment then
            label = SIO.formatText(
                "UI_SIO_AssignQuickSlotOccupiedFormat", "Quick Slot %d (currently: %s)",
                index, assignment.name or assignment.fullType
            )
        else
            label = SIO.formatText("UI_SIO_AssignQuickSlotFormat", "Assign Quick Slot %d", index)
        end
        submenu:addOption(label, QuickSlots, QuickSlots.onMenuChoice, playerNum, index, item)
    end
end

local function onKeyStartPressed(key)
    if not getCore or not getCore() then return end
    for index = 1, SLOT_COUNT do
        if getCore():isKey(BINDING_PREFIX .. tostring(index), key) then
            QuickSlots.activate(0, index)
            return
        end
    end
end

Events.OnKeyStartPressed.Add(onKeyStartPressed)

return QuickSlots
