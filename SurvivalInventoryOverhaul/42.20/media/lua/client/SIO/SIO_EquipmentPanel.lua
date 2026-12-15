require("ISUI/ISPanel")
require("ISUI/ISInventoryItem")
require("ISUI/ISInventoryPaneContextMenu")
require("ISUI/ISToolTipInv")

local SIO = require("SIO/SIO_Core")
local Capacity = require("SIO/SIO_Capacity")
local Grid = require("SIO/SIO_Grid")
local ItemRules = require("SIO/SIO_ItemRules")
local Transfers = require("SIO/SIO_Transfers")

local EquipmentPanel = ISPanel:derive("SIOEquipmentPanel")
local FIXED_HEIGHT = 610

local COLORS = {
    background = { r = 0.018, g = 0.021, b = 0.024, a = 0.99 },
    header = { r = 0.050, g = 0.055, b = 0.060, a = 0.99 },
    inset = { r = 0.030, g = 0.034, b = 0.038, a = 0.98 },
    slot = { r = 0.055, g = 0.061, b = 0.067, a = 0.97 },
    slotOccupied = { r = 0.085, g = 0.081, b = 0.068, a = 0.98 },
    slotHover = { r = 0.16, g = 0.13, b = 0.075, a = 0.99 },
    border = { r = 0.64, g = 0.39, b = 0.16, a = 0.86 },
    emptyBorder = { r = 0.30, g = 0.33, b = 0.35, a = 0.72 },
    muted = { r = 0.58, g = 0.61, b = 0.63, a = 1.0 },
    green = { r = 0.35, g = 0.92, b = 0.48, a = 1.0 },
}

-- Conceptually mirrors a paper-doll equipment screen while using original
-- layout/rendering code and the game's own body silhouette.
local SLOT_DEFINITIONS = {
    { key = "head", labelKey = "UI_SIO_Head", label = "HEAD", x = 0.06, y = 91, match = { "hat", "fullhat", "sweaterhat", "jackethat" } },
    { key = "face", labelKey = "UI_SIO_Face", label = "FACE", x = 0.79, y = 91, match = { "mask", "eyes", "eye", "scba" } },
    { key = "neck", labelKey = "UI_SIO_Neck", label = "NECK", x = 0.06, y = 158, match = { "neck", "scarf" } },
    { key = "torso", labelKey = "UI_SIO_Torso", label = "TORSO", x = 0.425, y = 143, match = { "shirt", "tshirt", "tank", "sweater", "jacket", "torso", "dress", "robe", "boilersuit", "fullsuit" } },
    { key = "vest", labelKey = "UI_SIO_Vest", label = "VEST", x = 0.79, y = 158, match = { "vest", "webbing", "satchel", "shoulderholster", "ammostrap" } },
    { key = "back", labelKey = "UI_SIO_Back", label = "BACK", x = 0.06, y = 225, match = { "back", "tail" } },
    { key = "waist", labelKey = "UI_SIO_Waist", label = "WAIST", x = 0.425, y = 218, match = { "belt", "fannypack", "waist" } },
    { key = "jewelry", labelKey = "UI_SIO_Jewelry", label = "JEWELRY", x = 0.79, y = 225, match = { "necklace", "ears", "ear", "nose", "belly", "ring", "wrist" } },
    { key = "leftHand", labelKey = "UI_SIO_LeftHand", label = "L HAND", x = 0.06, y = 292, match = { "handsleft", "lefthand", "leftwrist", "leftmiddle", "leftring" } },
    { key = "rightHand", labelKey = "UI_SIO_RightHand", label = "R HAND", x = 0.79, y = 292, match = { "handsright", "righthand", "rightwrist", "rightmiddle", "rightring", "hands" } },
    { key = "legs", labelKey = "UI_SIO_Legs", label = "LEGS", x = 0.30, y = 337, match = { "pants", "short", "skirt", "legs", "underwear" } },
    { key = "feet", labelKey = "UI_SIO_Feet", label = "FEET", x = 0.57, y = 337, match = { "shoes", "socks", "ankle" } },
}

local function normalizedLocation(value)
    return string.lower(tostring(value or "")):gsub("[^%w]", "")
end

local function matchesSlot(location, definition)
    local normalized = string.lower(tostring(location or ""))
    for _, token in ipairs(definition.match) do
        local key = string.lower(tostring(token or ""))
        if normalized == key or string.find(normalized, key, 1, true) then return true end
    end
    return false
end

local SLOT_MATCH_PRIORITY = {
    "torso", "vest", "jewelry", "face", "head", "neck", "back",
    "leftHand", "rightHand", "waist", "legs", "feet",
}

