require("ISUI/ISInventoryPane")
require("ISUI/ISInventoryPage")
require("ISUI/ISInventoryPaneContextMenu")
require("ISUI/ISCraftingUI")
require("TimedActions/ISInventoryTransferAction")
require("TimedActions/ISInventoryTransferUtil")
require("TimedActions/ISTransferAction")

local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local ItemRules = require("SIO/SIO_ItemRules")
local Compatibility = require("SIO/SIO_Compatibility")
local unpackValues = table.unpack or unpack

local function pack(...)
    return { n = select("#", ...), ... }
end

local function inventoryTetrisEnabled()
    local hard = Compatibility.getConflicts()
    return #hard > 0
end

if inventoryTetrisEnabled() then
    SIO.warn("Inventory Tetris is enabled; Survival Inventory Overhaul has disabled itself.")
    Events.OnCreatePlayer.Add(function(_, player)
        SIO.notify(player, SIO.getText("UI_SIO_Incompatible", "Inventory Tetris must be disabled."))
    end)
    return
end

local CarryWeightIntegration = require("SIO/SIO_CarryWeightIntegration")
local Hooks = require("SIO/SIO_HookManager")
local GridPanel = require("SIO/SIO_GridPanel")
local EquipmentPanel = require("SIO/SIO_EquipmentPanel")
require("SIO/SIO_Equipment")
require("SIO/SIO_Tooltips")
require("SIO/SIO_OverflowSafety")
require("SIO/SIO_KeychainAuto")
require("SIO/SIO_NetworkClient")
require("SIO/SIO_AutoLoot")
require("SIO/SIO_VirtualInventoryCompat")
require("SIO/SIO_ModOptions")
require("SIO/SIO_WelcomePanel")
Compatibility.activateAdapters()
Events.OnGameStart.Add(Compatibility.activateAdapters)

SIO.equipmentPanels = SIO.equipmentPanels or {}

local function hoveringSIOEquipment(page)
    local panel = page and page.SIOEquipmentPanel or nil
    return panel and panel.getIsVisible and panel:getIsVisible()
        and panel.isReallyVisible and panel:isReallyVisible()
        and panel.isMouseOver and panel:isMouseOver()
end

local function activeSIODragForPage(page)
    local drag = SIO.drag or SIO.equipmentDrag
    local source = drag and drag.sourcePanel or nil
    if not source then return false end
    return page and (source.playerNum == nil or page.player == nil or source.playerNum == page.player)
end

-- The paper doll is a separate top-level window. Vanilla therefore treats a
-- click on it as a click outside an unpinned inventory and immediately starts
-- collapsing the inventory page. Treat the linked paper doll as part of that
-- page for auto-collapse purposes while preserving normal unpinned behavior
-- everywhere else.
Hooks.install(ISInventoryPage, "onMouseMoveOutside", "equipment-panel-keeps-inventory-open", function(nextFunction)
    return function(self, ...)
        if hoveringSIOEquipment(self) or activeSIODragForPage(self) then
            self.mouseOver = false
            self.collapseCounter = 0
            if self.isCollapsed then
                self.isCollapsed = false
                if self.clearMaxDrawHeight then self:clearMaxDrawHeight() end
            end
            return
        end
        return nextFunction(self, ...)
    end
end)

local function ignoreEquipmentPanelOutsideClick(nextFunction)
    return function(self, ...)
        if hoveringSIOEquipment(self) or activeSIODragForPage(self) then
            self.collapseCounter = 0
            return
        end
        return nextFunction(self, ...)
    end
end

Hooks.install(ISInventoryPage, "onMouseDownOutside", "equipment-panel-left-click-is-inside", ignoreEquipmentPanelOutsideClick)
Hooks.install(ISInventoryPage, "onRightMouseDownOutside", "equipment-panel-right-click-is-inside", ignoreEquipmentPanelOutsideClick)
Hooks.install(ISInventoryPage, "collapseNow", "equipment-panel-blocks-linked-collapse", function(nextFunction)
    return function(self, ...)
        if hoveringSIOEquipment(self) or activeSIODragForPage(self) then
            self.collapseCounter = 0
            return
        end
        return nextFunction(self, ...)
    end
end)

