-- The window of the personal tree: opened with a key (options of the game, Mods page) or from the character panel. It shows what
-- the server sent (ClientState) and sends buyPerk; the texts and the measures are in PlayerTreeView.lua.
-- The options of the mod are created here: PZAPI.ModOptions:getOptions("PlagueGenetics").
if isServer() then return end

require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISCollapsableWindow"
require "XpSystem/ISUI/ISCharacterScreen"
local Catalog = require "PlagueGenetics/Catalog"
local ClientState = require "PlagueGenetics/ClientState"
local Config = require "PlagueGenetics/Config"
local Net = require "PlagueGenetics/Net"
local Style = require "PlagueGenetics/Style"
local View = require "PlagueGenetics/PlayerTreeView"

local PlayerTreeUI = {}

local ANSWER_MS = 5000 -- without an answer, the purchase can be asked for again
local WHEEL = 40       -- pixels per step
local colors = Style.colors

-- ---- The nodes ----

local Grid = ISPanel:derive("PlagueGeneticsTreeGrid")

local LOOKS = {
    owned = { back = colors.owned, border = colors.green, title = colors.ownedText, line = colors.green },
    available = { back = colors.box, border = colors.boxBorder, title = colors.text, line = colors.amber },
    locked = { back = colors.locked, title = colors.muted, line = colors.muted }, -- dashed
}

