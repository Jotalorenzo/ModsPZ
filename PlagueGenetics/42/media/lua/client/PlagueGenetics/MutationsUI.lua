-- The window "Your mutations": what this body carries, what each thing does and how the last injection went. It opens by itself
-- after an injection and from a button of the character panel, next to the one of the tree. It only shows what the server sent.
if isServer() then return end

require "ISUI/ISButton"
require "ISUI/ISCollapsableWindow"
require "XpSystem/ISUI/ISCharacterScreen"
require "PlagueGenetics/PlayerTreeUI" -- its button goes first
local Catalog = require "PlagueGenetics/Catalog"
local ClientState = require "PlagueGenetics/ClientState"
local Config = require "PlagueGenetics/Config"
local Mutations = require "PlagueGenetics/core/Mutations"
local Notifications = require "PlagueGenetics/Notifications"
local Style = require "PlagueGenetics/Style"

local MutationsUI = {}

local PAD, GAP, MARGIN, WHEEL = 10, 8, 40, 40
local FONT, colors = UIFont.Small, Style.colors

local function nameOf(id) return getText("IGUI_PG_" .. id) end

local function describe(key, effects, cfg)
    local args = Catalog.textArgs(effects, cfg)
    return getText("IGUI_PG_" .. key, args[1], args[2], args[3])
end

local function countText() return getText("IGUI_PG_lab_count", Mutations.count(ClientState.get().mutations), Config.get().maxMutations) end