Hooks.install(ISInventoryPage, "createChildren", "inventory-page-create-children", function(nextFunction)
    return function(self, ...)
        nextFunction(self, ...)
        if self.onCharacter and not self.SIOEquipmentPanel then
            self.SIOEquipmentPanel = EquipmentPanel:new(self, self.player)
            self.SIOEquipmentPanel:initialise()
            self.SIOEquipmentPanel:addToUIManager()
            table.insert(SIO.equipmentPanels, self.SIOEquipmentPanel)
            if self.equipmentUiPanel then
                self.equipmentUiPanel:setVisible(false)
                self.equipmentUiPanel.isClosed = true
            end
            local oldRemove = self.removeFromUIManager
            self.removeFromUIManager = function(page)
                if page.SIOEquipmentPanel then page.SIOEquipmentPanel:removeFromUIManager() end
                return oldRemove(page)
            end
        end
    end
end)

-- The one-shot setVisible(false) above (in createChildren) is not reliable:
-- vanilla can re-show self.equipmentUiPanel after this fires, or the timing
-- of self.onCharacter doesn't line up. Re-assert it hidden every frame the
-- Main page renders instead - cheap (a single visibility check) and immune
-- to vanilla re-showing it later.
Hooks.install(ISInventoryPage, "prerender", "inventory-page-force-hide-vanilla-equip-panel", function(nextFunction)
    return function(self, ...)
        nextFunction(self, ...)
        local vanillaEquipPanel = self.equipmentUiPanel
        if vanillaEquipPanel then
            if vanillaEquipPanel.getIsVisible and vanillaEquipPanel:getIsVisible() then
                vanillaEquipPanel:setVisible(false)
            end
            vanillaEquipPanel.isClosed = true
        end
    end
end)

local function setVanillaChildrenVisible(pane, visible)
    local names = { "expandAll", "collapseAll", "filterMenu", "nameHeader", "typeHeader", "contextButton1", "contextButton2", "contextButton3", "vscroll" }
    for _, name in ipairs(names) do
        local child = pane[name]
        if child and child.setVisible then child:setVisible(visible) end
    end
end

Hooks.install(ISInventoryPane, "createChildren", "inventory-pane-create-children", function(nextFunction)
    return function(self, ...)
        nextFunction(self, ...)
        setVanillaChildrenVisible(self, false)
        if not self.SIOGridPanel then
            self.SIOGridPanel = GridPanel:new(0, 0, self.width, self.height, self, self.player or 0)
            self.SIOGridPanel:initialise()
            self.SIOGridPanel:instantiate()
            self:addChild(self.SIOGridPanel)
        end
        self.SIOGridPanel:bringToTop()
    end
end)

Hooks.install(ISInventoryPane, "onResize", "inventory-pane-resize", function(nextFunction)
    return function(self, ...)
        nextFunction(self, ...)
        local grid = self.SIOGridPanel
        if grid then
            if grid.width ~= self.width or grid.height ~= self.height then
                grid:setWidth(self.width)
                grid:setHeight(self.height)
                -- setWidth/setHeight do NOT fire onResize on a UIElement, so
                -- the anchored header children (searchButton with anchorRight,
                -- searchEntry with anchorLeft+Right, scrollbars) kept stale
                -- geometry until something else moved them. Fire it manually.
                grid:onResize()
            end
            grid.dirty = true
            grid.contentPixelHeight = nil
        end
    end
end)

Hooks.install(ISInventoryPane, "refreshContainer", "inventory-pane-refresh", function(nextFunction)
    return function(self, ...)
        nextFunction(self, ...)
        if self.SIOGridPanel then
            self.SIOGridPanel:setContainer(self.inventory)
            self.SIOGridPanel.dirty = true
        end
    end
end)

Hooks.install(ISInventoryPage, "refreshBackpacks", "inventory-page-refresh-backpacks", function(nextFunction)
    return function(self, ...)
        nextFunction(self, ...)
        if self.onCharacter then
            local player = getSpecificPlayer(self.player)
            local mainInventory = player and player:getInventory() or nil
            if mainInventory then
                self.inventoryPane.inventory = mainInventory
                if self.inventoryPane.SIOGridPanel then self.inventoryPane.SIOGridPanel:setContainer(mainInventory) end
                for _, button in ipairs(self.backpacks or {}) do
                    if button and button.setVisible then
                        button:setVisible(true)
                    end
                end
            end
        end
    end
end)