local function slotForLocation(slots, location)
    for _, key in ipairs(SLOT_MATCH_PRIORITY) do
        for _, slot in ipairs(slots) do
            if slot.definition.key == key and matchesSlot(location, slot.definition) then return slot end
        end
    end
    return nil
end

local function itemLocation(item, wrapper)
    if wrapper and wrapper.getLocation then return normalizedLocation(wrapper:getLocation()) end
    if item and item.getBodyLocation then return normalizedLocation(item:getBodyLocation()) end
    if item and item.canBeEquipped then return normalizedLocation(item:canBeEquipped()) end
    return ""
end

local function isWearable(item)
    if not item then return false end
    if item.IsClothing and item:IsClothing() then return true end
    if item.hasTag and ItemTag and ItemTag.WEARABLE and item:hasTag(ItemTag.WEARABLE) then return true end
    local bodyLocation = item.getBodyLocation and tostring(item:getBodyLocation() or "") or ""
    local equipLocation = item.canBeEquipped and tostring(item:canBeEquipped() or "") or ""
    return bodyLocation ~= "" or equipLocation ~= ""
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

function EquipmentPanel:initialise()
    ISPanel.initialise(self)
end

function EquipmentPanel.isUserHidden(playerNum)
    local player = getSpecificPlayer(playerNum or 0)
    local data = player and player:getModData() or nil
    return data and data.SIOEquipmentHidden == true or false
end

function EquipmentPanel.setUserHidden(playerNum, hidden)
    local player = getSpecificPlayer(playerNum or 0)
    if player then player:getModData().SIOEquipmentHidden = hidden == true end
end

function EquipmentPanel.toggle(playerNum)
    local panels = SIO.equipmentPanels or {}
    for _, panel in ipairs(panels) do
        if panel.playerNum == playerNum then
            panel.isCollapsed = not panel.isCollapsed
            return
        end
    end
end

