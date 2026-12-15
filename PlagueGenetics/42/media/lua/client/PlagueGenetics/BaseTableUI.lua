-- The window of the base. BaseTableUI.open asks the server for a table, and the window appears when it answers with its state.
-- It shows what the server sent (ClientState.base) and sends deliverCores and buyBaseUpgrade; the texts and the measures are in
-- BaseTableView.lua. It closes when the player walks away or dies, and when the table is gone or the base is no longer his.
if isServer() then return end

require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISCollapsableWindow"
local Area = require "PlagueGenetics/core/Area"
local ClientState = require "PlagueGenetics/ClientState"
local Config = require "PlagueGenetics/Config"
local Net = require "PlagueGenetics/Net"
local Style = require "PlagueGenetics/Style"
local TableObject = require "PlagueGenetics/TableObject"
local View = require "PlagueGenetics/BaseTableView"

local BaseTableUI = {}

local CORE = "PlagueGenetics.HeartCore"
local ANSWER_MS = 5000 -- without an answer, it can be asked for again
local CHECK_MS = 500   -- how often it looks at the player, his cores and the table
local WHEEL = 40       -- pixels per step
local colors, FONT = Style.colors, UIFont.Small

-- ---- The branches and the log ----

local Body = ISPanel:derive("PlagueGeneticsBaseBody")

local LOOKS = {
    available = { back = colors.box, border = colors.boxBorder, title = colors.text },
    locked = { back = colors.locked, title = colors.muted }, -- dashed
    max = { back = colors.owned, border = colors.green, title = colors.ownedText },
}

local function drawButton(ui, buy, y, enabled, over)
    Style.fill(ui, buy.x, y, buy.w, buy.h, enabled and colors.owned or colors.box)
    Style.border(ui, buy.x, y, buy.w, buy.h, over and colors.hover or enabled and colors.green or colors.boxBorder)
    Style.lines(ui, { buy.text }, buy.x, y + 4, enabled and colors.text or colors.muted, FONT, buy.w)
end

function Body:prerender()
    local window = self.parent
    if window.isCollapsed then return end
    local layout, scroll, line = window.layout, window.scroll, Style.lineHeight(FONT)
    local over = self:isMouseOver() and View.buttonAt(layout, self:getMouseX(), self:getMouseY(), scroll)
    local function seen(y, h) return y + h > 0 and y < self.height end
    if window.maxScroll > 0 then self:setStencilRect(0, 0, self.width, self.height) end
    for _, row in ipairs(layout.rows) do
        local y, look = row.y - scroll, LOOKS[row.look]
        if seen(y, row.h) then
            Style.fill(self, row.x, y, row.w, row.h, look.back)
            if look.border then Style.border(self, row.x, y, row.w, row.h, look.border)
            else Style.dashedBorder(self, row.x, y, row.w, row.h, colors.lockedBorder) end
            local below = Style.lines(self, row.name, row.nameX, y + 8, look.title, FONT)
            Style.lines(self, { row.level }, row.nameX, below, colors.amber, FONT)
            below = Style.lines(self, row.title, row.textX, y + 8, look.title, FONT)
            below = Style.lines(self, row.text, row.textX, below, colors.muted, FONT)
            Style.lines(self, row.note, row.textX, below, colors.amber, FONT)
            if row.buy then
                local enabled = row.look == "available" and not window.askedAt
                drawButton(self, row.buy, row.buy.y - scroll, enabled, enabled and row == over)
            end
        end
    end
    if layout.radarTitle then
        Style.lines(self, { layout.radarTitle.text }, layout.radarTitle.x, layout.radarTitle.y - scroll, colors.text, FONT)
        for _, entry in ipairs(layout.radar) do
            if seen(entry.y - scroll, line) then Style.lines(self, { entry.text }, entry.x, entry.y - scroll, colors.muted, FONT) end
        end
    end
    if layout.suitTitle then
        Style.lines(self, { layout.suitTitle.text }, layout.suitTitle.x, layout.suitTitle.y - scroll, colors.text, FONT)
        for _, entry in ipairs(layout.suitLines) do
            if seen(entry.y - scroll, line) then Style.lines(self, { entry.text }, entry.x, entry.y - scroll, colors.muted, FONT) end
        end
        local overGarment = self:isMouseOver() and View.garmentAt(layout, self:getMouseX(), self:getMouseY(), scroll)
        for _, garment in ipairs(layout.garments) do
            local y = garment.button.y - scroll
            if seen(y, garment.button.h) then
                Style.lines(self, { garment.text }, garment.x, garment.y - scroll, colors.text, FONT)
                local enabled = not window.askedAt
                drawButton(self, garment.button, y, enabled, enabled and garment == overGarment)
            end
        end
    end
    Style.lines(self, { layout.logTitle.text }, layout.logTitle.x, layout.logTitle.y - scroll, colors.text, FONT)
    for _, entry in ipairs(layout.log) do
        if seen(entry.y - scroll, line) then Style.lines(self, { entry.text }, entry.x, entry.y - scroll, colors.muted, FONT) end
    end
    if window.maxScroll > 0 then
        self:clearStencilRect()
        self:repaintStencilRect(0, 0, self.width, self.height) -- without it nothing drawn later over it is seen
    end