local function utiInventoryPanePrerender(self)
    ISPanel.prerender(self)
    setVanillaChildrenVisible(self, false)
    if self.SIOGridPanel then self.SIOGridPanel:bringToTop() end
end

local function utiInventoryPaneRender() end

Hooks.claim(ISInventoryPane, "prerender", "inventory-pane-exclusive-prerender", utiInventoryPanePrerender)
Hooks.claim(ISInventoryPane, "render", "inventory-pane-exclusive-render", utiInventoryPaneRender)

-- Vanilla Transfer All and Loot All build their own item lists and call this
-- method directly, bypassing SIO_Transfers.  Remove locked items before the
-- list is sorted or any timed actions are created, so a bulk operation treats
-- them exactly like favourites/equipped gear and continues with the rest.
Hooks.install(ISInventoryPane, "transferItemsByWeight", "bulk-transfer-skip-locked", function(nextFunction)
    return function(self, items, container, ...)
        local unlocked = {}
        for _, item in ipairs(items or {}) do
            if not ItemRules.isLocked(item) then table.insert(unlocked, item) end
        end
        if #unlocked == 0 then return end
        return nextFunction(self, unlocked, container, ...)
    end
end)

local function withUnlimitedWeight(container, callback, ...)
    if instanceof(container, "InventoryContainer") then container = container:getInventory() end
    if not container or container:getType() == "floor" then return callback(...) end
    local player = getPlayer and getPlayer() or nil
    local ignoreWeight = Capacity.isPlayerContainer(container, player)
        or (Capacity.isWorldStorageContainer(container) and not Capacity.isVehicleContainer(container))
    if not ignoreWeight then return callback(...) end
    local originalCapacity = container:getCapacity()
    container:setCapacity(100000)
    local results = pack(pcall(callback, ...))
    container:setCapacity(originalCapacity)
    if not results[1] then error(results[2]) end
    return unpackValues(results, 2, results.n)
end

-- Many vanilla item-use callbacks temporarily transfer an item from a nested
-- carried/world container into the player's main inventory, perform the use,
-- then return it.  A positional lock must not invalidate those internal timed
-- actions, but it must continue to reject ordinary player-initiated movement.
local lockedUseTransferItems = setmetatable({}, { __mode = "k" })

local function markLockedUseItems(value, delta)
    if not value then return end
    if instanceof(value, "InventoryItem") then
        if ItemRules.isLocked(value) then
            local count = (lockedUseTransferItems[value] or 0) + delta
            lockedUseTransferItems[value] = count > 0 and count or nil
        end
        return
    end
    if value.size and value.get then
        for index = 0, value:size() - 1 do markLockedUseItems(value:get(index), delta) end
    elseif type(value) == "table" then
        for _, item in ipairs(value) do markLockedUseItems(item, delta) end
    end
end

local function withLockedUseScope(value, callback, ...)
    markLockedUseItems(value, 1)
    local results = pack(pcall(callback, ...))
    markLockedUseItems(value, -1)
    if not results[1] then error(results[2]) end
    return unpackValues(results, 2, results.n)
end

Hooks.install(ISInventoryPaneContextMenu, "transferIfNeeded", "locked-item-use-transfer-scope", function(nextFunction)
    return function(playerObj, item, ...)
        return withLockedUseScope(item, nextFunction, playerObj, item, ...)
    end
end)

-- Vanilla creates the return-to-bag transfer after transferIfNeeded() has
-- finished. Treat that return as part of the same use action, while ordinary
-- manual movement of a locked item remains blocked.
Hooks.install(ISCraftingUI, "ReturnItemToContainer", "locked-item-use-return-scope", function(nextFunction)
    return function(playerObj, item, container, ...)
        return withLockedUseScope(item, nextFunction, playerObj, item, container, ...)
    end
end)

