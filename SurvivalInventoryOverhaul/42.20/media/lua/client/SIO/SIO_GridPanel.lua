require("ISUI/ISPanel")
require("ISUI/ISButton")
require("ISUI/ISContextMenu")
require("ISUI/ISInventoryItem")
require("ISUI/ISInventoryPaneContextMenu")
require("ISUI/ISTextEntryBox")
require("ISUI/ISToolTipInv")

local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local ItemRules = require("SIO/SIO_ItemRules")
local Search = require("SIO/SIO_Search")
local Keychain = require("SIO/SIO_Keychain")
local Transfers = require("SIO/SIO_Transfers")
local QuickSlots = require("SIO/SIO_QuickSlots")

SIO.panels = SIO.panels or {}
SIO.drag = SIO.drag or nil
SIO.quickAction = SIO.quickAction or nil

local GridPanel = ISPanel:derive("SIOGridPanel")

local COLORS = {
    background = { r = 0.035, g = 0.040, b = 0.045, a = 0.98 },
    header = { r = 0.075, g = 0.080, b = 0.085, a = 0.98 },
    border = { r = 0.73, g = 0.43, b = 0.14, a = 0.85 },
    cell = { r = 0.10, g = 0.105, b = 0.11, a = 0.82 },
    cellAlt = { r = 0.125, g = 0.13, b = 0.135, a = 0.82 },
    item = { r = 0.19, g = 0.205, b = 0.22, a = 0.92 },
    selected = { r = 0.67, g = 0.36, b = 0.10, a = 0.95 },
    hover = { r = 0.90, g = 0.58, b = 0.20, a = 0.95 },
    invalid = { r = 0.65, g = 0.10, b = 0.08, a = 0.95 },
}

local CATEGORY_FILLS = {
    food = { r = 0.12, g = 0.32, b = 0.16, a = 0.76 },
    fluid = { r = 0.10, g = 0.23, b = 0.38, a = 0.76 },
    melee = { r = 0.29, g = 0.17, b = 0.40, a = 0.76 },
    ranged = { r = 0.29, g = 0.17, b = 0.40, a = 0.76 },
    tool = { r = 0.29, g = 0.17, b = 0.40, a = 0.76 },
    clothing = { r = 0.35, g = 0.23, b = 0.13, a = 0.76 },
}

local function itemFill(entry)
    if not SIO.Settings.useCategoryColors() then return COLORS.item end
    local category = string.lower(tostring(entry and entry.category or ""))
    return CATEGORY_FILLS[category] or COLORS.item
end

local function isVisiblePanel(panel)
    return panel and panel.getIsVisible and panel:getIsVisible() and panel:isReallyVisible()
end

local function hoveredLootContainerButton(playerNum)
    local page = getPlayerLoot and getPlayerLoot(playerNum or 0) or nil
    if not page or not page.backpacks then return nil, nil end
    for _, button in ipairs(page.backpacks) do
        local visible = not button.getIsVisible or button:getIsVisible()
        if visible and button.isMouseOver and button:isMouseOver() then return page, button end
    end
    return page, nil
end

local function modifierDown()
    return (isShiftKeyDown and isShiftKeyDown())
        or (isCtrlKeyDown and isCtrlKeyDown())
        or (isAltKeyDown and isAltKeyDown())
end

local function flattenEntries(entries)
    local items = {}
    for _, entry in ipairs(entries or {}) do
        for _, item in ipairs(entry.items or {}) do table.insert(items, item) end
    end
    return items
end

function GridPanel:initialise()
    ISPanel.initialise(self)
end

function GridPanel:createChildren()
    self.organizeButton = ISButton:new(6, 5, 78, 22, SIO.getText("UI_SIO_Organize", "Organize"), self, GridPanel.onOrganizeButton)
    self.organizeButton:initialise()
    self.organizeButton.backgroundColor = { r = 0.10, g = 0.105, b = 0.11, a = 0.95 }
    self.organizeButton.backgroundColorMouseOver = { r = 0.28, g = 0.18, b = 0.08, a = 0.95 }
    self.organizeButton.borderColor = SIO.copyTable(COLORS.border)
    self:addChild(self.organizeButton)
    self.gearButton = ISButton:new(88, 5, 48, 22, SIO.getText("UI_SIO_Gear", "Gear"), self, GridPanel.onGearButton)
    self.gearButton:initialise()
    self.gearButton.borderColor = SIO.copyTable(COLORS.border)
    self:addChild(self.gearButton)
    self.autoButton = ISButton:new(140, 5, 48, 22, SIO.getText("UI_SIO_AutoLoot", "Auto"), self, GridPanel.onAutoButton)
    self.autoButton:initialise()
    self.autoButton.borderColor = SIO.copyTable(COLORS.border)
    self:addChild(self.autoButton)
    self.storeButton = ISButton:new(192, 5, 82, 22, SIO.getText("UI_SIO_QuickStore", "Quick Store"), self, GridPanel.onQuickStoreButton)
    self.storeButton:initialise()
    self.storeButton.backgroundColor = { r = 0.10, g = 0.105, b = 0.11, a = 0.95 }
    self.storeButton.backgroundColorMouseOver = { r = 0.22, g = 0.28, b = 0.13, a = 0.95 }
    self.storeButton.borderColor = { r = 0.35, g = 0.67, b = 0.28, a = 0.90 }
    self:addChild(self.storeButton)

    self.searchButton = ISButton:new(math.max(6, self.width - 68), 5, 62, 22, SIO.getText("UI_SIO_Search", "Search"), self, GridPanel.onSearchButton)
    self.searchButton:initialise()
    self.searchButton.anchorLeft = false
    self.searchButton.anchorRight = true
    self.searchButton.backgroundColor = { r = 0.10, g = 0.105, b = 0.11, a = 0.95 }
    self.searchButton.backgroundColorMouseOver = { r = 0.28, g = 0.18, b = 0.08, a = 0.95 }
    self.searchButton.borderColor = SIO.copyTable(COLORS.border)
    self:addChild(self.searchButton)

    self.searchEntry = ISTextEntryBox:new("", 6, 61, math.max(80, self.width - 76), 24)
    self.searchEntry:initialise()
    self.searchEntry:instantiate()
    self.searchEntry.anchorLeft = true
    self.searchEntry.anchorRight = true
    self.searchEntry:setFont(UIFont.Small)
    self.searchEntry.target = self
    self.searchEntry.searchPanel = self
    self.searchEntry.onTextChangeFunction = GridPanel.onSearchTextChange
    self.searchEntry.onOtherKey = GridPanel.onSearchOtherKey
    self.searchEntry:setPlaceholderText(SIO.getText("UI_SIO_SearchPlaceholder", "Search items... (Ctrl+F)"))
    self.searchEntry:setClearButton(true)
    self.searchEntry.backgroundColor = { r = 0.045, g = 0.050, b = 0.055, a = 0.98 }
    self.searchEntry.borderColor = SIO.copyTable(COLORS.border)
    self.searchEntry:setVisible(false)
    self:addChild(self.searchEntry)
    self:addScrollBars()
end

-- Explicit onResize: the parent pane resizes this panel via plain
-- setWidth/setHeight (see SurvivalInventoryOverhaul_Client.lua), which never
-- fires onResize in the UIElement hierarchy. Without this, children relying
-- on anchors (searchButton anchorRight, searchEntry anchorLeft+Right) and the
-- scrollbars kept their old geometry after every pane resize.
function GridPanel:onResize()
    if ISPanel.onResize then ISPanel.onResize(self) end
    if self.searchButton then
        self.searchButton:setX(math.max(6, self.width - 68))
    end
    if self.searchEntry then
        self.searchEntry:setWidth(math.max(80, self.width - 76))
    end
end

function GridPanel:rebuildSearchMatches()
    self.searchMatches = {}
    self.searchMatchCount = 0
    local terms = self.searchTerms or {}
    for _, entry in ipairs(self.entries or {}) do
        if Search.matchesEntry(entry, terms) then
            self.searchMatches[entry.id] = true
            self.searchMatchCount = self.searchMatchCount + 1
        end
    end
