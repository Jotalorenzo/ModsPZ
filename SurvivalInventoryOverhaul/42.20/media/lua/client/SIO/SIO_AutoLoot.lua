require("TimedActions/ISTimedActionQueue")

local SIO = require("SIO/SIO_Core")
local Transfers = require("SIO/SIO_Transfers")

local AutoLoot = {}
local pending = {}
local ticks = 0

local PRESETS = {
    { id = "food", nameKey = "UI_SIO_AutoLootPresetFood", name = "Non-rotten food" },
    { id = "drinks", nameKey = "UI_SIO_AutoLootPresetDrinks", name = "Drinks" },
    { id = "rippable", nameKey = "UI_SIO_AutoLootPresetRippable", name = "Rippable clothing" },
    { id = "weapons", nameKey = "UI_SIO_AutoLootPresetWeapons", name = "Weapons" },
    { id = "ammo", nameKey = "UI_SIO_AutoLootPresetAmmo", name = "Ammunition" },
    { id = "medical", nameKey = "UI_SIO_AutoLootPresetMedical", name = "Medical" },
    { id = "tools", nameKey = "UI_SIO_AutoLootPresetTools", name = "Tools" },
}
AutoLoot.PRESETS = PRESETS

local function lower(value) return string.lower(tostring(value or "")) end

