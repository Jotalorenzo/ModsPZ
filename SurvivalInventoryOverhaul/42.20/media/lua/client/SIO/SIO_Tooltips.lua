require("ISUI/ISToolTipInv")

local SIO = require("SIO/SIO_Core")
local Capacity = require("SIO/SIO_Capacity")
local Compatibility = require("SIO/SIO_Compatibility")
local Hooks = require("SIO/SIO_HookManager")

local hardConflicts = Compatibility.getConflicts()
if #hardConflicts > 0 then return true end

local function statLines(item, player)
    if not item then return {} end
    local rule = Capacity.getEquipmentRule(item, player)
    if rule.bonusTiles and rule.bonusTiles > 0 then
        local label = rule.source == "pockets"
            and SIO.getText("UI_SIO_PocketBulkWhenWorn", "Pocket bulk when worn")
            or SIO.getText("UI_SIO_StorageBulkWhenEquipped", "Storage bulk when equipped")
        return { string.format("%s: +%d", label, rule.bonusTiles) }
    end
    return {}
end

Hooks.install(ISToolTipInv, "render", "inventory-tooltip-render", function(nextFunction)
    return function(self, ...)
        if ISContextMenu.instance and ISContextMenu.instance.visibleCheck then return end
        local item = self.item
        if not item then return end

        local player = getPlayer and getPlayer() or nil
        if self.contextMenu and self.contextMenu.player ~= nil and getSpecificPlayer then
            player = getSpecificPlayer(self.contextMenu.player) or player
        end
        local lines = statLines(item, player)
        if #lines == 0 then return nextFunction(self, ...) end
        local mx, my = getMouseX() + 24, getMouseY() + 24
        if not self.followMouse then
            mx, my = self:getX(), self:getY()
            if self.anchorBottomLeft then mx, my = self.anchorBottomLeft.x, self.anchorBottomLeft.y end
        end

        self.tooltip:setX(mx)
        self.tooltip:setY(my)
        self.tooltip:setWidth(50)
        self.tooltip:setMeasureOnly(true)
        item:DoTooltip(self.tooltip)
        self.tooltip:setMeasureOnly(false)

        local font = UIFont.Small
        local fontHeight = getTextManager():getFontHeight(font)
        local lineHeight = fontHeight + 3
        local extraHeight = #lines > 0 and (#lines * lineHeight + 11) or 0
        local vanillaWidth = self.tooltip:getWidth()
        local vanillaHeight = self.tooltip:getHeight()
        local textWidth = 0
        for _, line in ipairs(lines) do textWidth = math.max(textWidth, getTextManager():MeasureStringX(font, line)) end
        local width = math.max(vanillaWidth, textWidth + 16)
        local height = vanillaHeight + extraHeight

        local core = getCore()
        local x = math.max(0, math.min(mx, core:getScreenWidth() - width - 1))
        local y
        if not self.followMouse and self.anchorBottomLeft then
            y = math.max(0, math.min(my - height, core:getScreenHeight() - height - 1))
        else
            y = math.max(0, math.min(my, core:getScreenHeight() - height - 1))
        end
        self.tooltip:setX(x)
        self.tooltip:setY(y)
        self:setX(x)
        self:setY(y)
        self:setWidth(width)
        self:setHeight(height)

        if self.contextMenu and self.contextMenu.joyfocus then
            local playerNum = self.contextMenu.player
            self.tooltip:setX(getPlayerScreenLeft(playerNum) + 60)
            self.tooltip:setY(getPlayerScreenTop(playerNum) + 60)
            self:setX(self.tooltip:getX())
            self:setY(self.tooltip:getY())
        elseif self.contextMenu and self.contextMenu.currentOptionRect then
            self:adjustPositionToAvoidOverlap(self.contextMenu.currentOptionRect)
        elseif self.followMouse then
            self:adjustPositionToAvoidOverlap({ x = mx - 48, y = my - 48, width = 48, height = 48 })
        end

        self:drawRect(0, 0, width, height, 0.96, 0.035, 0.040, 0.045)
        self:drawRectBorder(0, 0, width, height, 0.92, 0.73, 0.43, 0.14)
        item:DoTooltip(self.tooltip)

        if #lines > 0 then
            local yText = vanillaHeight + 5
            self:drawRect(7, vanillaHeight + 1, width - 14, 1, 0.65, 0.25, 0.55, 0.30)
            for _, line in ipairs(lines) do
                self:drawText(line, 8, yText, 0.35, 0.92, 0.48, 1.0, font)
                yText = yText + lineHeight
            end
        end
    end
end)

return true