end

function Body:onMouseDown(x, y)
    local window = self.parent
    window:bringToTop()
    if window.isCollapsed then return true end
    local row = View.buttonAt(window.layout, x, y, window.scroll)
    if row and row.look == "available" then window:buy(row) end
    local garment = not row and View.garmentAt(window.layout, x, y, window.scroll)
    if garment then window:repair(garment) end
    return true
end

function Body:onMouseWheel(steps)
    self.parent:scrollTo(self.parent.scroll + steps * WHEEL)
    return true
end

-- ---- The window ----

local Window = ISCollapsableWindow:derive("PlagueGeneticsBaseWindow")

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.body = Body:new(0, 0, 10, 10)
    self.body:initialise()
    self:addChild(self.body)
    self.deliverButton = ISButton:new(0, 0, 10, 10, "", self, Window.onDeliver)
    self.deliverButton:initialise()
    self:addChild(self.deliverButton)
    self:refresh()
end

-- After a new state, with another resolution and each time it opens.
function Window:refresh()
    local state, core = ClientState.base(), getCore()
    if self.answered and self.answered(state) then self:setAsked(nil) end -- any other state is not the answer
    self.garments = self.garments or {}
    self.layout = View.layout(state, Config.get(), core:getScreenWidth(), core:getScreenHeight(), self:titleBarHeight(), self.garments)
    Style.place(self, { x = self.x, y = self.y, w = self.layout.width, h = self.layout.height }) -- the game keeps it on the screen
    Style.place(self.body, self.layout.body)
    Style.place(self.deliverButton, self.layout.deliver)
    self.maxScroll = View.maxScroll(self.layout)
    self:scrollTo(self.scroll)
    self:countCores()
end

function Window:scrollTo(y) self.scroll = math.max(0, math.min(self.maxScroll, y)) end

