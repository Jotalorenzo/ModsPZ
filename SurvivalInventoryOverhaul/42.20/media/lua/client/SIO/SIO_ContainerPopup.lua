require("ISUI/ISCollapsableWindow")

local SIO = require("SIO/SIO_Core")
local GridPanel = require("SIO/SIO_GridPanel")

local Popup = ISCollapsableWindow:derive("SIOContainerPopup")
Popup.instances = Popup.instances or {}

function Popup:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.fakePane = {
        inventory = self.inventory,
        parent = self,
    }
    self.gridPanel = GridPanel:new(0, self:titleBarHeight(), self.width, self.height - self:titleBarHeight(), self.fakePane, self.playerNum)
    self.gridPanel:initialise()
    self.gridPanel:instantiate()
    self.gridPanel:setContainer(self.inventory)
    self.gridPanel.dirty = true
    self:addChild(self.gridPanel)
end

function Popup:onResize()
    ISCollapsableWindow.onResize(self)
    if self.gridPanel then
        local titleHeight = self:titleBarHeight()
        self.gridPanel:setWidth(self.width)
        self.gridPanel:setHeight(math.max(80, self.height - titleHeight))
        self.gridPanel.dirty = true
        self.gridPanel.contentPixelHeight = nil
    end
end

function Popup:close()
    if self.gridPanel then
        self.gridPanel:showTooltip(nil)
        for index = #SIO.panels, 1, -1 do
            if SIO.panels[index] == self.gridPanel then table.remove(SIO.panels, index) end
        end
    end
    self:setVisible(false)
    self:removeFromUIManager()
    Popup.instances[self.item] = nil
end

function Popup:new(x, y, item, inventoryPane, playerNum)
    local object = ISCollapsableWindow:new(x, y, 390, 390)
    setmetatable(object, self)
    self.__index = self
    object.item = item
    object.inventory = item:getInventory()
    object.inventoryPane = inventoryPane
    object.playerNum = playerNum or 0
    object.title = tostring(item:getDisplayName())
    object:setResizable(true)
    return object
end

function Popup.open(item, inventoryPane, playerNum)
    if not item or not item.IsInventoryContainer or not item:IsInventoryContainer() then return nil end
    local existing = Popup.instances[item]
    if existing then
        existing:setVisible(true)
        existing:addToUIManager()
        existing:bringToTop()
        return existing
    end
    local screenWidth, screenHeight = getCore():getScreenWidth(), getCore():getScreenHeight()
    local x = math.max(20, math.floor((screenWidth - 390) / 2))
    local y = math.max(20, math.floor((screenHeight - 390) / 2))
    local window = Popup:new(x, y, item, inventoryPane, playerNum)
    window:initialise()
    window:addToUIManager()
    Popup.instances[item] = window
    return window
end

return Popup