Hooks.install(ISInventoryTransferUtil, "newInventoryTransferAction", "locked-item-tag-use-transfer", function(nextFunction)
    return function(character, item, source, destination, ...)
        local action = nextFunction(character, item, source, destination, ...)
        if action and item and lockedUseTransferItems[item] then action.SIO_lockedUseTransfer = true end
        return action
    end
end)

Hooks.install(ISInventoryTransferAction, "isValid", "inventory-transfer-valid", function(nextFunction)
    return function(self, ...)
        if self.item and ItemRules.isLocked(self.item) and not self.SIO_lockedUseTransfer then
            if not self.SIO_notified then SIO.notify(self.character, SIO.getText("UI_SIO_Locked", "This item is locked in place.")); self.SIO_notified = true end
            return false
        end
        if self.item and self.destContainer and self.srcContainer ~= self.destContainer then
            local canFit, reason = Grid.canAccept(self.destContainer, self.item)
            if not canFit then
                if not self.SIO_notified then
                    local text
                    if reason == "nesting" then
                        text = SIO.getText("UI_SIO_NoNesting", "Filled containers cannot be nested.")
                    elseif reason == "invalid" then
                        text = SIO.getText("UI_SIO_KeychainOnly", "Only keys can be stored in a key ring.")
                    else
                        text = SIO.getText("UI_SIO_NoRoom", "No tile space available.")
                    end
                    SIO.notify(self.character, text)
                    self.SIO_notified = true
                end
                return false
            end
        end
        return withUnlimitedWeight(self.destContainer, nextFunction, self, ...)
    end
end)

Hooks.install(ISInventoryTransferAction, "perform", "inventory-transfer-perform", function(nextFunction)
    return function(self, ...)
        local source, destination = self.srcContainer, self.destContainer
        local result = nextFunction(self, ...)
        if source then Grid.reconcile(source) end
        if destination then Grid.reconcile(destination) end
        return result
    end
end)

local function utiInventoryTransferFloorHasRoom(self, square, item)
    return Grid.canAccept(self.destContainer, item)
end

local function utiTransferFloorHasRoom(self, square, character, item, destination)
    return Grid.canAccept(destination, item)
end

Hooks.claim(ISInventoryTransferAction, "floorHasRoomFor", "inventory-transfer-floor-room", utiInventoryTransferFloorHasRoom)
Hooks.claim(ISTransferAction, "floorHasRoomFor", "transfer-floor-room", utiTransferFloorHasRoom)

Hooks.install(ISInventoryPane, "canPutIn", "inventory-pane-can-put-in", function(nextFunction)
    return function(self, ...)
        local actual = ISInventoryPane.getActualItems(ISMouseDrag.dragging)
        local tileFit = false
        for _, item in ipairs(actual or {}) do
            if Grid.canAccept(self.inventory, item) then tileFit = true break end
        end
        if not tileFit then return false end
        return withUnlimitedWeight(self.inventory, nextFunction, self, ...)
    end
end)

Hooks.install(ISInventoryPage, "canPutIn", "inventory-page-can-put-in", function(nextFunction)
    return function(self, ...)
        local container = self.mouseOverButton and self.mouseOverButton.inventory or nil
        if container then
            local actual = ISInventoryPane.getActualItems(ISMouseDrag.dragging)
            local tileFit = false
            for _, item in ipairs(actual or {}) do
                if Grid.canAccept(container, item) then tileFit = true break end
            end
            if not tileFit then return false end
        end
        return withUnlimitedWeight(container, nextFunction, self, ...)
    end
end)

Hooks.install(ISInventoryPaneContextMenu, "hasRoomForAny", "inventory-context-has-room", function(nextFunction)
    return function(player, container, items, ...)
        if instanceof(container, "InventoryContainer") then container = container:getInventory() end
        if not container then return false end
        for _, item in ipairs(items or {}) do
            if Grid.canAccept(container, item) then
                return withUnlimitedWeight(container, nextFunction, player, container, items, ...)
            end
        end
        return false
    end
end)

