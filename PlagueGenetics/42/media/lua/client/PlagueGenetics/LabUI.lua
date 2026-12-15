-- The window of the mutations, opened from a laboratory station of PlagueHearts. It shows what the server sent (ClientState) and
-- what the player carries, and queues the timed action that makes an injection; the server decides when it ends.
-- The texts and the measures are in LabView.lua. It closes when the player walks away or dies, and when the station is gone.
if isServer() then return end

require "ISUI/ISButton"
require "ISUI/ISCollapsableWindow"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/ISPlagueGeneticsSynthesize"
local Catalog = require "PlagueGenetics/Catalog"
local ClientState = require "PlagueGenetics/ClientState"
local Config = require "PlagueGenetics/Config"
local LabItems = require "PlagueGenetics/LabItems"
local Style = require "PlagueGenetics/Style"
local View = require "PlagueGenetics/LabView"

local LabUI = {}

local CHECK_MS = 500 -- how often it looks at the player, what he carries and the station
local ACTION = "ISPlagueGeneticsSynthesize"
local colors, FONT = Style.colors, UIFont.Small

-- The station on that square, or nil.
function LabUI.stationOn(square)
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        if objects:get(i):getName() == LabItems.STATION then return objects:get(i) end
    end
    return nil
end

local Window = ISCollapsableWindow:derive("PlagueGeneticsLabWindow")

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.makeButton = ISButton:new(0, 0, 10, 10, "", self, Window.onMake)
    self.makeButton:initialise()
    self:addChild(self.makeButton)
    self:refresh()
end

-- After a new state, with another resolution, another mutation chosen and when what he carries changes.
function Window:refresh()
    local core = getCore()
    self.carried = LabItems.carried(getPlayer():getInventory())
    self.layout = View.layout(ClientState.get(), Config.get(), self.selected, self.carried, core:getScreenWidth(), core:getScreenHeight(),
        self:titleBarHeight())
    Style.place(self, { x = self.x, y = self.y, w = self.layout.width, h = self.layout.height }) -- the game keeps it on the screen
    Style.place(self.makeButton, self.layout.make)
    self:updateButton()
end

function Window:updateButton()
    self.working = ISTimedActionQueue.hasActionType(getPlayer(), ACTION)
    self.makeButton.title = getText(self.working and "IGUI_PG_lab_working" or "IGUI_PG_lab_make")
    Style.button(self.makeButton, self.layout.canMake and not self.working, true)
end

function Window:select(mutId)
    self.selected = mutId
    self:refresh()
end

function Window:onMake()
    local player, station = getPlayer(), LabUI.stationOn(self.square)
    if not station or not self.layout.canMake or ISTimedActionQueue.hasActionType(player, ACTION) then return end
    if not luautils.walkAdj(player, self.square, true) then return end
    local action = ISPlagueGeneticsSynthesize:new(player, self.selected)
    action.station = station
    ISTimedActionQueue.add(action)
    self:updateButton()
end

function Window:canStay(player)
    local range, square = Config.get().labRange + 1, self.square -- one more: the server measures it by itself
    return not player:isDead() and math.floor(player:getZ()) == square:getZ()
        and math.abs(player:getX() - 0.5 - square:getX()) <= range and math.abs(player:getY() - 0.5 - square:getY()) <= range
        and LabUI.stationOn(square) ~= nil
end

function Window:update()
    ISCollapsableWindow.update(self)
    if not ClientState.get() then return self:close() end
    local now = getTimestampMs()
    if self.checkedAt and now >= self.checkedAt and now - self.checkedAt < CHECK_MS then return end
    self.checkedAt = now
    local player = getPlayer()
    if not self:canStay(player) then return self:close() end
    for key, count in pairs(LabItems.carried(player:getInventory())) do
        if count ~= self.carried[key] then return self:refresh() end
    end
    if self.working ~= ISTimedActionQueue.hasActionType(player, ACTION) then self:updateButton() end
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local layout, detail = self.layout, self.layout.detail
    local over = self:isMouseOver() and View.rowAt(layout, self:getMouseX(), self:getMouseY())
    Style.lines(self, { layout.count.text }, layout.count.x, layout.count.y, colors.amber, FONT)
    for _, row in ipairs(layout.rows) do
        Style.fill(self, row.x, row.y, row.w, row.h, row.active and colors.owned or colors.locked)
        if row.id == self.selected then Style.border(self, row.x, row.y, row.w, row.h, colors.amber, 2)
        elseif row == over then Style.border(self, row.x, row.y, row.w, row.h, colors.hover)
        elseif row.active then Style.border(self, row.x, row.y, row.w, row.h, colors.green)
        else Style.dashedBorder(self, row.x, row.y, row.w, row.h, colors.lockedBorder) end
        Style.lines(self, row.lines, row.x, row.y + 4, row.active and colors.ownedText or colors.text, FONT, row.w)
    end
    Style.fill(self, detail.x, detail.y, detail.w, detail.h, colors.locked)
    Style.border(self, detail.x, detail.y, detail.w, detail.h, colors.border)
    for _, text in ipairs(layout.texts) do Style.lines(self, text.lines, text.x, text.y, colors[text.color], FONT) end
end

function Window:onMouseDown(x, y)
    local row = not self.isCollapsed and View.rowAt(self.layout, x, y)
    if not row then return ISCollapsableWindow.onMouseDown(self, x, y) end
    self:bringToTop()
    self:select(row.id)
    return true
end

function Window:close()
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE end
function Window:onKeyRelease(key) if key == Keyboard.KEY_ESCAPE then self:close() end end

-- ---- Opening it ----

local window = nil

-- The window, or nil if it has never been opened.
function LabUI.window() return window end

local function isOpen() return window ~= nil and window:getIsVisible() end

-- Before the first state of the server there is nothing to show: it is asked for again.
function LabUI.open(square)
    if not ClientState.get() then return ClientState.request() end
    local first = window == nil
    window = window or Style.window(Window:new(0, 0, 200, 200), getText("IGUI_PG_lab_title")) -- refresh gives the real size
    window.square, window.selected = square, window.selected or Catalog.mutations[1].id
    window:addToUIManager() -- the first time it creates the children, and with them its size
    window:setVisible(true)
    if first then window:centerOnScreen(0) else window:refresh() end
    window:bringToTop()
end

ClientState.onChanged(function() if isOpen() then window:refresh() end end)
Events.OnResolutionChange.Add(function() if isOpen() then window:refresh() end end)
Events.OnPlayerDeath.Add(function(player) if player == getPlayer() and isOpen() then window:close() end end)

return LabUI