function EquipmentPanel:rebuildSlots()
    local size = math.max(50, math.min(58, math.floor(self.width * 0.148)))
    local slots = {}
    for _, definition in ipairs(SLOT_DEFINITIONS) do
        table.insert(slots, {
            definition = definition,
            x = math.floor((self.width - size) * definition.x),
            y = definition.y,
            width = size,
            height = size,
            items = {},
            kind = "worn",
        })
    end

    local player = getSpecificPlayer(self.playerNum)
    local worn = player and player:getWornItems() or nil
    if worn then
        for index = 0, worn:size() - 1 do
            local wrapper = worn:get(index)
            local item = wrapper and wrapper:getItem() or nil
            if item then
                local location = itemLocation(item, wrapper)
                local slot = slotForLocation(slots, location)
                if not slot then
                    for _, candidate in ipairs(slots) do
                        if candidate.definition.key == "torso" then slot = candidate break end
                    end
                end
                if slot then table.insert(slot.items, item) end
            end
        end
    end

    local heldY = 427
    local margin, gap = 12, 8
    local heldWidth = math.floor((self.width - margin * 2 - gap) / 2)
    table.insert(slots, { x = margin, y = heldY, width = heldWidth, height = 60, items = { player and player:getPrimaryHandItem() }, labelKey = "UI_SIO_Primary", label = "PRIMARY", kind = "held" })
    table.insert(slots, { x = margin + heldWidth + gap, y = heldY, width = heldWidth, height = 60, items = { player and player:getSecondaryHandItem() }, labelKey = "UI_SIO_Secondary", label = "SECONDARY", kind = "held" })

    local hotbarY = 531
    local hotbar = player and getPlayerHotbar(player:getPlayerNum()) or nil
    local count = hotbar and math.min(5, #hotbar.availableSlot) or 5
    local hotbarWidth = math.floor((self.width - margin * 2 - gap * (count - 1)) / count)
    for index = 1, count do
        local slotDefinition = hotbar and hotbar.availableSlot[index] or nil
        local attached = hotbar and hotbar.attachedItems[index] or nil
        table.insert(slots, {
            x = margin + (index - 1) * (hotbarWidth + gap), y = hotbarY,
            width = hotbarWidth, height = 55, items = { attached },
            label = tostring(index), sublabel = slotDefinition and (slotDefinition.name or (slotDefinition.def and slotDefinition.def.name)) or "",
            kind = "hotbar", hotbarIndex = index, hotbarSlot = slotDefinition,
        })
    end
    self.slots = slots
    self.heldY, self.hotbarY = heldY, hotbarY
end

function EquipmentPanel:slotAt(x, y)
    for _, slot in ipairs(self.slots or {}) do
        if x >= slot.x and x < slot.x + slot.width and y >= slot.y and y < slot.y + slot.height then return slot end
    end
    return nil
end

function EquipmentPanel:itemForSlot(slot)
    if not slot then return nil end
    if slot.kind == "worn" and slot.definition and #slot.items > 0 then
        local selectedId = self.layerSelection and self.layerSelection[slot.definition.key] or nil
        if selectedId ~= nil then
            for _, item in ipairs(slot.items) do
                local itemId = item and item.getID and tostring(item:getID()) or tostring(item)
                if itemId == selectedId then return item end
            end
        end
    end
    for index = #slot.items, 1, -1 do if slot.items[index] then return slot.items[index] end end
    return nil
end

function EquipmentPanel:layerIndexForSlot(slot)
    if not slot or slot.kind ~= "worn" or #slot.items <= 0 then return 0, 0 end
    local selected = self:itemForSlot(slot)
    for index, item in ipairs(slot.items) do
        if item == selected then return index, #slot.items end
    end
    return #slot.items, #slot.items
end

local function layerButtonBounds(slot)
    local width = math.min(40, slot.width - 4)
    return slot.x + slot.width - width - 2, slot.y + slot.height - 21, width, 17
end

function EquipmentPanel:isLayerButtonAt(slot, x, y)
    if not slot or slot.kind ~= "worn" or #slot.items <= 1 then return false end
    local buttonX, buttonY, buttonWidth, buttonHeight = layerButtonBounds(slot)
    return x >= buttonX and x < buttonX + buttonWidth and y >= buttonY and y < buttonY + buttonHeight
end

function EquipmentPanel:cycleSlotLayer(slot, direction)
    if not slot or slot.kind ~= "worn" or not slot.definition or #slot.items <= 1 then return false end
    local index, count = self:layerIndexForSlot(slot)
    direction = direction and direction < 0 and -1 or 1
    index = ((index - 1 + direction) % count) + 1
    local item = slot.items[index]
    if not item then return false end
    self.layerSelection[slot.definition.key] = item.getID and tostring(item:getID()) or tostring(item)
    self.pendingDrag = nil
    self.lastClickItem, self.lastClickTime = nil, nil
    self:showTooltip(item)
    return true
end

function EquipmentPanel:showTooltip(item)
    if item then
        if not self.toolRender then
            self.toolRender = ISToolTipInv:new(item)
            self.toolRender:initialise()
            self.toolRender:setOwner(self)
            self.toolRender:setCharacter(getSpecificPlayer(self.playerNum))
        else
            self.toolRender:setItem(item)
        end
        self.toolRender:addToUIManager()
        self.toolRender:setVisible(true)
        self.toolRender:bringToTop()
    elseif self.toolRender then
        self.toolRender:removeFromUIManager()
        self.toolRender:setVisible(false)
    end
end

function EquipmentPanel:onMouseMove(dx, dy)
    self.hoveredSlot = self:slotAt(self:getMouseX(), self:getMouseY())
    self:showTooltip(self:itemForSlot(self.hoveredSlot))
    if self.pendingDrag and not SIO.equipmentDrag then
        local x, y = self:getMouseX(), self:getMouseY()
        if math.abs(x - self.pendingDrag.x) > 4 or math.abs(y - self.pendingDrag.y) > 4 then
            SIO.equipmentDrag = { sourcePanel = self, sourceSlot = self.pendingDrag.slot, item = self.pendingDrag.item }
            local page = getPlayerInventory(self.playerNum)
            if page then page.isCollapsed = false; page:setVisible(true); page:bringToTop() end
            self.pendingDrag = nil
        end
    end
end

function EquipmentPanel:onMouseMoveOutside(dx, dy)
    self.hoveredSlot = nil
    self:showTooltip(nil)
end

function EquipmentPanel:activateItem(item)
    if item then
        if ItemRules.isLocked(item) then
            SIO.notify(getSpecificPlayer(self.playerNum), SIO.getText("UI_SIO_Locked", "This item is locked in place."))
            return
        end
        local player = getSpecificPlayer(self.playerNum)
        local hotbar = player and getPlayerHotbar(player:getPlayerNum()) or nil
        if hotbar and hotbar.isItemAttached and hotbar:isItemAttached(item) then
            if not Grid.canAccept(player:getInventory(), item, player) then
                SIO.notify(player, SIO.getText("UI_SIO_NoRoom", "No tile space available."))
                return
            end
            hotbar:removeItem(item, true)
            return
        end
        ISInventoryPaneContextMenu.unequipItem(item, self.playerNum)
    end
end

-- How close (px) an edge has to get to the Main inventory panel to snap/dock.
local DOCK_SNAP_DISTANCE = 24
local DOCK_GAP = 4

local function dockTargetPage(self)
    local page = self.inventoryPage
    if not page or not page.getIsVisible or not page:getIsVisible() then return nil end
    return page
end

function EquipmentPanel:applyDockPosition()
    if not self.dockSide then return end
    local page = dockTargetPage(self)
    if not page then return end
    local px, py = page:getX(), page:getY()
    local pw, ph = page:getWidth(), page:getHeight()
    if self.dockSide == "right" then
        self:setX(px + pw + DOCK_GAP)
        self:setY(py)
    elseif self.dockSide == "left" then
        self:setX(px - self:getWidth() - DOCK_GAP)
        self:setY(py)
    elseif self.dockSide == "top" then
        self:setX(px)
        self:setY(py - self:getHeight() - DOCK_GAP)
    elseif self.dockSide == "bottom" then
        self:setX(px)
        self:setY(py + ph + DOCK_GAP)
    end
    -- Docking to the left/top of a page that sits near the screen edge (or
    -- after a resolution change) produced negative coordinates and the panel
    -- vanished off-screen. Keep at least the header reachable.
    local screenW = getCore():getScreenWidth()
    local screenH = getCore():getScreenHeight()
    self:setX(math.max(0, math.min(self:getX(), math.max(0, screenW - 48))))
    self:setY(math.max(0, math.min(self:getY(), math.max(0, screenH - 48))))
end

-- Called right after a window-drag ends: checks whether the panel's edge
-- landed close enough to one side of the Main panel to snap/dock to it.
function EquipmentPanel:evaluateDockSnap()
    local page = dockTargetPage(self)
    if not page then self.dockSide = nil; return end

    local px, py = page:getX(), page:getY()
    local pw, ph = page:getWidth(), page:getHeight()
    local sx, sy = self:getX(), self:getY()
    local sw, sh = self:getWidth(), self:getHeight()

    local distRight = math.abs(sx - (px + pw))
    local distLeft = math.abs((sx + sw) - px)
    local distTop = math.abs((sy + sh) - py)
    local distBottom = math.abs(sy - (py + ph))

    local verticallyAligned = (sy < py + ph) and (sy + sh > py)
    local horizontallyAligned = (sx < px + pw) and (sx + sw > px)

    if verticallyAligned and distRight <= DOCK_SNAP_DISTANCE then
        self.dockSide = "right"
    elseif verticallyAligned and distLeft <= DOCK_SNAP_DISTANCE then
        self.dockSide = "left"
    elseif horizontallyAligned and distBottom <= DOCK_SNAP_DISTANCE then
        self.dockSide = "bottom"
    elseif horizontallyAligned and distTop <= DOCK_SNAP_DISTANCE then
        self.dockSide = "top"
    else
        self.dockSide = nil
    end

    if self.dockSide then self:applyDockPosition() end
end

function EquipmentPanel:onMouseDown(x, y)
    if x >= self.width - 30 and y >= 5 and y <= 28 then
        EquipmentPanel.toggle(self.playerNum)
        return true
    end
    local slot = self:slotAt(x, y)
    if self:isLayerButtonAt(slot, x, y) then
        return self:cycleSlotLayer(slot, isShiftKeyDown and isShiftKeyDown() and -1 or 1)
    end
    local item = self:itemForSlot(slot)
    if item then
        if ItemRules.isLocked(item) then return true end
        local now = getTimestampMs()
        if self.lastClickItem == item and self.lastClickTime and now - self.lastClickTime <= 500 then
            self.lastClickItem, self.lastClickTime = nil, nil
            self:activateItem(item)
            return true
        end
        self.lastClickItem, self.lastClickTime = item, now
        self.pendingDrag = { item = item, slot = slot, x = x, y = y }
        return true
    end
    -- Nothing interactive under the cursor: start a manual drag instead of
    -- relying on ISPanel's built-in moveWithMouse - delegating to
    -- ISPanel.onMouseDown here did not actually move the panel in practice,
    -- so this tracks the mouse offset directly and repositions the panel
    -- every frame in update() instead.
    self.dockSide = nil
    self.dragging = true
    self.dragOffsetX = getMouseX() - self:getX()
    self.dragOffsetY = getMouseY() - self:getY()
    return true
end

function EquipmentPanel:onMouseUp(x, y)
    self.pendingDrag = nil
    self.dragging = false
    self:evaluateDockSnap()
    return true
end

function EquipmentPanel:onMouseUpOutside(x, y)
    self.pendingDrag = nil
    return true
end

function EquipmentPanel:onRightMouseUp(x, y)
    local item = self:itemForSlot(self:slotAt(x, y))
    if item then ISInventoryPaneContextMenu.createMenu(self.playerNum, true, { item }, self:getAbsoluteX() + x, self:getAbsoluteY() + y) end
    return true
end

function EquipmentPanel:acceptGridDrag(drag)
    local player = getSpecificPlayer(self.playerNum)
    if not player then return false end
    local targetSlot = self:slotAt(self:getMouseX(), self:getMouseY())
    if targetSlot and (targetSlot.kind == "hotbar"
        or (targetSlot.kind == "worn" and targetSlot.definition
            and (targetSlot.definition.key == "back" or targetSlot.definition.key == "waist"))) then
        for _, item in ipairs(drag.items or { drag.entry.item }) do
            local attachmentSlot = self:resolveAttachmentSlot(item, targetSlot)
            local attached, handled = self:attachToHotbarSlot(item, attachmentSlot)
            if attached then return true end
            if handled then return false end
        end
        SIO.notify(player, SIO.getText("UI_SIO_InvalidAttachment", "This item cannot use that attachment slot."))
        return false
    end
    local accepted = false
    for _, item in ipairs(drag.items or { drag.entry.item }) do
        if ItemRules.isLocked(item) then
            SIO.notify(player, SIO.getText("UI_SIO_Locked", "This item is locked in place."))
        elseif isWearable(item) then
            ISInventoryPaneContextMenu.onWearItems({ item }, self.playerNum)
            accepted = true
        elseif instanceof and instanceof(item, "HandWeapon") and drag.sourcePanel and drag.sourcePanel.inventoryPane then
            drag.sourcePanel.inventoryPane:doContextualDblClick(item)
            accepted = true
        end
    end
    return accepted
end

function EquipmentPanel:resolveAttachmentSlot(item, targetSlot)
    if not item or not targetSlot then return nil end
    if targetSlot.kind == "hotbar" then return targetSlot end
    local targetKey = targetSlot.definition and targetSlot.definition.key or nil
    if targetKey ~= "back" and targetKey ~= "waist" then return nil end
    local player = getSpecificPlayer(self.playerNum)
    local hotbar = player and getPlayerHotbar(player:getPlayerNum()) or nil
    if not hotbar or not hotbar.canBeAttached then return nil end
    local firstCompatible = nil
    for _, candidate in ipairs(self.slots or {}) do
        if candidate.kind == "hotbar" and candidate.hotbarSlot then
            local definition = candidate.hotbarSlot.def
            local descriptor = string.lower(table.concat({
                tostring(candidate.sublabel or ""),
                tostring(candidate.hotbarSlot.name or ""),
                tostring(definition and definition.name or ""),
                tostring(definition and definition.type or ""),
            }, " "))
            local locationMatches = targetKey == "back" and string.find(descriptor, "back", 1, true)
                or targetKey == "waist" and (string.find(descriptor, "belt", 1, true)
                    or string.find(descriptor, "holster", 1, true)
                    or string.find(descriptor, "waist", 1, true))
            if locationMatches and hotbar:canBeAttached(candidate.hotbarSlot, item) then
                firstCompatible = firstCompatible or candidate
                if not (hotbar.attachedItems and hotbar.attachedItems[candidate.hotbarIndex]) then return candidate end
            end
        end
    end
    return firstCompatible
end

function EquipmentPanel:canReplaceHotbarItem(item, slot, player, hotbar)
    local displaced = hotbar.attachedItems and hotbar.attachedItems[slot.hotbarIndex] or nil
    if not displaced or displaced == item then return true end

    -- Simulate the exact post-swap grid: the incoming item becomes bulk-free
    -- while the displaced attachment must fit without moving existing items.
    local wasPending = SIO.isPendingEquip(item)
    SIO.setPendingEquip(item, true)
    local fits = Grid.canAccept(player:getInventory(), displaced, player)
    if not wasPending then SIO.setPendingEquip(item, false) end
    return fits == true
end

function EquipmentPanel:attachToHotbarSlot(item, slot)
    if not item or not slot or slot.kind ~= "hotbar" or not slot.hotbarSlot then return false end
    local player = getSpecificPlayer(self.playerNum)
    local hotbar = player and getPlayerHotbar(player:getPlayerNum()) or nil
    if not hotbar or not hotbar.canBeAttached or not hotbar.attachItem then return false end
    if ItemRules.isLocked(item) then
        SIO.notify(player, SIO.getText("UI_SIO_Locked", "This item is locked in place."))
        return false, true
    end
    local displaced = hotbar.attachedItems and hotbar.attachedItems[slot.hotbarIndex] or nil
    if displaced and displaced ~= item and ItemRules.isLocked(displaced) then
        SIO.notify(player, SIO.getText("UI_SIO_Locked", "This item is locked in place."))
        return false, true
    end
    if not hotbar:canBeAttached(slot.hotbarSlot, item) then return false end
    if item.getAttachedSlot and item:getAttachedSlot() == slot.hotbarIndex then return true end
    if not self:canReplaceHotbarItem(item, slot, player, hotbar) then
        SIO.notify(player, SIO.getText("UI_SIO_NoRoom", "No tile space available."))
        return false, true
    end

    if hotbar.isItemAttached and hotbar:isItemAttached(item) then hotbar:removeItem(item, true) end
    local slotDefinition = slot.hotbarSlot.def
    local attachmentType = item.getAttachmentType and item:getAttachmentType() or nil
    local attachment = slotDefinition and slotDefinition.attachments and slotDefinition.attachments[attachmentType] or nil
    if not attachment then return false end
    hotbar:attachItem(item, attachment, slot.hotbarIndex, slotDefinition, true)
    return true, true
end

function EquipmentPanel:updateEquipmentDragContainerHover()
    local drag = SIO.equipmentDrag
    if not drag or drag.sourcePanel ~= self or not isMouseButtonDown(0) then return end
    local page, button = hoveredLootContainerButton(self.playerNum)
    local container = button and button.inventory or nil
    if not container or drag.hoveredIconContainer == container then return end
    drag.hoveredIconContainer = container
    if page.inventoryPane.inventory ~= container then page:selectContainer(button) end
end

function EquipmentPanel:finishEquipmentDrag()
    local drag = SIO.equipmentDrag
    if not drag or drag.sourcePanel ~= self or isMouseButtonDown(0) then return end
    if self:isMouseOver() then
        local targetSlot = self:slotAt(self:getMouseX(), self:getMouseY())
        local attachmentSlot = self:resolveAttachmentSlot(drag.item, targetSlot)
        if attachmentSlot then
            self:attachToHotbarSlot(drag.item, attachmentSlot)
            SIO.equipmentDrag = nil
            return
        end
    end
    local lootPage, containerButton = hoveredLootContainerButton(self.playerNum)
    if containerButton and containerButton.inventory then
        if lootPage.inventoryPane.inventory ~= containerButton.inventory then lootPage:selectContainer(containerButton) end
        Transfers.queueEquipmentItem(getSpecificPlayer(self.playerNum), drag.item, containerButton.inventory)
        SIO.equipmentDrag = nil
        return
    end
    local target = nil
    for _, panel in ipairs(SIO.panels or {}) do
        if isVisiblePanel(panel) and panel:isMouseOver() then
            target = panel
            break
        end
    end
    if target then
        if target.isPlayerInventory then
            self:activateItem(drag.item)
        elseif target.container then
            Transfers.queueEquipmentItem(getSpecificPlayer(self.playerNum), drag.item, target.container)
        end
    end
    SIO.equipmentDrag = nil
end

local function drawSection(panel, title, y)
    panel:drawText(title, 12, y, 0.72, 0.75, 0.77, 1, UIFont.Small)
    local textWidth = getTextManager():MeasureStringX(UIFont.Small, title)
    panel:drawRect(18 + textWidth, y + 7, panel.width - textWidth - 30, 1, 0.42, COLORS.border.r, COLORS.border.g, COLORS.border.b)
end

local function drawStatChip(panel, text, x, width)
    panel:drawRect(x, 34, width, 23, 0.92, 0.025, 0.070, 0.035)
    panel:drawRectBorder(x, 34, width, 23, 0.74, 0.22, 0.48, 0.25)
    panel:drawTextCentre(text, x + width / 2, 38, COLORS.green.r, COLORS.green.g, COLORS.green.b, 1, UIFont.Small)
end

function EquipmentPanel:drawSlot(slot)
    local item = self:itemForSlot(slot)
    local hovered = slot == self.hoveredSlot
    local fill = hovered and COLORS.slotHover or (item and COLORS.slotOccupied or COLORS.slot)
    local border = (hovered or item) and COLORS.border or COLORS.emptyBorder
    self:drawRect(slot.x, slot.y, slot.width, slot.height, fill.a, fill.r, fill.g, fill.b)
    self:drawRectBorder(slot.x, slot.y, slot.width, slot.height, hovered and 1 or border.a, border.r, border.g, border.b)
    local labelKey = slot.labelKey or (slot.definition and slot.definition.labelKey)
    local fallbackLabel = slot.label or (slot.definition and slot.definition.label) or ""
    local label = labelKey and SIO.getText(labelKey, fallbackLabel) or fallbackLabel
    self:drawTextCentre(label, slot.x + slot.width / 2, slot.y + 2, item and 0.78 or 0.59, item and 0.80 or 0.62, item and 0.81 or 0.65, 1, UIFont.Small)
    if item then
        local iconSize = math.min(slot.height - 19, slot.width - 8)
        ISInventoryItem.renderItemIcon(self, item, slot.x + (slot.width - iconSize) / 2, slot.y + 16, 1, iconSize, iconSize)
        local condition = ItemRules.getConditionFraction(item)
        if condition ~= nil then
            self:drawRect(slot.x + 3, slot.y + slot.height - 5, (slot.width - 6) * condition, 3, 0.95, 0.72 - condition * 0.34, 0.18 + condition * 0.60, 0.10)
        end
        if #slot.items > 1 then
            local layerIndex, layerCount = self:layerIndexForSlot(slot)
            local buttonX, buttonY, buttonWidth, buttonHeight = layerButtonBounds(slot)
            local buttonHover = hovered and self:isLayerButtonAt(slot, self:getMouseX(), self:getMouseY())
            self:drawRect(buttonX, buttonY, buttonWidth, buttonHeight, 0.96,
                buttonHover and 0.12 or 0.04, buttonHover and 0.30 or 0.22, buttonHover and 0.14 or 0.08)
            self:drawRectBorder(buttonX, buttonY, buttonWidth, buttonHeight, buttonHover and 1 or 0.72,
                COLORS.green.r, COLORS.green.g, COLORS.green.b)
            self:drawTextCentre(tostring(layerIndex) .. "/" .. tostring(layerCount) .. " >",
                buttonX + buttonWidth / 2, buttonY + 1, COLORS.green.r, COLORS.green.g, COLORS.green.b, 1, UIFont.Small)
        end
    else
        self:drawRectBorder(slot.x + 6, slot.y + 19, slot.width - 12, slot.height - 27, 0.16, 0.60, 0.63, 0.65)
    end
end

function EquipmentPanel:prerender()
    ISPanel.prerender(self)
    if self.isCollapsed and self:getHeight() > 70 then
        self:setHeight(70)
    elseif not self.isCollapsed and self:getHeight() <= 70 then
        self:setHeight(FIXED_HEIGHT)
    end
    if not self.isCollapsed then
        self:rebuildSlots()
    end
    self:drawRect(0, 0, self.width, self.height, COLORS.background.a, COLORS.background.r, COLORS.background.g, COLORS.background.b)
    self:drawRect(0, 0, self.width, 64, COLORS.header.a, COLORS.header.r, COLORS.header.g, COLORS.header.b)
    self:drawRectBorder(0, 0, self.width, self.height, COLORS.border.a, COLORS.border.r, COLORS.border.g, COLORS.border.b)
    self:drawRectBorder(3, 3, self.width - 6, self.height - 6, 0.28, 0.42, 0.43, 0.44)
    self:drawText(SIO.getText("UI_SIO_EquipmentTitle", "EQUIPMENT"), 12, 8, 0.96, 0.96, 0.96, 1, UIFont.Medium)
    self:drawRect(self.width - 31, 7, 23, 22, 0.95, 0.055, 0.060, 0.065)
    self:drawRectBorder(self.width - 31, 7, 23, 22, 0.62, COLORS.emptyBorder.r, COLORS.emptyBorder.g, COLORS.emptyBorder.b)
    self:drawTextCentre(self.isCollapsed and "v" or "^", self.width - 19.5, 10, 0.88, 0.89, 0.90, 1, UIFont.Small)

    if self.isCollapsed then return end

    local player = getSpecificPlayer(self.playerNum)
    local tiles, reduction = Capacity.getPlayerCapacity(player)
    drawStatChip(self, SIO.formatText("UI_SIO_BulkChipFormat", "+%d BULK", math.max(0, tiles - SIO.Settings.playerBaseTiles())), 12, 88)
    drawStatChip(self, SIO.formatText("UI_SIO_CarryChipFormat", "+%d%% CARRY", math.floor(reduction * 100 + 0.5)), 106, 96)

    self:drawRect(7, 69, self.width - 14, 333, COLORS.inset.a, COLORS.inset.r, COLORS.inset.g, COLORS.inset.b)
    self:drawRectBorder(7, 69, self.width - 14, 333, 0.42, COLORS.emptyBorder.r, COLORS.emptyBorder.g, COLORS.emptyBorder.b)
    local bodyTexture = getTexture("media/ui/defense/" .. ((player and player:isFemale()) and "female" or "male") .. "_base.png")
    if bodyTexture then
        local bodyHeight = 300
        local bodyWidth = math.floor(bodyHeight * bodyTexture:getWidthOrig() / bodyTexture:getHeightOrig())
        self:drawTextureScaled(bodyTexture, (self.width - bodyWidth) / 2, 82, bodyWidth, bodyHeight, 0.58, 0.62, 0.64, 0.68)
    end
    for _, slot in ipairs(self.slots or {}) do self:drawSlot(slot) end
    drawSection(self, SIO.getText("UI_SIO_HeldItems", "HELD ITEMS"), self.heldY - 22)
    drawSection(self, SIO.getText("UI_SIO_QuickAccess", "QUICK ACCESS"), self.hotbarY - 22)

    if SIO.equipmentDrag and SIO.equipmentDrag.sourcePanel == self then
        local item = SIO.equipmentDrag.item
        ISInventoryItem.renderItemIcon(self, item, self:getMouseX() - 20, self:getMouseY() - 20, 0.55, 40, 40)
    end
end

function EquipmentPanel:syncWithInventory()
    local page = self.inventoryPage
    if page and page.equipmentUiPanel and page.equipmentUiPanel ~= self then
        page.equipmentUiPanel:setVisible(false)
        page.equipmentUiPanel.isClosed = true
    end
    local visible = SIO.Settings.showEquipmentPanel() and not EquipmentPanel.isUserHidden(self.playerNum)
        and page and page:getIsVisible() and not page.isCollapsed
    self:setVisible(visible == true)
end

function EquipmentPanel:update()
    ISPanel.update(self)
    if self.dragging then
        if isMouseButtonDown(0) then
            self:setX(getMouseX() - (self.dragOffsetX or 0))
            self:setY(getMouseY() - (self.dragOffsetY or 0))
        else
            -- Safety net in case onMouseUp is ever missed (e.g. mouse
            -- released outside the panel/window): stop dragging as soon as
            -- the button is no longer down, instead of sticking to the
            -- cursor forever.
            self.dragging = false
            self:evaluateDockSnap()
        end
    end
    self:updateEquipmentDragContainerHover()
    self:finishEquipmentDrag()
    if self.dockSide then self:applyDockPosition() end
    local player = getSpecificPlayer(self.playerNum)
    if player and self:getIsVisible() then
        local data = player:getModData()
        data.SIOEquipmentPanel = data.SIOEquipmentPanel or {}
        data.SIOEquipmentPanel.x = self:getX()
        data.SIOEquipmentPanel.y = self:getY()
        data.SIOEquipmentPanel.width = self:getWidth()
        data.SIOEquipmentPanel.height = self:getHeight()
        data.SIOEquipmentPanel.isCollapsed = self.isCollapsed or false
        data.SIOEquipmentPanel.dockSide = self.dockSide
    end
end

function EquipmentPanel:new(inventoryPage, playerNum)
    local object = ISPanel:new(0, 0, SIO.Settings.equipmentPanelWidth(), FIXED_HEIGHT)
    setmetatable(object, self)
    self.__index = self
    object.inventoryPage = inventoryPage
    object.playerNum = playerNum or 0
    object.slots = {}
    object.layerSelection = {}
    object.backgroundColor = COLORS.background
    object.borderColor = COLORS.border
    object.moveWithMouse = true
    object.isCollapsed = false
    local player = getSpecificPlayer(playerNum or 0)
    local hasSavedPlacement = false
    if player then
        local data = player:getModData()
        local saved = data.SIOEquipmentPanel or {}
        if saved.x and saved.y then
            hasSavedPlacement = true
            -- Clamp the restored position to the CURRENT screen: coordinates
            -- saved at a higher resolution (or while docked to an inventory
            -- page that has since moved) otherwise spawn the panel off-screen
            -- with no way to grab it back.
            local screenW = getCore():getScreenWidth()
            local screenH = getCore():getScreenHeight()
            object:setX(math.max(0, math.min(saved.x, math.max(0, screenW - 48))))
            object:setY(math.max(0, math.min(saved.y, math.max(0, screenH - 48))))
        end
        if saved.width and saved.height then
            object:setWidth(math.max(180, math.min(saved.width, getCore():getScreenWidth())))
            -- Height is layout-driven (70 collapsed / FIXED_HEIGHT expanded);
            -- prerender already reconciles it, so only keep it sane here.
            object:setHeight(math.max(70, saved.height))
        end
        if saved.isCollapsed ~= nil then
            object.isCollapsed = saved.isCollapsed
        end
        if saved.dockSide then
            object.dockSide = saved.dockSide
            hasSavedPlacement = true
        end
    end

    if not hasSavedPlacement then
        -- Nothing saved yet for this character (brand new panel): default
        -- to docking right next to the Main inventory panel instead of
        -- ISPanel's (0,0) default, which is what made this look permanently
        -- stuck in the top-left corner. update() re-applies this every
        -- frame once inventoryPage has a real position, so it self-corrects
        -- even if Main isn't laid out yet at this exact construction point.
        object.dockSide = "right"
    end

    return object
end

return EquipmentPanel
