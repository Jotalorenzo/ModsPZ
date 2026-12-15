local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local ItemRules = require("SIO/SIO_ItemRules")
local Keychain = require("SIO/SIO_Keychain")
local Transfers = require("SIO/SIO_Transfers")

local QuickStore = {}

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function lower(value)
    return string.lower(tostring(value or ""))
end

local function addContainer(result, seen, container, player)
    if not container or seen[container] then return end
    local kind = lower(safeCall(container, "getType", ""))
    if kind == "floor" or SIO.isVirtualContainer(container) then return end
    if safeCall(container, "isInCharacterInventory", false, player) then return end
    seen[container] = true
    table.insert(result, container)
end

local function addObjectContainers(result, seen, object, player)
    if not object then return end
    local count = safeCall(object, "getContainerCount", 0)
    if count > 0 and object.getContainerByIndex then
        for index = 0, count - 1 do addContainer(result, seen, object:getContainerByIndex(index), player) end
    else
        addContainer(result, seen, safeCall(object, "getContainer", nil), player)
    end
end

local function nearbyContainers(player)
    local result, seen = {}, {}
    local playerNum = player:getPlayerNum()
    local lootPage = getPlayerLoot and getPlayerLoot(playerNum) or nil
    for _, button in ipairs((lootPage and lootPage.backpacks) or {}) do
        addContainer(result, seen, button.inventory, player)
    end

    local square = player:getCurrentSquare()
    local cell = getCell and getCell() or nil
    if square and cell then
        local z = square:getZ()
        for x = square:getX() - 8, square:getX() + 8 do
            for y = square:getY() - 8, square:getY() + 8 do
                local candidateSquare = cell:getGridSquare(x, y, z)
                local objects = candidateSquare and candidateSquare:getObjects() or nil
                if objects then
                    for index = 0, objects:size() - 1 do
                        addObjectContainers(result, seen, objects:get(index), player)
                    end
                end
            end
        end
    end

    -- Safehouse Inventory already resolves permissions and loaded zones. We
    -- consume only its real container references, never its synthetic tab.
    if SafehouseInventoryTab and SafehouseInventoryTab._lastZones then
        for _, zone in ipairs(SafehouseInventoryTab._lastZones[playerNum] or {}) do
            for _, container in ipairs(zone.containers or {}) do addContainer(result, seen, container, player) end
        end
    end
    return result
end

local function containerDistance(container, player)
    local parent = safeCall(container, "getParent", nil)
    local square = safeCall(container, "getSourceGrid", nil) or safeCall(parent, "getSquare", nil)
    if not square then return 1000000 end
    local dx, dy = square:getX() - player:getX(), square:getY() - player:getY()
    return dx * dx + dy * dy
end

local function isUnsafeAppliance(container)
    local value = lower(safeCall(container, "getType", ""))
    return string.find(value, "stove", 1, true)
        or string.find(value, "oven", 1, true)
        or string.find(value, "washer", 1, true)
        or string.find(value, "dryer", 1, true)
end

local function containerLabel(container)
    local parent = safeCall(container, "getParent", nil)
    local data = safeCall(parent, "getModData", nil)
    if not data then return "" end
    return lower(data.SmarterStorage_Name or data.renameEverything_name or data.RenameContainer_CustomName or "")
end

local function itemDescriptor(item)
    local category = lower(ItemRules.getCategory(item))
    return table.concat({
        category,
        lower(safeCall(item, "getCategory", "")),
        lower(safeCall(item, "getDisplayCategory", "")),
        lower(safeCall(item, "getFullType", "")),
        lower(safeCall(item, "getDisplayName", "")),
    }, " ")
end

local TAG_WORDS = {
    weapons = { "melee", "ranged", "weapon" },
    ammo = { "ammo", "ammunition" },
    medical = { "medical", "firstaid", "first aid", "medicine" },
    clothing = { "clothing", "armor", "armour" },
    electronics = { "electronics", "electronic", "device", "radio" },
    food = { "food", "edible", "drink" },
    literature = { "literature", "book", "magazine", "map" },
    tools = { "tool" },
    media = { "media", "cassette", "vhs", "cd" },
    equipment = { "equipment", "container" },
    gardening = { "gardening", "farming", "seed" },
    vehicles = { "vehicle", "mechanic", "carpart", "car part" },
}

local function tagMatches(container, item)
    local label = containerLabel(container)
    if label == "" then return false end
    local descriptor = itemDescriptor(item)
    if string.find(descriptor, label, 1, true) then return true end
    for tag, words in pairs(TAG_WORDS) do
        if string.find(label, tag, 1, true) then
            for _, word in ipairs(words) do
                if string.find(descriptor, word, 1, true) then return true end
            end
        end
    end
    return false
end

local function hasSameType(container, item, staged)
    local fullType = tostring(safeCall(item, "getFullType", ""))
    local items = safeCall(container, "getItems", nil)
    if items then
        for index = 0, items:size() - 1 do
            if tostring(safeCall(items:get(index), "getFullType", "")) == fullType then return true end
        end
    end
    for _, candidate in ipairs(staged or {}) do
        if tostring(safeCall(candidate, "getFullType", "")) == fullType then return true end
    end
    return false
end

local function eligibleItem(item, player)
    if not item or ItemRules.isLocked(item) or safeCall(item, "isFavorite", false) then return false end
    if Capacity.isEquippedItem(item, player) or SIO.isPendingEquip(item) then return false end
    if Keychain.isKey(item) or Keychain.isKeychainItem(item) then return false end
    if safeCall(item, "IsInventoryContainer", false) then return false end
    return true
end

local function bestDestination(item, containers, assigned, player)
    local best, bestScore = nil, nil
    for _, container in ipairs(containers) do
        if not isUnsafeAppliance(container) then
            local staged = assigned[container] or {}
            local routed = hasSameType(container, item, staged) and 2 or (tagMatches(container, item) and 1 or 0)
            if routed > 0 then
                local trial = {}
                for _, existing in ipairs(staged) do table.insert(trial, existing) end
                table.insert(trial, item)
                if Grid.canAcceptItems(container, trial) then
                    local score = routed * 1000000 - containerDistance(container, player)
                    if not bestScore or score > bestScore then best, bestScore = container, score end
                end
            end
        end
    end
    return best
end

function QuickStore.run(panel)
    local player = panel and getSpecificPlayer(panel.playerNum or 0) or nil
    if not player then return 0 end
    local containers = nearbyContainers(player)
    if #containers == 0 then
        SIO.notify(player, SIO.getText("UI_SIO_QuickStoreNoContainers", "No suitable storage containers are available."))
        return 0
    end

    local assigned, order = {}, {}
    for _, item in ipairs(Capacity.collectItems(player:getInventory())) do
        if eligibleItem(item, player) then
            local destination = bestDestination(item, containers, assigned, player)
            if destination then
                if not assigned[destination] then assigned[destination] = {}; table.insert(order, destination) end
                table.insert(assigned[destination], item)
            end
        end
    end
    table.sort(order, function(a, b) return containerDistance(a, player) < containerDistance(b, player) end)

    local queued = 0
    for _, destination in ipairs(order) do
        queued = queued + Transfers.queueItems(player, assigned[destination], destination)
    end
    if queued == 0 then
        SIO.notify(player, SIO.getText("UI_SIO_QuickStoreNone", "Nothing matched nearby storage contents or tags."))
    else
        SIO.notify(player, SIO.formatText("UI_SIO_QuickStoreQueued", "Quick Store queued %d item(s).", queued))
    end
    return queued
end

return QuickStore
