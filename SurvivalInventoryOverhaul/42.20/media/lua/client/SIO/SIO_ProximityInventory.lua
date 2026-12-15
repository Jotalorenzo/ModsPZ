require("ISUI/ISInventoryPage")
require("ISUI/ISInventoryPaneContextMenu")

local SIO = require("SIO/SIO_Core")
local ItemRules = require("SIO/SIO_ItemRules")
local Compatibility = require("SIO/SIO_Compatibility")
local Hooks = require("SIO/SIO_HookManager")

local Proximity = { containers = {}, buttons = {} }

-- Retained only as an internal reference implementation. Unified Tile
-- Inventory no longer creates its own merged Nearby tab; compatibility is
-- provided by SIO_VirtualInventoryCompat when an external mod is active.
local BUILTIN_PROXIMITY_ENABLED = false
if not BUILTIN_PROXIMITY_ENABLED then
    Proximity.disabled = true
    return Proximity
end

local function externalInstalled()
    return Compatibility.isModActive("ProximityInventory") or Compatibility.isModActive("proximity-inventory-b42")
end

function Proximity.getContainer(playerNum)
    if Proximity.containers[playerNum] then return Proximity.containers[playerNum] end
    local container = ItemContainer.new("SIOProximity", nil, nil)
    container:setExplored(true)
    container:setOnlyAcceptCategory("none")
    container:setCapacity(0)
    Proximity.containers[playerNum] = container
    return container
end

local function canInclude(container, player)
    if not container then return false end
    local kind = tostring(container:getType())
    if kind == "SIOProximity" or kind == "proxInv" or kind == "local" then return false end
    local parent = container:getParent()
    if parent and instanceof(parent, "IsoThumpable") and parent:isLockedToCharacter(player) then return false end
    return true
end

local function beginRefresh(page)
    local proxy = Proximity.getContainer(page.player)
    proxy:clear()
    local texture = getTexture("media/ui/Panel_Icon_Inventory.png") or getTexture("media/ui/Panel_Icon_Crate.png")
    Proximity.buttons[page.player] = page:addContainerButton(proxy, texture, "Nearby")
end

local function addItems(page)
    local button = Proximity.buttons[page.player]
    if not button then return end
    local proxy, player = button.inventory, getSpecificPlayer(page.player)
    local seen, tiles = {}, 0
    for _, sourceButton in ipairs(page.backpacks or {}) do
        local source = sourceButton.inventory
        if source ~= proxy and canInclude(source, player) then
            local items = source:getItems()
            for index = 0, items:size() - 1 do
                local item = items:get(index)
                local id = SIO.itemId(item)
                if not seen[id] then
                    seen[id] = true
                    proxy:getItems():add(item)
                    local definition = ItemRules.getDefinition(item)
                    tiles = tiles + math.max(1, definition.width * definition.height)
                end
            end
        end
    end
    proxy:getModData().SIOVirtualTiles = math.max(80, math.ceil(tiles * 2 + 16))
end

local function endRefresh(page)
    local button = Proximity.buttons[page.player]
    if not button then return end
    local proxy = button.inventory
    page.inventoryPane.inventory = proxy
    page.inventoryPane.lastinventory = proxy
    page.inventory = proxy
    page.selectedButton = button
    page.title = "Nearby"
    for _, candidate in ipairs(page.backpacks or {}) do
        candidate:setBackgroundRGBA(candidate == button and 0.7 or 0, candidate == button and 0.7 or 0, candidate == button and 0.7 or 0, candidate == button and 1 or 0)
    end
    page.inventoryPane:refreshContainer()
end

Events.OnRefreshInventoryWindowContainers.Add(function(page, state)
    if externalInstalled() or not BUILTIN_PROXIMITY_ENABLED or page.onCharacter then return end
    if state == "begin" then beginRefresh(page)
    elseif state == "buttonsAdded" then addItems(page)
    elseif state == "end" then endRefresh(page) end
end)

-- Synthetic nearby containers contain references only. Keeping them out of
-- crafting/container discovery prevents recipes from counting those references
-- a second time in both single-player and multiplayer.
Hooks.install(ISInventoryPaneContextMenu, "getContainers", "uti-proximity-context-containers", function(nextFunction)
    return function(character, ...)
        local result = nextFunction(character, ...)
        if result and character then result:remove(Proximity.getContainer(character:getPlayerNum())) end
        return result
    end
end)

local ok = pcall(require, "ISUI/ISCraftingUI")
if ok and ISCraftingUI and ISCraftingUI.getContainers then
    Hooks.install(ISCraftingUI, "getContainers", "uti-proximity-crafting-containers", function(nextFunction)
        return function(self, ...)
            local result = nextFunction(self, ...)
            if self.containerList then self.containerList:remove(Proximity.getContainer(self.playerNum or 0)) end
            return result
        end
    end)
end

return Proximity