end

function GridPanel:isEntryVisible(entry)
    if not entry then return false end
    if not self.searchTerms or #self.searchTerms == 0 then return true end
    return self.searchMatches and self.searchMatches[entry.id] == true
end

function GridPanel:onSearchTextChange(entryBox)
    self.searchQuery = entryBox and entryBox:getInternalText() or ""
    self.searchTerms = Search.terms(self.searchQuery)
    self:clearSelection()
    self.hoveredEntry = nil
    self:showTooltip(nil)
    self:rebuildSearchMatches()
end

function GridPanel.onSearchOtherKey(entryBox, key)
    if key == Keyboard.KEY_ESCAPE and entryBox.searchPanel then
        entryBox.searchPanel:setSearchVisible(false, false)
    end
end

function GridPanel:setSearchVisible(visible, focus)
    self.searchVisible = visible == true
    self.headerHeight = self.searchVisible and 89 or 62
    if self.searchEntry then
        self.searchEntry:setVisible(self.searchVisible)
        if self.searchVisible and focus then
            self.searchEntry:focus()
            self.searchEntry:selectAll()
        elseif not self.searchVisible then
            self.searchEntry:unfocus()
            if self.searchEntry:getInternalText() ~= "" then self.searchEntry:setText("") end
            self.searchQuery = ""
            self.searchTerms = {}
            self:clearSelection()
            self.hoveredEntry = nil
            self:showTooltip(nil)
            self:rebuildSearchMatches()
        end
    end
    if self.searchButton then
        self.searchButton.backgroundColor = self.searchVisible
            and { r = 0.30, g = 0.18, b = 0.07, a = 0.98 }
            or { r = 0.10, g = 0.105, b = 0.11, a = 0.95 }
    end
end

function GridPanel:onSearchButton()
    self:setSearchVisible(not self.searchVisible, true)
end

function GridPanel:onGearButton()
    local EquipmentPanel = require("SIO/SIO_EquipmentPanel")
    EquipmentPanel.toggle(self.playerNum)
end

function GridPanel:onAutoButton()
    local AutoLootPanel = require("SIO/SIO_AutoLootPanel")
    AutoLootPanel.toggle(self.playerNum, self)
end

function GridPanel:onQuickStoreButton()
    local QuickStore = require("SIO/SIO_QuickStore")
    QuickStore.run(self)
end

function GridPanel:setContainer(container)
    if self.container ~= container then
        self.container = container
        self:setYScroll(0)
        self:setXScroll(0)
        self.selectedIds = {}
        self.hoveredEntry = nil
        self.dirty = true
        self.contentPixelHeight = nil
    end
end

function GridPanel:refreshGrid()
    if not self.container then
        self.entries, self.overflow, self.spec, self.occupied = {}, {}, { slots = 0, width = 1 }, {}
        self.gridEntries, self.displaySlots = {}, 0
        self:rebuildSearchMatches()
        return
    end
    self.gridEntries, self.overflow, self.spec, self.occupied = Grid.reconcile(self.container, getSpecificPlayer(self.playerNum))
    if not self.gridEntries then self.gridEntries = {} end
    if not self.spec or not self.spec.width or self.spec.width < 1 then
        self.spec = { slots = 0, width = 1, kind = "world" }
    end
    self.entries = {}
    for _, entry in ipairs(self.gridEntries) do table.insert(self.entries, entry) end
    local temporaryEntries, displaySlots = Grid.makeOverflowEntries(self.container, self.overflow, self.spec)
    self.temporaryOverflowSafe = temporaryEntries ~= nil
    if temporaryEntries then
        for _, entry in ipairs(temporaryEntries) do table.insert(self.entries, entry) end
    end
    self.displaySlots = math.max(0, tonumber(displaySlots) or tonumber(self.spec.slots) or 0)
    local existing = {}
    for _, entry in ipairs(self.entries) do existing[entry.id] = true end
    for id in pairs(self.selectedIds or {}) do
        if not existing[id] then self.selectedIds[id] = nil end
    end
    self.isPlayerInventory = self.spec.kind == "player"
    if self.organizeButton then
        self.organizeButton:setVisible(true)
        self.organizeButton:setTitle(self.spec.kind == "virtual" and SIO.getText("UI_SIO_TakeAll", "Take All") or SIO.getText("UI_SIO_Organize", "Organize"))
    end
    if self.gearButton then self.gearButton:setVisible(self.isPlayerInventory and SIO.Settings.showEquipmentPanel()) end
    if self.autoButton then self.autoButton:setVisible(self.isPlayerInventory and SIO.Settings.autoLootSystem()) end
    if self.storeButton then self.storeButton:setVisible(self.isPlayerInventory) end
    self:rebuildSearchMatches()
    self.dirty = false
end

function GridPanel:isSelected(entry)
    return entry and self.selectedIds and self.selectedIds[entry.id] == true
end

function GridPanel:clearSelection()
    self.selectedIds = {}
end

function GridPanel:selectOnly(entry)
    self.selectedIds = {}
    if entry then self.selectedIds[entry.id] = true end
end

function GridPanel:toggleSelection(entry)
    if not entry then return end
    self.selectedIds = self.selectedIds or {}
    self.selectedIds[entry.id] = not self.selectedIds[entry.id] or nil
end

function GridPanel:getSelectedEntries(fallback)
    local result = {}
    for _, entry in ipairs(self.entries or {}) do
        if self:isEntryVisible(entry) and self:isSelected(entry) then table.insert(result, entry) end
    end
    if #result == 0 and fallback and self:isEntryVisible(fallback) then table.insert(result, fallback) end
    return result
end

function GridPanel:getTileSize()
    local baseTile = SIO.Settings.tileSize()
    local kind = self.spec and self.spec.kind or nil

    -- Player inventory and virtual/aggregate views keep a fixed tile size -
    -- their column count is a deliberate setting (SIO.Settings.playerGridWidth
    -- / virtualRule.width), not something that should visually stretch.
    if kind == "player" or kind == "virtual" then
        return baseTile
    end

    if not self.spec or not self.spec.width or self.spec.width < 1 then
        return baseTile
    end

    -- Everything else (world containers, floor, corpses, vehicle trunks,
    -- etc. - generic, no per-kind branching) fills the panel's available
    -- width: growing the panel zooms the grid in instead of leaving dead
    -- space, and shrinking it zooms out, instead of a fixed pixel size.
    -- This never touches spec.width itself (column count, and therefore
    -- item x/y positions, stay exactly as reconciled/shared with the
    -- server) - only how big each of those columns is drawn on THIS client.
    -- Reserve the scrollbar's width: the grid was drawn underneath the
    -- vertical scrollbar, so the rightmost column (and item hover/click
    -- areas, which use the same tile size) slid under it on wide panels.
    local chrome = 12
    if self.vscroll and self.vscroll.getIsVisible and self.vscroll:getIsVisible() then
        chrome = chrome + (self.vscroll.getWidth and self.vscroll:getWidth() or 0)
    end
    local availableWidth = math.max(1, self.width - chrome)
    local fitTile = math.floor(availableWidth / self.spec.width)
    local minTile = baseTile
    local maxTile = baseTile * 2
    return math.max(minTile, math.min(maxTile, fitTile))
end

function GridPanel:getScrollAreaHeight()
    -- The fixed toolbar/search header is not part of the scrolling viewport.
    -- Vanilla's default returns the full panel height, which lets the
    -- scrollbar clamp to a partial tile and desynchronizes the custom grid.
    return math.max(1, self.height - self.headerHeight)
end

function GridPanel:getGridOrigin()
    -- Grid coordinates stay in the panel's scrollable content space.  PZ's
    -- UIElement renderer applies getYScroll() to ordinary drawing calls.
    -- Adding it here as well makes cells move twice while the custom rotated
    -- icon quad moves once, separating icons from their tiles on large grids.
    return 6, self.headerHeight