-- The damaged garments the player carries, in bags too: list of {id, name}. Only asked for when the table can repair them.
local function damagedGarments(container, found)
    local items = container:getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if instanceof(item, "Clothing") and (item:getModData().ph_breached or (item:hasTag(ItemTag.HAZMAT_SUIT) and item:getHolesNumber() > 0)) then
            found[#found + 1] = { id = item:getID(), name = item:getDisplayName() }
        elseif instanceof(item, "InventoryContainer") then
            damagedGarments(item:getInventory(), found)
        end
    end
    return found
end

function Window:countCores()
    self.cores = getPlayer():getInventory():getAllTypeRecurse(CORE):size()
    self:updateButton()
    if not ClientState.base().suitRepair then
        if #self.garments > 0 then self.garments, self.garmentsKey = {}, nil; self:refresh() end
        return
    end
    local found, key = damagedGarments(getPlayer():getInventory(), {}), {}
    for i = 1, #found do key[i] = found[i].id .. found[i].name end
    key = table.concat(key, "|")
    if key ~= self.garmentsKey then -- the list changed: the window is laid out again
        self.garments, self.garmentsKey = found, key
        self:refresh()
    end
end

function Window:updateButton()
    self.deliverButton.title = getText("IGUI_PG_base_deliver", self.cores)
    Style.button(self.deliverButton, self.cores > 0 and not self.askedAt, true)
end

-- answered(state) says whether a state is the answer to what has just been asked for; nil when nothing is.
function Window:setAsked(answered)
    self.answered, self.askedAt = answered, answered and getTimestampMs() or nil
end

-- One request at a time.
function Window:ask(command, args, answered)
    args.communityId = ClientState.base().communityId
    sendClientCommand(getPlayer(), Net.MODULE, command, args)
    self:setAsked(answered)
    self:updateButton()
end

function Window:buy(row)
    if self.askedAt then return end
    self:ask("buyBaseUpgrade", { branch = row.branch, level = row.next }, function(state) return (state.upgrades[row.branch] or 0) >= row.next end)
end

function Window:repair(garment)
    if self.askedAt then return end
    self:ask("repairSuit", { itemId = garment.id }, function() return false end) -- answered by the notice, or by the time
end

local function delivered(state) return state.coresDelivered.t1 + state.coresDelivered.t2 + state.coresDelivered.t3 end

function Window:onDeliver()
    local before = delivered(ClientState.base())
    self:ask("deliverCores", {}, function(state) return delivered(state) > before end)
end

local function canStay(state, player)
    local at = state.table
    if player:isDead() or math.floor(player:getZ()) ~= at.z then return false end
    if not Area.contains(at, player:getX() - 0.5, player:getY() - 0.5, state.range) then return false end -- measured as the server does
    local square = getCell():getGridSquare(at.x, at.y, at.z)
    return square == nil or TableObject.on(square) ~= nil -- not loaded: the server knows
end

function Window:update()
    ISCollapsableWindow.update(self)
    if not ClientState.base() then return self:close() end
    local now = getTimestampMs()
    if self.askedAt and now - self.askedAt > ANSWER_MS then
        self:setAsked(nil)
        self:updateButton()
    end
    if self.checkedAt and now >= self.checkedAt and now - self.checkedAt < CHECK_MS then return end
    self.checkedAt = now
    if canStay(ClientState.base(), getPlayer()) then self:countCores() else self:close() end
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local layout, body = self.layout, self.layout.body
    local below = Style.lines(self, { layout.points }, layout.pointsX, layout.pointsY, colors.amber, FONT)
    Style.lines(self, layout.delivered, layout.pointsX, below, colors.muted, FONT)
    if self.maxScroll > 0 then -- a bar in the margin
        local length = math.floor(body.h * body.h / layout.contentHeight)
        Style.fill(self, body.x + body.w + 3, body.y + math.floor((body.h - length) * self.scroll / self.maxScroll), 4, length, colors.hover)
    end
end

function Window:close()
    self:setAsked(nil)
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE end
function Window:onKeyRelease(key) if key == Keyboard.KEY_ESCAPE then self:close() end end

-- ---- Opening it ----

local window, openingAt = nil, nil -- openingAt: when the server was asked for a table

-- The window, or nil if it has never been opened.
function BaseTableUI.window() return window end

local function isOpen() return window ~= nil and window:getIsVisible() end

-- x, y, z: the square of any tile of the table. A refusal is told by Notifications.
function BaseTableUI.open(x, y, z)
    openingAt = getTimestampMs()
    sendClientCommand(getPlayer(), Net.MODULE, "openBase", { x = x, y = y, z = z })
end

local function show()
    local first = window == nil
    window = window or Style.window(Window:new(0, 0, 200, 200), getText("IGUI_PG_base_title")) -- refresh gives the real size
    window.scroll = 0
    window:addToUIManager() -- the first time it creates the children, and with them its size
    window:setVisible(true)
    if first then window:centerOnScreen(0) else window:refresh() end
    window:bringToTop()
end

ClientState.onBaseChanged(function(state)
    local opening = openingAt and getTimestampMs() - openingAt <= ANSWER_MS
    if not state then
        if isOpen() then window:close() end
    elseif isOpen() then window:refresh()
    elseif opening then show() end
    if state then openingAt = nil end
end)
ClientState.onRejected(function(data)
    if not data.base then return end
    openingAt = nil
    if isOpen() then
        window:setAsked(nil)
        window:updateButton()
    end
end)
Events.OnServerCommand.Add(function(module, command, args) -- the repair has no new state: the notice is its answer
    if module == Net.MODULE and command == "notify" and args.kind == "suit_repaired" and window then
        window:setAsked(nil)
        if isOpen() then window:countCores() end
    end
end)
Events.OnResolutionChange.Add(function() if isOpen() then window:refresh() end end)
Events.OnPlayerDeath.Add(function(player) if player == getPlayer() and isOpen() then window:close() end end)

return BaseTableUI