local function onRotateKey(key)
    if key ~= Keyboard.KEY_R then return end
    if isShiftKeyDown and isShiftKeyDown() then
        local panel = SIO.hoveredPanel
        if not (panel and panel.getIsVisible and panel:getIsVisible()
            and panel.isReallyVisible and panel:isReallyVisible()
            and panel.spec and panel.spec.kind ~= "virtual") then
            panel = nil
            for _, candidate in ipairs(SIO.panels or {}) do
                if candidate.isPlayerInventory and candidate.getIsVisible and candidate:getIsVisible()
                    and candidate.isReallyVisible and candidate:isReallyVisible() then
                    panel = candidate
                    break
                end
            end
        end
        if panel and panel.container then panel:organize("compact") end
        return
    end
    if SIO.drag then
        if SIO.drag.manualLocked then return end
        if #(SIO.drag.entries or {}) <= 1 then
            if not ItemRules.getDefinition(SIO.drag.entry.item).rotatable then return end
            local from = SIO.drag.angle or ((SIO.drag.entry.turns or 0) * 90)
            SIO.drag.turnDelta = ((SIO.drag.turnDelta or 0) + 1) % 4
            SIO.drag.rotated = SIO.drag.turnDelta % 2 == 1
            local to = (SIO.drag.targetAngle or from) + 90
            SIO.drag.targetAngle = to
            SIO.drag.angleAnimation = { from = from, to = to, start = getTimestampMs() + 45, duration = 145 }
        end
        return
    end
    local panel = SIO.hoveredPanel
    if panel and panel.hoveredEntry and panel.container then
        panel:rotateEntry(panel.hoveredEntry.id)
    end
end

Events.OnKeyPressed.Add(onRotateKey)

local function recomputeWeight(player)
    CarryWeightIntegration.recompute(player)
end

Events.OnClothingUpdated.Add(recomputeWeight)
Events.OnEquipSecondary.Add(function(player)
    if not player then return end
    Grid.reconcile(player:getInventory())
    recomputeWeight(player)
end)
Events.LevelPerk.Add(function(player, perk)
    if perk == Perks.Strength then recomputeWeight(player) end
end)
Events.OnCreatePlayer.Add(function(_, player)
    Grid.reconcile(player:getInventory())
    recomputeWeight(player)
    SIO.pendingDefaultInventoryPosition = { player = player, ticks = 12 }
    local _, softConflicts = Compatibility.getConflicts()
    if #softConflicts > 0 and not SIO.softConflictNotified then
        SIO.softConflictNotified = true
        SIO.notify(player, SIO.getText("UI_SIO_EquipmentUIDetected", "Equipment UI detected. Its panel is hidden while Survival Inventory Overhaul is active."))
    end
end)
Events.OnContainerUpdate.Add(function()
    for _, panel in ipairs(SIO.panels) do panel.dirty = true end
end)

Events.OnTick.Add(function()
    -- EquipmentPanel:update already handles drag completion. Visibility and
    -- positioning are synchronized here so a hidden panel can be restored.
    for _, panel in ipairs(SIO.equipmentPanels) do
        if panel and panel.syncWithInventory then panel:syncWithInventory() end
    end
    local pending = SIO.pendingDefaultInventoryPosition
    if not pending then return end
    pending.ticks = pending.ticks - 1
    if pending.ticks > 0 then return end
    SIO.pendingDefaultInventoryPosition = nil
    if not SIO.Settings.inventoryOnRight() then return end
    local data = pending.player:getModData()
    data.SIO = data.SIO or {}
    if (data.SIO.defaultPositionVersion or 0) >= 2 then return end
    local page = getPlayerInventory(pending.player:getPlayerNum())
    if not page then return end
    local screenWidth = getCore():getScreenWidth()
    local screenHeight = getCore():getScreenHeight()
    local desiredWidth = math.max(400, math.min(560, SIO.Settings.playerGridWidth() * SIO.Settings.tileSize() + 48, screenWidth - 300))
    local desiredHeight = math.max(420, math.min(560, screenHeight - 90))
    page:setWidth(desiredWidth)
    page:setHeight(desiredHeight)
    page:setX(math.max(4, screenWidth - desiredWidth - 8))
    page:setY(math.max(8, page:getY()))
    if page.onInventoryContainerSizeChanged then page:onInventoryContainerSizeChanged() end
    if page.inventoryPane and page.inventoryPane.onResize then page.inventoryPane:onResize() end
    data.SIO.defaultPositionApplied = true
    data.SIO.defaultPositionVersion = 2
end)
