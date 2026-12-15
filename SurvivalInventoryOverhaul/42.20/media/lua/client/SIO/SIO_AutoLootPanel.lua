require("ISUI/ISPanel")
require("ISUI/ISButton")
require("ISUI/ISTextBox")

local SIO = require("SIO/SIO_Core")
local AutoLoot = require("SIO/SIO_AutoLoot")
local AutoLootPanel = ISPanel:derive("SIOAutoLootPanel")
local instances = {}

function AutoLootPanel:initialise() ISPanel.initialise(self) end

function AutoLootPanel:createChildren()
    self.closeButton = ISButton:new(self.width - 29, 6, 22, 20, "X", self, function(target) target:setVisible(false) end)
    self.closeButton:initialise(); self:addChild(self.closeButton)
    self.newButton = ISButton:new(10, self.height - 34, 120, 24, SIO.getText("UI_SIO_AutoLootNewList", "+ New List"), self, AutoLootPanel.promptNewList)
    self.newButton:initialise(); self:addChild(self.newButton)
end

function AutoLootPanel:promptNewList()
    local modal = ISTextBox:new(self.x + 30, self.y + 80, 280, 120,
        SIO.getText("UI_SIO_AutoLootNewListPrompt", "New auto-loot list name"),
        SIO.getText("UI_SIO_AutoLootDefaultListName", "My Auto Loot"), self, AutoLootPanel.onListName, self.playerNum)
    modal:initialise(); modal:addToUIManager(); modal.entry:focus()
end

function AutoLootPanel:onListName(button)
    if button.internal == "OK" and button.parent and button.parent.entry then
        local name = button.parent.entry:getText()
        if name and name ~= "" then AutoLoot.createList(self.playerNum, name) end
    end
end

function AutoLootPanel.promptKeyword(playerNum, listId, suggested)
    local callbackTarget = { playerNum = playerNum, listId = listId }
    local modal = ISTextBox:new((getCore():getScreenWidth() - 300) / 2, 120, 300, 140,
        SIO.getText("UI_SIO_AutoLootKeywordPrompt", "Auto-loot items whose name contains"), suggested or "", callbackTarget,
        function(target, button)
            if button.internal == "OK" and button.parent and button.parent.entry then
                AutoLoot.addKeyword(target.playerNum, target.listId, button.parent.entry:getText())
            end
        end, playerNum)
    modal:initialise(); modal:addToUIManager(); modal.entry:focus()
end

function AutoLootPanel:rowAt(y)
    if y >= 67 and y < 67 + #AutoLoot.PRESETS * 25 then
        local row = math.floor((y - 67) / 25) + 1
        return "preset", AutoLoot.PRESETS[row].id
    end
    local data = AutoLoot.getData(self.playerNum)
    local listStart = 67 + #AutoLoot.PRESETS * 25 + 24
    local index = math.floor((y - listStart) / 25) + 1
    if data and data.lists[index] then return "list", data.lists[index] end
    return nil
end

function AutoLootPanel:onMouseDown(x, y)
    local data = AutoLoot.getData(self.playerNum)
    if not data then return true end
    if y >= 38 and y < 63 then data.enabled = not data.enabled; return true end
    local kind, value = self:rowAt(y)
    if kind == "preset" then data.presets[value] = not data.presets[value] or nil
    elseif kind == "list" then value.enabled = value.enabled == false end
    return true
end

local function check(panel, y, enabled, label)
    panel:drawRect(12, y + 3, 15, 15, 0.95, 0.08, 0.09, 0.10)
    panel:drawRectBorder(12, y + 3, 15, 15, 0.90, 0.73, 0.43, 0.14)
    if enabled then panel:drawText("X", 14, y, 0.35, 0.92, 0.48, 1, UIFont.Small) end
    panel:drawText(label, 36, y + 1, 0.88, 0.90, 0.92, 1, UIFont.Small)
end

function AutoLootPanel:prerender()
    ISPanel.prerender(self)
    self:drawRect(0, 0, self.width, self.height, 0.98, 0.025, 0.03, 0.035)
    self:drawRectBorder(0, 0, self.width, self.height, 0.92, 0.73, 0.43, 0.14)
    self:drawText(SIO.getText("UI_SIO_AutoLootTitle", "AUTO LOOT"), 11, 8, 0.96, 0.96, 0.96, 1, UIFont.Medium)
    local data = AutoLoot.getData(self.playerNum)
    if not data then return end
    check(self, 40, data.enabled, SIO.getText("UI_SIO_AutoLootEnabled", "Enabled"))
    local y = 67
    for _, preset in ipairs(AutoLoot.PRESETS) do
        check(self, y, data.presets[preset.id] == true, SIO.getText(preset.nameKey, preset.name)); y = y + 25
    end
    self:drawText(SIO.getText("UI_SIO_AutoLootCustomLists", "CUSTOM LISTS"), 11, y + 2, 0.74, 0.76, 0.78, 1, UIFont.Small); y = y + 24
    for _, list in ipairs(data.lists) do
        local count = #(list.keywords or {}); for _ in pairs(list.types or {}) do count = count + 1 end
        check(self, y, list.enabled ~= false, list.name .. " (" .. count .. ")"); y = y + 25
    end
end

function AutoLootPanel:new(playerNum)
    local width, height = 310, 400
    local object = ISPanel:new(math.max(8, getCore():getScreenWidth() - width - 24), 90, width, height)
    setmetatable(object, self); self.__index = self
    object.playerNum = playerNum or 0; object.moveWithMouse = true
    return object
end

function AutoLootPanel.toggle(playerNum, anchor)
    local panel = instances[playerNum or 0]
    if not panel then
        panel = AutoLootPanel:new(playerNum); panel:initialise(); panel:instantiate(); panel:addToUIManager()
        instances[playerNum or 0] = panel
    else panel:setVisible(not panel:getIsVisible()) end
    if anchor and panel:getIsVisible() then panel:setX(math.max(4, anchor:getAbsoluteX() - panel.width - 6)); panel:setY(anchor:getAbsoluteY()) end
    panel:bringToTop()
    return panel
end

return AutoLootPanel