function Grid:prerender()
    local window = self.parent
    if window.isCollapsed then return end
    local layout, scroll, small = window.layout, window.scroll, Style.lineHeight(UIFont.Small)
    local over = not window.picker and self:isMouseOver() and View.nodeAt(layout, self:getMouseX(), self:getMouseY(), scroll)
    if window.maxScroll > 0 then self:setStencilRect(0, 0, self.width, self.height) end
    for _, node in ipairs(layout.nodes) do
        local x, y, w, h, look = node.x, node.y - scroll, node.w, node.h, LOOKS[node.look]
        if y + h > 0 and y < self.height then
            Style.fill(self, x, y, w, h, look.back)
            if node.id == window.selected then Style.border(self, x, y, w, h, colors.amber, 2)
            elseif node == over then Style.border(self, x, y, w, h, colors.hover)
            elseif look.border then Style.border(self, x, y, w, h, look.border)
            else Style.dashedBorder(self, x, y, w, h, colors.lockedBorder) end
            local top = y + math.floor((h - (#node.title + 1) * small) / 2)
            local below = Style.lines(self, node.title, x, top, look.title, UIFont.Small, w)
            Style.lines(self, { node.line }, x, below, look.line, UIFont.Small, w)
        end
    end
    if window.maxScroll > 0 then
        self:clearStencilRect()
        self:repaintStencilRect(0, 0, self.width, self.height) -- without it nothing drawn later over the grid is seen (the Picker)
    end
end

function Grid:onMouseDown(x, y)
    local window = self.parent
    window:bringToTop()
    if window.picker or window.isCollapsed then return true end
    local node = View.nodeAt(window.layout, x, y, window.scroll)
    if node then window:select(node.id) end
    return true
end

function Grid:onMouseWheel(steps)
    self.parent:scrollTo(self.parent.scroll + steps * WHEEL)
    return true
end

-- ---- The weapon category ----

local Picker = ISPanel:derive("PlagueGeneticsCategoryPicker")

function Picker:prerender()
    if self.parent.isCollapsed then return end
    Style.fill(self, 0, 0, self.width, self.height, colors.panel)
    Style.border(self, 0, 0, self.width, self.height, colors.amber, 2)
    Style.lines(self, self.question, 0, 10, colors.text, UIFont.Small, self.width)
end

function Picker:onMouseDown() return true end -- what is behind does not notice

function Picker:centre()
    local window = self.parent
    self:setX(math.floor((window.width - self.width) / 2))
    self:setY(math.max(window:titleBarHeight(), math.floor((window.height - self.height) / 2)))
end

-- options: list of {text, run}; the last one is to give up.
function Picker:make(window, question, options)
    local line, width = Style.lineHeight(UIFont.Small), 0
    for _, option in ipairs(options) do width = math.max(width, Style.width(UIFont.Small, option.text) + 10) end
    width = math.min(width * 2, window.width - 40)
    local lines = Style.wrap(UIFont.Small, question, width)
    local top, step = 10 + (#lines + 1) * line, line + 12
    local picker = Picker:new(0, 0, width + 20, top + #options * step + 6)
    picker.question = lines
    picker:initialise()
    window:addChild(picker)
    picker:centre()
    for i, option in ipairs(options) do
        local button = ISButton:new(10, top + (i - 1) * step, width, line + 8, option.text, window, option.run)
        button:initialise()
        Style.button(button, true, i < #options)
        picker:addChild(button)
    end
    return picker
end

-- ---- The window ----

local Window = ISCollapsableWindow:derive("PlagueGeneticsTreeWindow")

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.grid = Grid:new(0, 0, 10, 10)
    self.grid:initialise()
    self:addChild(self.grid)
    self.buyButton = ISButton:new(0, 0, 10, 10, "", self, Window.onBuy)
    self.buyButton:initialise()
    self:addChild(self.buyButton)
    self:refresh()
end

-- After a new state, with another resolution and each time it opens.
function Window:refresh()
    local state, core = ClientState.get(), getCore()
    if state and self.lifeId ~= state.lifeId then self.lifeId, self.selected, self.askedAt = state.lifeId, nil, nil end -- another character
    if state and state.perks[self.asked] then self.asked, self.askedAt = nil, nil end -- any other state is not the answer
    self.layout = View.layout(state, Config.get(), core:getScreenWidth(), core:getScreenHeight(), self:titleBarHeight())
    Style.place(self, { x = self.x, y = self.y, w = self.layout.width, h = self.layout.height }) -- the game keeps it on the screen
    Style.place(self.grid, self.layout.grid)
    Style.place(self.buyButton, self.layout.buy)
    self.maxScroll = View.maxScroll(self.layout)
    self:scrollTo(self.scroll)
    self:show(self.selected)
    -- A new state leaves the question open while the perk can still be bought.
    if self.picker and not (self.detail and self.detail.canBuy and self.detail.needsCategory) then self:closePicker() end
    if self.picker then self.picker:centre() end
end

function Window:scrollTo(y) self.scroll = math.max(0, math.min(self.maxScroll, y)) end

-- perkId: nil for none.
function Window:select(perkId)
    self:closePicker()
    self:show(perkId)
end

function Window:show(perkId)
    self.selected = perkId
    self.detail = perkId and View.detail(ClientState.get(), Config.get(), perkId)
    self.detailLines = self.detail and View.detailLines(self.detail, self.layout.detail.textW)
    self:updateButton()
end

function Window:updateButton()
    local detail = self.detail
    self.buyButton:setVisible(detail ~= nil and not detail.owned)
    if not detail then return end
    self.buyButton.title = getText("IGUI_PG_tree_buy", detail.cost)
    Style.button(self.buyButton, detail.canBuy and not self.askedAt, true)
end

function Window:update()
    ISCollapsableWindow.update(self)
    if self.askedAt and getTimestampMs() - self.askedAt > ANSWER_MS then
        self.askedAt = nil
        self:updateButton()
    end
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local layout, font = self.layout, UIFont.Small
    Style.lines(self, layout.hint.lines, layout.hint.x, layout.hint.y, colors.muted, font)
    Style.lines(self, { layout.points }, layout.pointsX, layout.hint.y, colors.amber, font)
    for _, branch in ipairs(layout.branches) do
        local below = Style.lines(self, { branch.text }, branch.x, branch.y, colors.text, font, branch.w)
        Style.fill(self, branch.x, below + 2, branch.w, 1, colors.border)
    end
    local grid, at = layout.grid, layout.detail
    if self.maxScroll > 0 then -- a bar in the margin
        local length = math.floor(grid.h * grid.h / layout.gridHeight)
        Style.fill(self, grid.x + grid.w + 3, grid.y + math.floor((grid.h - length) * self.scroll / self.maxScroll), 4, length, colors.hover)
    end
    Style.fill(self, at.x, at.y - 8, grid.w, 1, colors.border)
    local lines = self.detailLines
    if not lines then
        Style.lines(self, Style.wrap(font, getText("IGUI_PG_tree_select"), at.textW), at.x, at.y, colors.muted, font)
        return
    end
    local y = Style.lines(self, lines.title, at.x, at.y, colors.text, UIFont.Medium)
    y = Style.lines(self, lines.text, at.x, y, colors.text, font)
    Style.lines(self, lines.note, at.x, y, self.detail.owned and colors.green or colors.amber, font)
end

function Window:onBuy()
    if not self.detail.needsCategory then return self:buy(nil) end
    local options = {}
    for i, category in ipairs(Catalog.weaponCategories) do
        options[i] = { text = getText("IGUI_PG_weapon_" .. category.id), run = function()
            self:closePicker()
            self:buy(category.id)
        end }
    end
    options[#options + 1] = { text = getText("IGUI_PG_tree_cancel"), run = Window.closePicker }
    self:closePicker()
    self.picker = Picker:make(self, getText("IGUI_PG_tree_choose"), options)
end

function Window:closePicker()
    if not self.picker then return end
    self:removeChild(self.picker)
    self.picker = nil
end

function Window:buy(category)
    sendClientCommand(getPlayer(), Net.MODULE, "buyPerk", { perkId = self.selected, category = category, lifeId = self.lifeId })
    self.asked, self.askedAt = self.selected, getTimestampMs()
    self:updateButton()
end

function Window:close()
    self:closePicker()
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE end

function Window:onKeyRelease(key)
    if key ~= Keyboard.KEY_ESCAPE then return end
    if self.picker then self:closePicker() else self:close() end
end

-- ---- Opening it ----

local window = nil

-- The window, or nil if it has never been opened.
function PlayerTreeUI.window() return window end

local function isOpen() return window ~= nil and window:getIsVisible() end

local function newWindow()
    local w = Style.window(Window:new(0, 0, 200, 200), getText("IGUI_PG_tree_title")) -- refresh gives the real size
    w.scroll = 0
    return w
end

function PlayerTreeUI.toggle()
    if isOpen() then return window:close() end
    local player = getPlayer()
    if not player or player:isDead() then return end
    if not ClientState.get() then ClientState.request() end
    local first = window == nil
    window = window or newWindow()
    window:addToUIManager() -- the first time it creates the children, and with them its size
    window:setVisible(true)
    if first then window:centerOnScreen(0) else window:refresh() end
    window:bringToTop()
end

local function refreshIfOpen() if isOpen() then window:refresh() end end
ClientState.onChanged(refreshIfOpen)
ClientState.onRejected(function(data)
    if not window or data.base or data.lab or (data.perkId and data.perkId ~= window.asked) then return end
    window.asked, window.askedAt = nil, nil
    if isOpen() then window:updateButton() end
end)
Events.OnResolutionChange.Add(refreshIfOpen)
Events.OnPlayerDeath.Add(function(player) if player == getPlayer() and isOpen() then window:close() end end)

-- The game saves the key and shows it in its options; it passes the names through getText.
-- The comma: no letter is free, and it is next to the M of the map on English and Spanish keyboards.
local options = PZAPI.ModOptions:create("PlagueGenetics", "IGUI_PG_options")
local key = options:addKeyBind("tree", "IGUI_PG_options_tree_key", Keyboard.KEY_COMMA, "IGUI_PG_options_tree_key_tip")
-- Read by AreaFX.lua through PZAPI.ModOptions:getOptions("PlagueGenetics"):getOption("areaBorder"): one page for the whole mod.
options:addTickBox("areaBorder", "IGUI_PG_options_area", true, "IGUI_PG_options_area_tip")

Events.OnKeyPressed.Add(function(pressed)
    if pressed ~= 0 and pressed == key:getValue() and getGameSpeed() ~= 0 then PlayerTreeUI.toggle() end
end)

-- ---- The button of the character panel ----

-- One more button to the right of the last one of the vanilla screen ("Literature"): no tab is added and nothing of it moves.
local create, render = ISCharacterScreen.create, ISCharacterScreen.render

function ISCharacterScreen:create()
    create(self)
    if self.playerNum ~= 0 or not self.literatureButton then return end
    local button = ISButton:new(0, 0, 10, self.literatureButton.height, getText("IGUI_PG_tree_button"), self, PlayerTreeUI.toggle)
    button:initialise()
    button:instantiate()
    button.background = false
    self:addChild(button)
    self.plagueGeneticsButton = button
end

function ISCharacterScreen:render()
    render(self)
    local button = self.plagueGeneticsButton
    if not button then return end
    button:setX(self.literatureButton:getRight() + 10)
    button:setY(self.literatureButton.y)
    if button:getRight() + 11 > self.width then self:setWidthAndParentWidth(button:getRight() + 11) end
end

return PlayerTreeUI