end

function GridPanel:getCellAt(x, y)
    if not self.spec then return nil, nil end
    local originX = 6
    local tile = self:getTileSize()
    -- Mouse coordinates supplied by UIElement (including getMouseY()) are
    -- already converted into the same scrollable content space.
    local contentY = y - self.headerHeight
    local cellX = math.floor((x - originX) / tile)
    local cellY = math.floor(contentY / tile)
    if cellX < 0 or cellX >= self.spec.width or cellY < 0 then return nil, nil end
    local index = cellY * self.spec.width + cellX
    if index >= (self.displaySlots or self.spec.slots) then return nil, nil end
    return cellX, cellY
end

function GridPanel:entryAtCell(cellX, cellY)
    if cellX == nil then return nil end
    for _, entry in ipairs(self.entries or {}) do
        if self:isEntryVisible(entry)
            and cellX >= entry.x and cellX < entry.x + entry.width
            and cellY >= entry.y and cellY < entry.y + entry.height then
            return entry
        end
    end
    return nil
end

function GridPanel:entryAtMouse(x, y)
    local cellX, cellY = self:getCellAt(x, y)
    return self:entryAtCell(cellX, cellY), cellX, cellY
end

function GridPanel:showTooltip(entry)
    local item = entry and entry.item or nil
    if item and self.toolRender and self.toolRender.item == item and self.toolRender:isVisible() then return end
    if item then
        if not self.toolRender then
            self.toolRender = ISToolTipInv:new(item)
            self.toolRender:initialise()
            self.toolRender:setOwner(self)
            self.toolRender:setCharacter(getSpecificPlayer(self.playerNum))
        else
            self.toolRender:setItem(item)
        end
        self.toolRender.tooltip:setWeightOfStack(#entry.items > 1 and self:entryWeight(entry) or 0)
        self.toolRender:addToUIManager()
        self.toolRender:setVisible(true)
        self.toolRender:bringToTop()
    elseif self.toolRender then
        self.toolRender:removeFromUIManager()
        self.toolRender:setVisible(false)
    end
end

function GridPanel:entryWeight(entry)
    local weight = 0
    for _, item in ipairs(entry.items or {}) do weight = weight + item:getActualWeight() end
    return weight
end

function GridPanel:onMouseMove(dx, dy)
    self.hoveredEntry = self:entryAtMouse(self:getMouseX(), self:getMouseY())
    SIO.hoveredPanel = self
    self:showTooltip(self.hoveredEntry)
    if SIO.quickAction and isMouseButtonDown(0) then
        local action = SIO.quickAction
        if action.sourcePanel == self and self.hoveredEntry and not action.visited[self.hoveredEntry.id] then
            action.visited[self.hoveredEntry.id] = true
            if action.mode == "consume" and action.initialId ~= self.hoveredEntry.id then
                self.pendingDrag = nil
                local item = self.hoveredEntry.item
                if item and item.IsFood and item:IsFood() then table.insert(action.consumeItems, item) end
            elseif action.mode ~= "consume" then
                self:performQuickAction(action.mode, self.hoveredEntry)
            end
        end
    end
    if self.marquee then
        self.marquee.x2 = self:getMouseX()
        self.marquee.y2 = self:getMouseY()
        return
    end
    if self.pendingDrag and not SIO.drag then
        local x, y = self:getMouseX(), self:getMouseY()
        if not self.pendingDrag.consumeOnly and (math.abs(x - self.pendingDrag.x) > 4 or math.abs(y - self.pendingDrag.y) > 4) then
            if self.pendingDrag.splitOnDrop then SIO.quickAction = nil end
            local entries = self:getSelectedEntries(self.pendingDrag.entry)
            if self.pendingDrag.manualLocked or self.pendingDrag.splitOnDrop then
                entries = { self.pendingDrag.entry }
            else
                local unlocked = {}
                for _, selected in ipairs(entries) do
                    if not selected.locked then table.insert(unlocked, selected) end
                end
                entries = unlocked
            end
            local items = {}
            for _, selected in ipairs(entries) do
                for _, item in ipairs(selected.items or {}) do table.insert(items, item) end
            end
            SIO.drag = {
                sourcePanel = self,
                sourceContainer = self.container,
                entry = self.pendingDrag.entry,
                entries = entries,
                items = items,
                offsetX = self.pendingDrag.offsetX,
                offsetY = self.pendingDrag.offsetY,
                rotated = false,
                turnDelta = 0,
                angle = (self.pendingDrag.entry.turns or (self.pendingDrag.entry.rotated and 1 or 0)) * 90,
                splitOnDrop = self.pendingDrag.splitOnDrop == true,
                manualLocked = self.pendingDrag.manualLocked == true,
            }
            local inventoryPage = getPlayerInventory(self.playerNum)
            if inventoryPage then
                inventoryPage.isCollapsed = false
                inventoryPage:setVisible(true)
                inventoryPage:bringToTop()
            end
            if self.isPlayerInventory then
                local lootPage = getPlayerLoot and getPlayerLoot(self.playerNum) or nil
                if lootPage then
                    lootPage.isCollapsed = false
                    lootPage:setVisible(true)
                    lootPage:bringToTop()
                end
            end
            self.pendingDrag = nil
        end
    end
end

function GridPanel:queueConsumeAction(action)
    if not action then return end
    for _, item in ipairs(action.consumeItems or {}) do
        if item and item:getContainer() and item.IsFood and item:IsFood() then
            ISInventoryPaneContextMenu.onEatItems({ item }, 1, self.playerNum)
        end
    end
end

function GridPanel:onMouseMoveOutside(dx, dy)
    if self.marquee then
        self.marquee.x2 = self:getMouseX()
        self.marquee.y2 = self:getMouseY()
    elseif not SIO.drag then
        self.hoveredEntry = nil
        if SIO.hoveredPanel == self then SIO.hoveredPanel = nil end
        self:showTooltip(nil)
    end
end

function GridPanel:activateEntry(entry)
    local now = getTimestampMs()
    if self.lastTransferTime and now - self.lastTransferTime < 90 then return end
    self.lastTransferTime = now
    if entry.item.IsInventoryContainer and entry.item:IsInventoryContainer() then
        local Popup = require("SIO/SIO_ContainerPopup")
        Popup.open(entry.item, self.inventoryPane, self.playerNum)
        return
    end
    if self.spec.kind ~= "virtual" and ItemRules.getStackLimit(entry.item, self.container) > 1 and Grid.gatherSameItems(self.container, entry.id) then
        self.dirty = true
        return
    end
    local selected = self:getSelectedEntries(entry)
    if #selected > 1 and self:isSelected(entry) then
        Transfers.quickMoveEntries(self, selected)
    else
        Transfers.quickMove(self, entry)
    end
end

function GridPanel:performQuickAction(mode, entry)
    if not entry then return false end
    if mode == "move" then
        return Transfers.quickMove(self, entry) > 0
    end
    if mode == "equip" then
        if entry.locked then
            SIO.notify(getSpecificPlayer(self.playerNum), SIO.getText("UI_SIO_Locked", "This item is locked in place."))
            return false
        end
        local item = entry.item
        local bodyLocation = item.getBodyLocation and item:getBodyLocation() or nil
        local equipLocation = item.canBeEquipped and item:canBeEquipped() or nil
        if (item.IsClothing and item:IsClothing()) or bodyLocation or (equipLocation and tostring(equipLocation) ~= "") then
            ISInventoryPaneContextMenu.onWearItems({ item }, self.playerNum)
            return true
        end
        if (item.IsWeapon and item:IsWeapon()) or (instanceof and instanceof(item, "HandWeapon")) then
            local player = getSpecificPlayer(self.playerNum)
            local requiresBoth = item.isRequiresEquippedBothHands and item:isRequiresEquippedBothHands()
            local useBoth = requiresBoth or (item.isTwoHandWeapon and item:isTwoHandWeapon() and not player:getSecondaryHandItem())
            ISInventoryPaneContextMenu.equipWeapon(item, true, useBoth == true, self.playerNum)
            return true
        end
        return false
    end
    if mode == "consume" then
        local item = entry.item
        if item and item.IsFood and item:IsFood() then
            ISInventoryPaneContextMenu.onEatItems({ item }, 1, self.playerNum)
            return true
        end
    end
    return false
end

function GridPanel:onMouseDown(x, y)
    local entry, cellX, cellY = self:entryAtMouse(x, y)
    if not entry then
        if modifierDown() then return true end
        self:clearSelection()
        if cellX ~= nil then
            self.marquee = { x1 = x, y1 = y, x2 = x, y2 = y, additive = false }
        end
        return true
    end

    if isShiftKeyDown and isShiftKeyDown() then
        SIO.quickAction = { sourcePanel = self, mode = "move", visited = { [entry.id] = true } }
        self:performQuickAction("move", entry)
        return true
    elseif isAltKeyDown and isAltKeyDown() then
        SIO.quickAction = { sourcePanel = self, mode = "equip", visited = { [entry.id] = true } }
        self:performQuickAction("equip", entry)
        return true
    end

    local now = getTimestampMs()
    if not (isCtrlKeyDown and isCtrlKeyDown()) and self.lastClickId == entry.id and self.lastClickTime and now - self.lastClickTime <= 600 then
        self.lastClickId, self.lastClickTime = nil, nil
        self.suppressMouseUp = true
        self:activateEntry(entry)
        return true
    end
    self.lastClickId, self.lastClickTime = entry.id, now
    if not self:isSelected(entry) then
        self:selectOnly(entry)
    end
    local ctrlDown = isCtrlKeyDown and isCtrlKeyDown()
    local isFood = entry.item and entry.item.IsFood and entry.item:IsFood()
    local splitOnDrop = ctrlDown and not isFood and #entry.items > 1 and not entry.locked
    if ctrlDown then
        local consumeItems = {}
        if isFood then table.insert(consumeItems, entry.item) end
        SIO.quickAction = { sourcePanel = self, mode = "consume", initialId = entry.id, visited = { [entry.id] = true }, consumeItems = consumeItems }
    end
    local manualLocked = entry.locked and not ctrlDown and SIO.Settings.allowLockedManualDrag()
    if entry.locked and not ctrlDown and not manualLocked then return true end
    if manualLocked then self:selectOnly(entry) end
    self.pendingDrag = {
        entry = entry,
        x = x,
        y = y,
        offsetX = cellX - entry.x,
        offsetY = cellY - entry.y,
        splitOnDrop = splitOnDrop,
        consumeOnly = (entry.locked == true and not manualLocked) or (ctrlDown and isFood),
        manualLocked = manualLocked,
    }
    return true
end

function GridPanel:onMouseUp(x, y)
    if self.marquee then
        local marquee = self.marquee
        self.marquee = nil
        if not marquee.additive then self:clearSelection() end
        local left, right = math.min(marquee.x1, marquee.x2), math.max(marquee.x1, marquee.x2)
        local top, bottom = math.min(marquee.y1, marquee.y2), math.max(marquee.y1, marquee.y2)
        local tile = self:getTileSize()
        local originX, originY = self:getGridOrigin()
        for _, candidate in ipairs(self.entries or {}) do
            if self:isEntryVisible(candidate) then
                local ex, ey = originX + candidate.x * tile, originY + candidate.y * tile
                local er, eb = ex + candidate.width * tile, ey + candidate.height * tile
                if er >= left and ex <= right and eb >= top and ey <= bottom then
                    self.selectedIds[candidate.id] = true
                end
            end
        end
        self.pendingDrag = nil
        return true
    end
    if SIO.quickAction and SIO.quickAction.mode == "consume" then self:queueConsumeAction(SIO.quickAction) end
    SIO.quickAction = nil
    self.suppressMouseUp = nil
    self.pendingDrag = nil
    return true
end

function GridPanel:onMouseUpOutside(x, y)
    if self.marquee then return self:onMouseUp(self:getMouseX(), self:getMouseY()) end
    if SIO.quickAction and SIO.quickAction.mode == "consume" then self:queueConsumeAction(SIO.quickAction) end
    SIO.quickAction = nil
    self.pendingDrag = nil
    return true
end

function GridPanel:onMouseDoubleClick(x, y)
    local entry = self:entryAtMouse(x, y)
    if not entry then return false end
    self:activateEntry(entry)
    return true
end

local function addOrganizeOptions(context, panel)
    context:addOption(SIO.getText("UI_SIO_Compact", "Compact"), panel, GridPanel.organize, "compact")
    context:addOption(SIO.getText("UI_SIO_Category", "Category"), panel, GridPanel.organize, "category")
    context:addOption(SIO.getText("UI_SIO_WeightSort", "Weight"), panel, GridPanel.organize, "weight")
    context:addOption(SIO.getText("UI_SIO_NameSort", "Name"), panel, GridPanel.organize, "name")
end

function GridPanel:onOrganizeButton()
    if self.spec and self.spec.kind == "virtual" then
        Transfers.queueItems(getSpecificPlayer(self.playerNum), flattenEntries(self.entries), getSpecificPlayer(self.playerNum):getInventory())
        return
    end
    local context = ISContextMenu.get(self.playerNum, self.organizeButton:getAbsoluteX(), self.organizeButton:getAbsoluteY() + self.organizeButton:getHeight())
    context:clear()
    addOrganizeOptions(context, self)
end

function GridPanel:organize(mode)
    if Grid.organize(self.container, mode) then
        self.dirty = true
    else
        SIO.notify(getSpecificPlayer(self.playerNum), SIO.getText("UI_SIO_NoRoom", "No valid arrangement was found."))
    end
end

function GridPanel:onRightMouseUp(x, y)
    local entry = self:entryAtMouse(x, y)
    local context
    if entry then
        if isCtrlKeyDown and isCtrlKeyDown() and not entry.temporaryOverflow then
            Grid.setLocked(self.container, entry.id, not entry.locked)
            self.dirty = true
            return true
        end
        if not self:isSelected(entry) then self:selectOnly(entry) end
        local player = getSpecificPlayer(self.playerNum)
        local inPlayer = entry.item:getContainer() and entry.item:getContainer():isInCharacterInventory(player)
        local selectedItems = flattenEntries(self:getSelectedEntries(entry))
        context = ISInventoryPaneContextMenu.createMenu(
            self.playerNum,
            inPlayer,
            selectedItems,
            self:getAbsoluteX() + x,
            self:getAbsoluteY() + y,
            self.inventoryPane and self.inventoryPane.parent or nil
        )
        if context then
            if Keychain.isKeychainItem(entry.item) then
                context:addOption(SIO.getText("UI_SIO_OpenKeychain", "Open key ring"), self, GridPanel.openContainer, entry.item)
            end
            if not entry.temporaryOverflow then
                context:addOption(entry.locked and SIO.getText("UI_SIO_Unlock", "Unlock") or SIO.getText("UI_SIO_Lock", "Lock in place"), self, GridPanel.toggleLock, entry.id)
                context:addOption(SIO.getText("UI_SIO_Rotate", "Rotate"), self, GridPanel.rotateEntry, entry.id)
                if #entry.items > 1 then context:addOption(SIO.getText("UI_SIO_SplitOne", "Split one"), self, GridPanel.splitEntry, entry.id) end
            elseif entry.locked then
                context:addOption(SIO.getText("UI_SIO_Unlock", "Unlock"), self, GridPanel.unlockOverflow, entry.id)
            end
            if inPlayer then QuickSlots.addContextMenu(context, self.playerNum, entry.item) end
            if self.spec.kind ~= "virtual" then
                local organizeOption = context:addOption(SIO.getText("UI_SIO_Organize", "Organize"))
                local sub = context:getNew(context)
                context:addSubMenu(organizeOption, sub)
                addOrganizeOptions(sub, self)
            end
            if SIO.Settings.autoLootSystem() then
                local AutoLoot = require("SIO/SIO_AutoLoot")
                AutoLoot.addContextMenu(context, self.playerNum, selectedItems)
            end
        end
    else
        context = ISInventoryPaneContextMenu.createMenuNoItems(
            self.playerNum,
            not self.isPlayerInventory,
            self:getAbsoluteX() + x,
            self:getAbsoluteY() + y
        ) or ISContextMenu.get(self.playerNum, self:getAbsoluteX() + x, self:getAbsoluteY() + y)
        if self.spec.kind ~= "virtual" then addOrganizeOptions(context, self) end
    end
    return true
end

function GridPanel:openContainer(item)
    if not item or not item.IsInventoryContainer or not item:IsInventoryContainer() then return end
    local Popup = require("SIO/SIO_ContainerPopup")
    Popup.open(item, self.inventoryPane, self.playerNum)
end

function GridPanel:toggleLock(entryId)
    local entry
    for _, candidate in ipairs(self.entries or {}) do if candidate.id == entryId then entry = candidate break end end
    if entry and Grid.setLocked(self.container, entry.id, not entry.locked) then self.dirty = true end
end

function GridPanel:unlockOverflow(entryId)
    for _, entry in ipairs(self.entries or {}) do
        if entry.id == entryId and entry.temporaryOverflow then
            for _, item in ipairs(entry.items or {}) do ItemRules.setLocked(item, false) end
            SIO.fireInvalidated(self.container)
            self.dirty = true
            return
        end
    end
end

function GridPanel:rotateEntry(entryId)
    if self.spec and self.spec.kind == "virtual" then return end
    local entry
    for _, candidate in ipairs(self.entries or {}) do if candidate.id == entryId then entry = candidate break end end
    if not entry or entry.temporaryOverflow then return end
    local from = (entry.turns or (entry.rotated and 1 or 0)) * 90
    if Grid.rotate(self.container, entryId) then
        self.rotationAnimations[entryId] = {
            from = from, to = from + 90, start = getTimestampMs() + 45, duration = 145,
            fromWidth = entry.width, fromHeight = entry.height,
            toWidth = entry.width == entry.height and entry.width or entry.height,
            toHeight = entry.width == entry.height and entry.height or entry.width,
        }
        self.dirty = true
    end
end

function GridPanel:splitEntry(entryId)
    if not Grid.splitStack(self.container, entryId) then
        SIO.notify(getSpecificPlayer(self.playerNum), SIO.getText("UI_SIO_NoRoom", "No tile space available."))
    end
    self.dirty = true
end

function GridPanel:onMouseWheel(delta)
    local tile = math.max(1, SIO.Settings.tileSize())

    if isShiftKeyDown and isShiftKeyDown() then
        local current = (self.getXScroll and self:getXScroll()) or 0
        local visibleWidth = self:getScrollAreaWidth()
        local contentWidth = self.contentPixelWidth or visibleWidth
        local minimum = math.min(0, visibleWidth - contentWidth)
        local target = current - delta * tile
        if self.setXScroll then
            self:setXScroll(math.max(minimum, math.min(0, target)))
        end
        return true
    end

    local current = self:getYScroll()
    local visibleHeight = math.max(1, self.height - self.headerHeight)
    local contentHeight = self.contentPixelHeight or math.max(0, self:getScrollHeight())
    local minimum = math.min(0, visibleHeight - contentHeight)
    local target = current - delta * tile
    -- Wheel movement remains one tile at a time, but the final step clamps to
    -- the exact content edge. Rounding that edge to a complete row caused up
    -- to one blank row of overscroll in every large inventory.
    self:setYScroll(math.max(minimum, math.min(0, target)))
    return true
end

function GridPanel:normalizeGridScroll()
    local tile = math.max(1, self:getTileSize())
    local rows = math.ceil((self.displaySlots or (self.spec and self.spec.slots) or 0) / math.max(1, self.spec and self.spec.width or 1))
    local rawContentHeight = rows * tile + 8
    local visibleHeight = math.max(1, self.height - self.headerHeight)
    self.contentPixelHeight = math.max(visibleHeight, rawContentHeight)
    self:setScrollHeight(self.contentPixelHeight)
    local minimum = math.min(0, visibleHeight - self.contentPixelHeight)
    local clamped = math.max(minimum, math.min(0, self:getYScroll()))
    if self:getYScroll() ~= clamped then self:setYScroll(clamped) end
    return clamped
end

-- Horizontal counterpart of normalizeGridScroll(). setScrollWidth is guarded
-- because, unlike getXScroll/setXScroll (already used elsewhere in this
-- file without a pcall), this specific accessor pair was never confirmed to
-- exist on this ISPanel build - if it isn't there, we still clamp getXScroll
-- manually so panning never goes out of bounds.
function GridPanel:getScrollAreaWidth()
    -- Must match the chrome reservation in getTileSize() so horizontal
    -- clamping and cell hit-testing agree with what is actually drawn.
    local chrome = 12
    if self.vscroll and self.vscroll.getIsVisible and self.vscroll:getIsVisible() then
        chrome = chrome + (self.vscroll.getWidth and self.vscroll:getWidth() or 0)
    end
    return math.max(1, self.width - chrome)
end

function GridPanel:normalizeGridScrollX()
    local tile = math.max(1, self:getTileSize())
    local columns = math.max(1, self.spec and self.spec.width or 1)
    local rawContentWidth = columns * tile + 8
    local visibleWidth = self:getScrollAreaWidth()
    self.contentPixelWidth = math.max(visibleWidth, rawContentWidth)
    if self.setScrollWidth then self:setScrollWidth(self.contentPixelWidth) end
    local minimum = math.min(0, visibleWidth - self.contentPixelWidth)
    local current = (self.getXScroll and self:getXScroll()) or 0
    local clamped = math.max(minimum, math.min(0, current))
    if current ~= clamped and self.setXScroll then self:setXScroll(clamped) end
    return clamped
end

function GridPanel:finishDragIfReleased()
    local drag = SIO.drag
    if not drag or isMouseButtonDown(0) then return end
    if drag.manualLocked then
        local target = drag.sourcePanel
        if target and isVisiblePanel(target) and target:isMouseOver() then
            local cellX, cellY = target:getCellAt(target:getMouseX(), target:getMouseY())
            if cellX ~= nil and target.spec and target.spec.kind ~= "virtual" then
                local dropX = cellX - math.min(drag.offsetX, drag.entry.width - 1)
                local dropY = cellY - math.min(drag.offsetY, drag.entry.height - 1)
                if Grid.move(target.container, drag.entry.id, dropX, dropY, 0, true) then target.dirty = true end
            end
        end
        SIO.drag = nil
        return
    end
    local dragPlayerNum = drag.sourcePanel and drag.sourcePanel.playerNum or self.playerNum
    local lootPage, containerButton = hoveredLootContainerButton(dragPlayerNum)
    if containerButton and containerButton.inventory then
        if lootPage.inventoryPane.inventory ~= containerButton.inventory then lootPage:selectContainer(containerButton) end
        local transferItems = drag.items or drag.entry.items
        if drag.splitOnDrop then transferItems = { drag.entry.items[#drag.entry.items] } end
        Transfers.queueItems(getSpecificPlayer(drag.sourcePanel.playerNum), transferItems, containerButton.inventory)
        SIO.drag = nil
        return
    end
    local hotbar = getPlayerHotbar and getPlayerHotbar(dragPlayerNum) or nil
    if hotbar and hotbar.isMouseOver and hotbar:isMouseOver() and hotbar.getSlotIndexAt then
        local hotbarIndex = hotbar:getSlotIndexAt(hotbar:getMouseX(), hotbar:getMouseY())
        local hotbarSlot = hotbarIndex and hotbarIndex > 0 and hotbar.availableSlot and hotbar.availableSlot[hotbarIndex] or nil
        if hotbarSlot then
            for _, equipmentPanel in ipairs(SIO.equipmentPanels or {}) do
                if equipmentPanel.playerNum == dragPlayerNum and equipmentPanel.attachToHotbarSlot then
                    local target = { kind = "hotbar", hotbarIndex = hotbarIndex, hotbarSlot = hotbarSlot }
                    for _, item in ipairs(drag.items or { drag.entry.item }) do
                        local attached, handled = equipmentPanel:attachToHotbarSlot(item, target)
                        if attached or handled then SIO.drag = nil; return end
                    end
                end
            end
        end
    end
    for _, equipmentPanel in ipairs(SIO.equipmentPanels or {}) do
        if isVisiblePanel(equipmentPanel) and equipmentPanel:isMouseOver() and equipmentPanel.acceptGridDrag then
            equipmentPanel:acceptGridDrag(drag)
            SIO.drag = nil
            return
        end
    end
    local target = nil
    for _, panel in ipairs(SIO.panels) do
        if isVisiblePanel(panel) and panel:isMouseOver() then target = panel break end
    end
    if target then
        local x, y = target:getMouseX(), target:getMouseY()
        local cellX, cellY = target:getCellAt(x, y)
        if target == drag.sourcePanel and cellX ~= nil then
            if target.spec and target.spec.kind == "virtual" then SIO.drag = nil; return end
            local width = drag.entry.width
            local height = drag.entry.height
            if (drag.turnDelta or 0) % 2 == 1 then width, height = height, width end
            local dropX = cellX - math.min(drag.offsetX, width - 1)
            local dropY = cellY - math.min(drag.offsetY, height - 1)
            local targetEntry = target:entryAtCell(cellX, cellY)
            local moved = false
            if drag.splitOnDrop then
                moved = Grid.splitOneAt(target.container, drag.entry.id, dropX, dropY, drag.turnDelta or 0)
            elseif #(drag.entries or {}) > 1 then
                moved = Grid.moveGroup(target.container, (function()
                    local ids = {}
                    for _, selected in ipairs(drag.entries) do table.insert(ids, selected.id) end
                    return ids
                end)(), dropX - drag.entry.x, dropY - drag.entry.y)
            elseif SIO.Settings.autoSwap() and targetEntry and targetEntry.id ~= drag.entry.id then
                moved = Grid.swap(target.container, drag.entry.id, targetEntry.id, drag.turnDelta or 0)
            else
                moved = Grid.move(target.container, drag.entry.id, dropX, dropY, drag.turnDelta or 0)
            end
            if moved then target.dirty = true end
        elseif target ~= drag.sourcePanel and target.spec and target.spec.kind == "virtual" then
            local rule = SIO.getVirtualContainerRule(target.container)
            if rule and rule.handleDrop then
                local transferItems = drag.items or drag.entry.items
                if drag.splitOnDrop then transferItems = { drag.entry.items[#drag.entry.items] } end
                rule.handleDrop(target.container, target.playerNum, transferItems, drag.sourcePanel)
            end
        elseif target ~= drag.sourcePanel then
            local transferItems = drag.items or drag.entry.items
            if drag.splitOnDrop then transferItems = { drag.entry.items[#drag.entry.items] } end
            Transfers.queueItems(getSpecificPlayer(target.playerNum), transferItems, target.container)
        end
    end
    SIO.drag = nil
end

function GridPanel:updateContainerIconHover()
    local drag = SIO.drag
    if not drag or drag.sourcePanel ~= self or not isMouseButtonDown(0) then return end
    local page, button = hoveredLootContainerButton(self.playerNum)
    local container = button and button.inventory or nil
    if not container or drag.hoveredIconContainer == container then return end
    drag.hoveredIconContainer = container
    if page.inventoryPane.inventory ~= container then page:selectContainer(button) end
end

function GridPanel:update()
    ISPanel.update(self)
    if self.inventoryPane and self.inventoryPane.inventory ~= self.container then
        self:setContainer(self.inventoryPane.inventory)
    end
    if self.dirty or not self.entries then self:refreshGrid() end
    self:updateContainerIconHover()
    self:finishDragIfReleased()
    if SIO.quickAction and not isMouseButtonDown(0) then SIO.quickAction = nil end
end

local function drawItemState(panel, entry, x, y, width, height)
    local item = entry.item
    local condition = ItemRules.getConditionFraction(item)
    local usage = condition == nil and ItemRules.getUsageFraction(item) or nil
    local fraction = condition or usage
    if fraction ~= nil then
        panel:drawRect(x + 3, y + height - 7, width - 6, 5, 0.90, 0.025, 0.030, 0.035)
        local r, g, b = 0.18, 0.66, 0.90
        if condition ~= nil then r, g, b = 0.72 - condition * 0.34, 0.18 + condition * 0.60, 0.10 end
        panel:drawRect(x + 4, y + height - 6, (width - 8) * fraction, 3, 0.95, r, g, b)
        if condition ~= nil and SIO.Settings.showConditionPercent() and width >= 42 and height >= 38 then
            panel:drawTextRight(tostring(math.floor(condition * 100 + 0.5)) .. "%", x + width - 3, y + 2, 0.90, 0.92, 0.94, 0.92, UIFont.Small)
        end
    end
    if item.isFavorite and item:isFavorite() then panel:drawText("F", x + 3, y + 1, 0.95, 0.72, 0.22, 1, UIFont.Small) end
    local player = getSpecificPlayer and getSpecificPlayer(panel.playerNum or 0) or nil
    local unknownForage = false
    if WFI then
        local checker = WFI.isUnknownForageable or WFI.isUnknownToPlayer or WFI.isUnknownMushroom
        if checker then
            local ok, value = pcall(checker, player, item)
            unknownForage = ok and value == true
        end
    end
    if unknownForage then
        local badge = math.max(12, math.min(17, math.floor(math.min(width, height) * 0.34)))
        local badgeX, badgeY = x + width - badge - 2, y + 2
        panel:drawRect(badgeX, badgeY, badge, badge, 0.82, 0.04, 0.045, 0.05)
        panel:drawRectBorder(badgeX, badgeY, badge, badge, 0.94, 0.82, 0.62, 0.22)
        panel:drawTextCentre("?", badgeX + badge / 2, badgeY - 1, 1.0, 0.86, 0.38, 1, UIFont.Small)
    end
    local knownPoison = false
    if player and player.isKnownPoison then
        local ok, value = pcall(player.isKnownPoison, player, item)
        knownPoison = ok and value == true
    end
    if not knownPoison and item.getModData then
        local data = item:getModData()
        knownPoison = data and (data.WFI_knownPoison == true
            or (data.WFI_identified == true and data.WFI_safe == false))
    end
    if knownPoison then
        panel.SIOPoisonIcon = panel.SIOPoisonIcon or getTexture("media/ui/SkullPoison.png")
        if panel.SIOPoisonIcon then
            local iconSize = math.max(10, math.min(16, math.floor(math.min(width, height) * 0.25)))
            panel:drawTextureScaled(panel.SIOPoisonIcon, x + width - iconSize - 3, y + 3, iconSize, iconSize, 1, 1, 1, 1)
        end
    end
    if #entry.items > 1 then
        panel:drawTextRight("x" .. tostring(#entry.items), x + width - 3, y + height - 18, 1, 0.84, 0.40, 1, UIFont.Small)
    end
    if entry.locked then
        local lockX, lockY = x + 4, y + 4
        panel:drawRectBorder(lockX + 2, lockY, 7, 7, 0.95, 0.95, 0.78, 0.25)
        panel:drawRect(lockX, lockY + 5, 11, 8, 0.94, 0.80, 0.53, 0.12)
        panel:drawRectBorder(lockX, lockY + 5, 11, 8, 1, 0.98, 0.75, 0.18)
    end
end

local function animationAngle(panel, entry)
    local animation = panel.rotationAnimations[entry.id]
    if not animation then return (entry.turns or (entry.rotated and 1 or 0)) * 90, 1, nil end
    local now = getTimestampMs()
    if now <= animation.start then return animation.from, 0, animation end
    local progress = math.min(1, (now - animation.start) / animation.duration)
    local smooth = progress * progress * (3 - 2 * progress)
    return animation.from + (animation.to - animation.from) * smooth, smooth, animation
end

local function dragAnimationAngle(drag)
    local animation = drag and drag.angleAnimation or nil
    if not animation then return drag and drag.angle or 0 end
    local now = getTimestampMs()
    if now <= animation.start then return animation.from end
    local progress = math.min(1, (now - animation.start) / animation.duration)
    local smooth = progress * progress * (3 - 2 * progress)
    drag.angle = animation.from + (animation.to - animation.from) * smooth
    if progress >= 1 then drag.angleAnimation = nil end
    return drag.angle
end

local function drawRotatingIcon(panel, item, x, y, width, height, alpha, angle)
    if not item then return end
    local texture = item and item.getTex and item:getTex() or nil
    if not texture or not texture.getWidth or not texture.getHeight then
        local iconSize = math.max(18, math.min(width - 10, height - 10))
        ISInventoryItem.renderItemIcon(panel, item, x + (width - iconSize) / 2, y + (height - iconSize) / 2, alpha, iconSize, iconSize)
        return
    end
    if not panel.javaObject or not panel.javaObject.DrawTexture then
        local iconSize = math.max(18, math.min(width - 10, height - 10))
        ISInventoryItem.renderItemIcon(panel, item, x + (width - iconSize) / 2, y + (height - iconSize) / 2, alpha, iconSize, iconSize)
        return
    end

    local texW = math.max(1, texture:getWidth())
    local texH = math.max(1, texture:getHeight())
    local radians = math.rad(angle or 0)
    local cosine, sine = math.cos(radians), math.sin(radians)
    local boundsW = math.abs(cosine) * texW + math.abs(sine) * texH
    local boundsH = math.abs(sine) * texW + math.abs(cosine) * texH
    local availableW = math.max(12, width - 12)
    local availableH = math.max(12, height - 12)
    local scale = math.min(availableW / boundsW, availableH / boundsH)
    if scale <= 0 or not (texW > 0 and texH > 0) then
        local iconSize = math.max(18, math.min(width - 10, height - 10))
        ISInventoryItem.renderItemIcon(panel, item, x + (width - iconSize) / 2, y + (height - iconSize) / 2, alpha, iconSize, iconSize)
        return
    end
    local halfW, halfH = texW * scale * 0.5, texH * scale * 0.5
    local centerX = (panel.getAbsoluteX and panel:getAbsoluteX() or 0)
        + (panel.getXScroll and panel:getXScroll() or 0) + x + width * 0.5
    local centerY = (panel.getAbsoluteY and panel:getAbsoluteY() or 0)
        + (panel.getYScroll and panel:getYScroll() or 0) + y + height * 0.5

    local function corner(localX, localY)
        return centerX + localX * cosine - localY * sine,
            centerY + localX * sine + localY * cosine
    end

    local tlX, tlY = corner(-halfW, -halfH)
    local trX, trY = corner(halfW, -halfH)
    local brX, brY = corner(halfW, halfH)
    local blX, blY = corner(-halfW, halfH)
    panel.javaObject:DrawTexture(texture, tlX, tlY, trX, trY, brX, brY, blX, blY, 1, 1, 1, alpha or 1)
end

function GridPanel:prerender()
    if self.dirty or not self.entries then self:refreshGrid() end
    if self.searchButton then self.searchButton:setX(math.max(6, self.width - 68)) end
    if self.searchEntry then self.searchEntry:setWidth(math.max(80, self.width - 76)) end
    self.backgroundColor = COLORS.background
    -- The panel frame and toolbar remain fixed while only grid content scrolls.
    self:drawRectStatic(0, 0, self.width, self.height, COLORS.background.a, COLORS.background.r, COLORS.background.g, COLORS.background.b)
    self:drawRectStatic(0, 0, self.width, self.headerHeight, COLORS.header.a, COLORS.header.r, COLORS.header.g, COLORS.header.b)
    self:drawRectBorderStatic(0, 0, self.width, self.height, COLORS.border.a, COLORS.border.r, COLORS.border.g, COLORS.border.b)

    local used = Grid.usedTiles(self.gridEntries or self.entries)
    local bulkText = SIO.getText("UI_SIO_Bulk", "Bulk") .. ": " .. tostring(used) .. " / " .. tostring(self.spec.slots)
    if #(self.overflow or {}) > 0 then
        bulkText = bulkText .. "  " .. SIO.formatText("UI_SIO_OverflowCountFormat", "+%s overflow", #self.overflow)
    end
    if self.spec.kind == "virtual" then
        bulkText = (self.spec.virtualLabel or SIO.getText("UI_SIO_Items", "Items")) .. ": " .. tostring(#flattenEntries(self.entries))
    end
    local statsX = 8
    -- Build 42.20.2 has static rectangle helpers but no drawTextStatic or
    -- drawTextRightStatic methods. Compensating for the native scroll offset
    -- keeps toolbar text fixed without calling those unavailable functions.
    local fixedTextY = 36 - self:getYScroll()
    self:drawText(bulkText, statsX, fixedTextY, 0.92, 0.92, 0.92, 1, UIFont.Small)
    if self.isPlayerInventory then
        local player = getSpecificPlayer(self.playerNum)
        local maxWeight, reduction = Capacity.getEffectiveMaxWeight(player)
        local currentWeight = player and player:getInventoryWeight() or 0
        local weightText = string.format("%s: %.1f / %.1f kg", SIO.getText("UI_SIO_Weight", "Weight"), currentWeight, maxWeight)
        self:drawText(weightText, 112, fixedTextY, 0.74, 0.78, 0.80, 1, UIFont.Small)
        self:drawTextRight(string.format("-%d%%", math.floor(reduction * 100 + 0.5)), self.width - 8, fixedTextY, 0.95, 0.62, 0.22, 1, UIFont.Small)
    end
    if self.searchVisible then
        local resultText = string.format("%d/%d", self.searchMatchCount or 0, #(self.entries or {}))
        self:drawTextRight(resultText, self.width - 8, 66 - self:getYScroll(), 0.72, 0.76, 0.78, 1, UIFont.Small)
    end

    local tile = self:getTileSize()
    self:normalizeGridScroll()
    self:normalizeGridScrollX()
    local originX, originY = self:getGridOrigin()
    -- The stencil must stop at the scrollbar as well, otherwise item sprites
    -- in the last column keep rendering underneath the vscroll track.
    local stencilRight = self.width - 2
    if self.vscroll and self.vscroll.getIsVisible and self.vscroll:getIsVisible() then
        stencilRight = stencilRight - (self.vscroll.getWidth and self.vscroll:getWidth() or 0)
    end
    self:setStencilRect(1, self.headerHeight, math.max(1, stencilRight - 1), self.height - self.headerHeight - 1)
    local totalRows = math.ceil((self.displaySlots or self.spec.slots) / self.spec.width)
    local yScroll = self:getYScroll()
    local firstVisibleRow = math.max(0, math.floor(-yScroll / tile))
    local lastVisibleRow = math.min(totalRows - 1, math.ceil((self.height - self.headerHeight - yScroll) / tile) - 1)
    for row = firstVisibleRow, lastVisibleRow do
        local rowStart = row * self.spec.width
        for x = 0, self.spec.width - 1 do
            local index = rowStart + x
            if index < (self.displaySlots or self.spec.slots) then
                local color = index < self.spec.slots and COLORS.cell or { r = 0.28, g = 0.055, b = 0.045, a = 0.88 }
                self:drawRect(originX + x * tile, originY + row * tile, tile - 1, tile - 1, color.a, color.r, color.g, color.b)
                if index < self.spec.slots then
                    self:drawRectBorder(originX + x * tile, originY + row * tile, tile - 1, tile - 1, 0.20, 0.55, 0.55, 0.55)
                else
                    self:drawRectBorder(originX + x * tile, originY + row * tile, tile - 1, tile - 1, 0.80, 0.82, 0.16, 0.10)
                end
            end
        end
    end

    for _, entry in ipairs(self.entries) do
        local entryTop = originY + entry.y * tile
        local entryBottom = entryTop + entry.height * tile
        if self:isEntryVisible(entry)
            and entryBottom + yScroll >= self.headerHeight
            and entryTop + yScroll <= self.height then
            local x = originX + entry.x * tile
            local y = entryTop
            local width = entry.width * tile - 1
            local height = entry.height * tile - 1
            local angle, rotationProgress, rotationAnimation = animationAngle(self, entry)
            if rotationAnimation then
                width = (rotationAnimation.fromWidth + (rotationAnimation.toWidth - rotationAnimation.fromWidth) * rotationProgress) * tile - 1
                height = (rotationAnimation.fromHeight + (rotationAnimation.toHeight - rotationAnimation.fromHeight) * rotationProgress) * tile - 1
                if rotationProgress >= 1 then self.rotationAnimations[entry.id] = nil end
            end
            local fill = entry.temporaryOverflow and { r = 0.42, g = 0.075, b = 0.06, a = 0.88 } or itemFill(entry)
            self:drawRect(x + 1, y + 1, width - 2, height - 2, fill.a, fill.r, fill.g, fill.b)
            local border = entry.temporaryOverflow and COLORS.invalid
                or (self:isSelected(entry) and COLORS.selected or (entry == self.hoveredEntry and COLORS.hover or COLORS.border))
            self:drawRectBorder(x, y, width, height, border.a, border.r, border.g, border.b)
            drawRotatingIcon(self, entry.item, x, y, width, height, 1.0, angle)
            drawItemState(self, entry, x, y, width, height)
            if entry == self.hoveredEntry then
                self:drawTextRight(tostring(entry.width) .. "x" .. tostring(entry.height), x + width - 3, y + height - 18, 0.92, 0.92, 0.92, 1, UIFont.Small)
            end
            local dragged = false
            if SIO.drag and SIO.drag.sourcePanel == self then
                for _, selected in ipairs(SIO.drag.entries or { SIO.drag.entry }) do if selected.id == entry.id then dragged = true break end end
            end
            if dragged then
                self:drawRect(x + 1, y + 1, width - 2, height - 2, 0.45, 0.02, 0.02, 0.02)
            end
        end
    end

    self:clearStencilRect()
    if SIO.drag and isVisiblePanel(self) and self:isMouseOver() then
        local cellX, cellY = self:getCellAt(self:getMouseX(), self:getMouseY())
        if cellX then
            local width = SIO.drag.entry.width
            local height = SIO.drag.entry.height
            if (SIO.drag.turnDelta or 0) % 2 == 1 then width, height = height, width end
            local requiredRotation = false
            if self ~= SIO.drag.sourcePanel then
                local definition = ItemRules.getDefinition(SIO.drag.entry.item)
                requiredRotation = definition.rotatable and Grid.requiresRotation(self.spec, width, height)
                if requiredRotation then width, height = height, width end
            end
            local dropX = cellX - math.min(SIO.drag.offsetX, width - 1)
            local dropY = cellY - math.min(SIO.drag.offsetY, height - 1)
            local color = self == SIO.drag.sourcePanel and COLORS.hover or COLORS.selected
            local ghostX = originX + dropX * tile
            local ghostY = originY + dropY * tile
            local ghostW = width * tile - 1
            local ghostH = height * tile - 1
            self:drawRect(ghostX, ghostY, ghostW, ghostH, 0.42, 0.18, 0.20, 0.22)
            drawRotatingIcon(self, SIO.drag.entry.item, ghostX, ghostY, ghostW, ghostH, 0.48,
                dragAnimationAngle(SIO.drag) + (requiredRotation and 90 or 0))
            self:drawTextRight(tostring(width) .. "x" .. tostring(height), ghostX + ghostW - 3, ghostY + ghostH - 18, 0.96, 0.96, 0.96, 1, UIFont.Small)
            self:drawRectBorder(ghostX, ghostY, ghostW, ghostH, color.a, color.r, color.g, color.b)
        end
    end

    if SIO.equipmentDrag and isVisiblePanel(self) and self:isMouseOver() then
        ISInventoryItem.renderItemIcon(self, SIO.equipmentDrag.item, self:getMouseX() - 22, self:getMouseY() - 22, 0.55, 44, 44)
    end

    if self.marquee then
        local left, right = math.min(self.marquee.x1, self.marquee.x2), math.max(self.marquee.x1, self.marquee.x2)
        local top, bottom = math.min(self.marquee.y1, self.marquee.y2), math.max(self.marquee.y1, self.marquee.y2)
        self:drawRect(left, top, right - left, bottom - top, 0.18, 0.82, 0.48, 0.12)
        self:drawRectBorder(left, top, right - left, bottom - top, 0.95, 0.95, 0.62, 0.22)
    end

    if self.vscroll then
        self.vscroll:setY(self.headerHeight)
        self.vscroll:setHeight(math.max(1, self.height - self.headerHeight))
        self.vscroll:setVisible(true)
    end
    -- Defensive: addScrollBars() was only ever confirmed to create the
    -- vertical scrollbar in this codebase. If it also creates self.hscroll
    -- automatically, position and show it; if it doesn't exist, this is a
    -- no-op and Shift+wheel (above) is still the guaranteed way to pan.
    if self.hscroll then
        self.hscroll:setX(6)
        self.hscroll:setWidth(math.max(1, self.width - 12))
        self.hscroll:setVisible(true)
    end
    self:updateScrollbars()
end

function GridPanel:render()
    ISPanel.render(self)
end

function GridPanel:new(x, y, width, height, inventoryPane, playerNum)
    local object = ISPanel:new(x, y, width, height)
    setmetatable(object, self)
    self.__index = self
    object.inventoryPane = inventoryPane
    object.isSIOGridPanel = true
    object.container = inventoryPane and inventoryPane.inventory or nil
    object.playerNum = playerNum or 0
    object.headerHeight = 62
    object.entries = nil
    object.gridEntries = nil
    object.overflow = {}
    object.displaySlots = 0
    object.spec = { slots = 0, width = 5, kind = "world" }
    object.dirty = true
    object.selectedIds = {}
    object.rotationAnimations = {}
    object.searchVisible = false
    object.searchQuery = ""
    object.searchTerms = {}
    object.searchMatches = {}
    object.searchMatchCount = 0
    object.anchorLeft = true
    object.anchorRight = true
    object.anchorTop = true
    object.anchorBottom = true
    object.backgroundColor = SIO.copyTable(COLORS.background)
    object.borderColor = SIO.copyTable(COLORS.border)
    table.insert(SIO.panels, object)
    return object
end

SIO.onInvalidated(function(container)
    for _, panel in ipairs(SIO.panels) do
        local matchesContainer = panel.container == container
            or (panel.inventoryPane and panel.inventoryPane.inventory == container)
            or (panel.spec and panel.spec.kind == "player" and Capacity.isPlayerContainer(container))
        if matchesContainer then
            panel.dirty = true
        end
    end
end)

local function searchShortcut(key)
    if key ~= Keyboard.KEY_F or not (isCtrlKeyDown and isCtrlKeyDown()) then return end
    local target = isVisiblePanel(SIO.hoveredPanel) and SIO.hoveredPanel or nil
    if not target then
        for _, panel in ipairs(SIO.panels) do
            if isVisiblePanel(panel) and panel.isPlayerInventory then target = panel break end
        end
    end
    if not target then
        for _, panel in ipairs(SIO.panels) do
            if isVisiblePanel(panel) then target = panel break end
        end
    end
    if target then target:setSearchVisible(true, true) end
end

Events.OnKeyStartPressed.Add(searchShortcut)

return GridPanel