function AutoLoot.getData(playerNum)
    local player = getSpecificPlayer(playerNum or 0)
    if not player then return nil end
    local modData = player:getModData()
    modData.SIOAutoLoot = modData.SIOAutoLoot or {
        enabled = true,
        presets = {},
        lists = { { id = 1, name = SIO.getText("UI_SIO_AutoLootDefaultListName", "My Auto Loot"), enabled = true, types = {}, keywords = {} } },
        nextListId = 2,
    }
    local data = modData.SIOAutoLoot
    data.presets = data.presets or {}
    data.lists = data.lists or {}
    data.nextListId = data.nextListId or (#data.lists + 1)
    if data.enabled == nil then data.enabled = true end
    return data
end

function AutoLoot.createList(playerNum, name)
    local data = AutoLoot.getData(playerNum)
    if not data then return nil end
    local list = { id = data.nextListId, name = tostring(name or SIO.getText("UI_SIO_AutoLootDefaultListName", "My Auto Loot")), enabled = true, types = {}, keywords = {} }
    data.nextListId = data.nextListId + 1
    table.insert(data.lists, list)
    return list
end

function AutoLoot.addKeyword(playerNum, listId, keyword)
    local data = AutoLoot.getData(playerNum)
    keyword = lower(keyword)
    if keyword == "" then return false end
    for _, list in ipairs(data and data.lists or {}) do
        if list.id == listId then
            list.keywords = list.keywords or {}
            for _, existing in ipairs(list.keywords) do if lower(existing) == keyword then return false end end
            table.insert(list.keywords, keyword)
            return true
        end
    end
    return false
end

local function matchesPreset(id, item, player)
    local name = lower(item:getDisplayName())
    local fullType = lower(item:getFullType())
    local category = lower(item.getDisplayCategory and item:getDisplayCategory() or item:getCategory())
    local food = item.IsFood and item:IsFood()
    if id == "food" then
        local rotten = item.isRotten and item:isRotten()
        local thirst = item.getThirstChange and item:getThirstChange() or 0
        return food and not rotten and thirst >= 0
    elseif id == "drinks" then
        if food and item.getThirstChange and item:getThirstChange() < 0 then return true end
        return string.find(name, "water", 1, true) ~= nil or string.find(category, "water", 1, true) ~= nil
    elseif id == "rippable" then
        return item.IsClothing and item:IsClothing() and ISInventoryPaneContextMenu
            and ISInventoryPaneContextMenu.canRipItem and ISInventoryPaneContextMenu.canRipItem(player, item)
    elseif id == "weapons" then
        return (instanceof and instanceof(item, "HandWeapon")) and fullType ~= "base.barehands"
    elseif id == "ammo" then
        return string.find(category, "ammo", 1, true) ~= nil or string.find(category, "ammunition", 1, true) ~= nil
            or string.find(name, "rounds", 1, true) ~= nil
    elseif id == "medical" then
        return string.find(category, "medical", 1, true) ~= nil or string.find(category, "first aid", 1, true) ~= nil
    elseif id == "tools" then
        return string.find(category, "tool", 1, true) ~= nil
    end
    return false
end

function AutoLoot.matches(playerNum, item)
    local data = AutoLoot.getData(playerNum)
    local player = getSpecificPlayer(playerNum or 0)
    if not data or not data.enabled or not item then return false end
    for _, preset in ipairs(PRESETS) do
        if data.presets[preset.id] and matchesPreset(preset.id, item, player) then return true end
    end
    local fullType, name = tostring(item:getFullType()), lower(item:getDisplayName())
    for _, list in ipairs(data.lists) do
        if list.enabled ~= false then
            if list.types and list.types[fullType] then return true end
            for _, keyword in ipairs(list.keywords or {}) do
                if string.find(name, lower(keyword), 1, true) then return true end
            end
        end
    end
    return false
end

function AutoLoot.toggleType(playerNum, listId, fullType)
    local data = AutoLoot.getData(playerNum)
    for _, list in ipairs(data and data.lists or {}) do
        if list.id == listId then
            list.types = list.types or {}
            list.types[fullType] = not list.types[fullType] or nil
            return
        end
    end
end

function AutoLoot.addContextMenu(context, playerNum, items)
    local first = items and items[1]
    if not context or not first then return end
    local data = AutoLoot.getData(playerNum)
    if not data then return end
    local root = context:addOption(SIO.getText("UI_SIO_AutoLootTitle", "Auto Loot"))
    local submenu = context:getNew(context)
    context:addSubMenu(root, submenu)
    local fullType = tostring(first:getFullType())
    local displayName = tostring(first:getDisplayName())
    local suggestedKeyword = string.find(lower(displayName), "watch", 1, true) and "watch" or displayName
    for _, list in ipairs(data.lists) do
        local listId, listName = list.id, list.name
        local added = list.types and list.types[fullType]
        local actionText = added
            and SIO.formatText("UI_SIO_AutoLootRemoveFromFormat", "Remove from %s", listName)
            or SIO.formatText("UI_SIO_AutoLootAddToFormat", "Add to %s", listName)
        submenu:addOption(actionText, AutoLoot, function(_, p, id, itemType)
            AutoLoot.toggleType(p, id, itemType)
        end, playerNum, listId, fullType)
        submenu:addOption(SIO.formatText("UI_SIO_AutoLootAddKeywordFormat", "Add name keyword to %s...", listName), nil, function()
            require("SIO/SIO_AutoLootPanel").promptKeyword(playerNum, listId, suggestedKeyword)
        end)
    end
    submenu:addOption(SIO.getText("UI_SIO_AutoLootOpenSettings", "Open Auto Loot settings"), nil, function()
        require("SIO/SIO_AutoLootPanel").toggle(playerNum)
    end)
end

local function actionQueueBusy(player)
    local queue = ISTimedActionQueue.getTimedActionQueue and ISTimedActionQueue.getTimedActionQueue(player) or nil
    if not queue then return false end
    if queue.queue then return #queue.queue > 0 end
    return false
end

local function scanPlayer(playerNum)
    if not SIO.Settings.autoLootSystem() then return end
    local player = getSpecificPlayer(playerNum)
    local data = AutoLoot.getData(playerNum)
    if not player or not data or not data.enabled or player:isDead() or actionQueueBusy(player) then return end
    local lootPage = getPlayerLoot(playerNum)
    if not lootPage then return end
    local now = getTimestampMs()
    for _, button in ipairs(lootPage.backpacks or {}) do
        local container = button.inventory
        local containerType = container and tostring(container:getType()) or ""
        if container and container ~= player:getInventory() and not SIO.isVirtualContainer(container) and containerType ~= "local" then
            local items = container:getItems()
            for index = 0, items:size() - 1 do
                local item = items:get(index)
                local id = SIO.itemId(item)
                if (not pending[id] or pending[id] < now) and AutoLoot.matches(playerNum, item) then
                    pending[id] = now + 5000
                    Transfers.queueItems(player, { item }, player:getInventory())
                    return
                end
            end
        end
    end
end

Events.OnTick.Add(function()
    ticks = ticks + 1
    if ticks % 30 ~= 0 then return end
    if ticks % 300 == 0 then
        local now = getTimestampMs()
        for id, expires in pairs(pending) do if expires < now then pending[id] = nil end end
    end
    for playerNum = 0, getNumActivePlayers() - 1 do scanPlayer(playerNum) end
end)

return AutoLoot