-- What it says and where. result: list of {text, color} about the last injection, or nil. Returns {width, height, contentHeight,
-- lines = {{text, x, y, color}}}; if contentHeight is more than height, it scrolls.
function MutationsUI.layout(state, cfg, result, screenW, screenH, titleBar)
    local line = Style.lineHeight(FONT)
    local width = math.min(line * 30, screenW - MARGIN)
    local lines, y = {}, titleBar + PAD
    local function write(text, color, indent, gap)
        for _, part in ipairs(Style.wrap(FONT, text, width - 2 * PAD - indent)) do
            lines[#lines + 1] = { text = part, x = PAD + indent, y = y, color = color }
            y = y + line
        end
        y = y + (gap or 0)
    end
    for i, part in ipairs(result or {}) do write(part.text, part.color, 0, i == #result and 2 * GAP or 0) end

    write(getText("IGUI_PG_lab_count", Mutations.count(state.mutations), cfg.maxMutations), "amber", 0, GAP)
    local any = false
    for _, mutation in ipairs(Catalog.mutations) do
        if state.mutations[mutation.id] then
            any = true
            write(nameOf(mutation.id), "text", 0)
            write("+ " .. describe(mutation.id .. "_gain", mutation.gain, cfg), "gain", PAD)
            write("- " .. describe(mutation.id .. "_loss", mutation.loss, cfg), "red", PAD, GAP)
        end
    end
    if not any then write(getText("IGUI_PG_body_empty"), "muted", 0, GAP) end

    write(getText("IGUI_PG_lab_body"), "amber", 0)
    any = false
    for _, rejection in ipairs(Catalog.rejectionEffects) do
        if state.rejectionEffects[rejection.id] then
            any = true
            write(nameOf(rejection.id) .. ": " .. describe(rejection.id .. "_desc", rejection.effects, cfg), "red", PAD)
        end
    end
    if state.sickHours then
        any = true
        write(getText("IGUI_PG_lab_sick", state.sickHours) .. " " .. describe("sickness_desc", Catalog.sickness.effects, cfg), "red", PAD)
    end
    if not any then write(getText("IGUI_PG_lab_body_none"), "muted", PAD) end
    return { width = width, height = math.min(y + PAD, screenH - MARGIN), contentHeight = y + PAD, lines = lines }
end

-- ---- The window ----

local Window = ISCollapsableWindow:derive("PlagueGeneticsMutationsWindow")

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:refresh()
end

function Window:refresh()
    local core = getCore()
    self.layout = MutationsUI.layout(ClientState.get(), Config.get(), self.result, core:getScreenWidth(), core:getScreenHeight(), self:titleBarHeight())
    Style.place(self, { x = self.x, y = self.y, w = self.layout.width, h = self.layout.height }) -- the game keeps it on the screen
    self:scrollTo(self.scroll)
end

function Window:scrollTo(y) self.scroll = math.max(0, math.min(self.layout.contentHeight - self.layout.height, y)) end

function Window:onMouseWheel(steps)
    self:scrollTo(self.scroll + steps * WHEEL)
    return true
end

function Window:update()
    ISCollapsableWindow.update(self)
    if not ClientState.get() then self:close() end
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local top, bottom = self:titleBarHeight(), self.layout.height - Style.lineHeight(FONT)
    for _, line in ipairs(self.layout.lines) do
        local y = line.y - self.scroll
        if y >= top and y <= bottom then Style.lines(self, { line.text }, line.x, y, colors[line.color], FONT) end
    end
end

function Window:close()
    self.result = nil
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE end
function Window:onKeyRelease(key) if key == Keyboard.KEY_ESCAPE then self:close() end end

-- ---- Opening it ----

local window = nil

-- The window, or nil if it has never been opened.
function MutationsUI.window() return window end

local function isOpen() return window ~= nil and window:getIsVisible() end

local function open(result)
    local player = getPlayer()
    if not player or player:isDead() then return end
    if not ClientState.get() then return ClientState.request() end
    local first = window == nil
    window = window or Style.window(Window:new(0, 0, 200, 200), getText("IGUI_PG_body_title")) -- refresh gives the real size
    window.result, window.scroll = result, 0
    window:addToUIManager() -- the first time it creates the children, and with them its size
    window:setVisible(true)
    if first then window:centerOnScreen(0) else window:refresh() end
    window:bringToTop()
end

function MutationsUI.toggle()
    if isOpen() then return window:close() end
    open(nil)
end

-- ---- How the injection went ----

local KEPT = { has_it = true, max = true, range = true } -- refusals of an injection; nothing was spent

Notifications.watch(function(kind, data)
    if kind == "mutation" then
        open { { text = getText("IGUI_PG_body_done", nameOf(data.mutId)), color = "gain" } }
    elseif kind == "rejection" and isOpen() and window.result then -- it comes right after "mutation"
        window.result[#window.result + 1] = { text = data.outcome == "permanent" and getText("IGUI_PG_notify_rejection_permanent", nameOf(data.effectId))
            or getText("IGUI_PG_notify_rejection_sickness"), color = "red" }
        window:refresh()
    elseif kind == "rejected" and data.lab and KEPT[data.reason] then
        open { { text = getText("IGUI_PG_body_failed", Notifications.reason(data.reason, "lab")), color = "red" } }
    end
end)

ClientState.onChanged(function() if isOpen() then window:refresh() end end)
Events.OnResolutionChange.Add(function() if isOpen() then window:refresh() end end)
Events.OnPlayerDeath.Add(function(player) if player == getPlayer() and isOpen() then window:close() end end)

-- ---- The button of the character panel ----

local create, render = ISCharacterScreen.create, ISCharacterScreen.render

function ISCharacterScreen:create()
    create(self)
    if not self.plagueGeneticsButton then return end
    local button = ISButton:new(0, 0, 10, self.plagueGeneticsButton.height, getText("IGUI_PG_body_button"), self, MutationsUI.toggle)
    button:initialise()
    button:instantiate()
    button.background = false
    self:addChild(button)
    self.plagueMutationsButton = button
end

function ISCharacterScreen:render()
    render(self)
    local button, before = self.plagueMutationsButton, self.plagueGeneticsButton
    if not button then return end
    local title = ClientState.get() and countText() or getText("IGUI_PG_body_button")
    if button.title ~= title then
        button.title = title
        button:setWidth(Style.width(FONT, title) + 10)
    end
    button:setX(before:getRight() + 10)
    button:setY(before.y)
    if button:getRight() + 11 > self.width then self:setWidthAndParentWidth(button:getRight() + 11) end
end

return MutationsUI
