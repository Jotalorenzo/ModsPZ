-- The answer to /ph list: stations and hearts, with a button that takes the admin to each one.
if isServer() then return end

local PlacesWindow = {}

local FONT = UIFont.Small
local PAD = 8
local TITLES = { labs = true, hearts = true }
local current = nil -- the open window, only one

function PlacesWindow.teleport(x, y, z)
    if isClient() then SendCommandToServer("/teleportto " .. x .. "," .. y .. "," .. z)
    else getPlayer():teleportTo(x, y, z) end
end

local function close()
    if not current then return end
    current:setVisible(false)
    current:removeFromUIManager()
    current = nil
end

local function textOf(row) return getText("IGUI_PH_list_" .. row[1], row[2], row[3], row[4], row[5]) end

-- Where the button of a row starts. It leaves room for the scroll bar.
local function buttonX(list) return list:getWidth() - list.buttonWidth - 20 end

local function drawRow(list, y, item)
    local row, height = item.item, item.height
    local textY = y + (height - list.letterHeight) / 2
    if TITLES[row[1]] then
        list:drawText(item.text, PAD, textY, 1, 0.75, 0.3, 1, FONT)
    else
        list:drawText(item.text, PAD * 2, textY, 1, 1, 1, 1, FONT)
    end
    if row.x then
        local x, label = buttonX(list), getText("IGUI_PH_list_go")
        local over = list.mouseoverselected == item.index and list:isMouseOver() and list:getMouseX() >= x
        list:drawRect(x, y + 2, list.buttonWidth, height - 4, 1, over and 0.35 or 0.2, over and 0.5 or 0.3, over and 0.35 or 0.2)
        list:drawRectBorder(x, y + 2, list.buttonWidth, height - 4, 1, 0.6, 0.6, 0.6)
        list:drawTextCentre(label, x + list.buttonWidth / 2, textY, 1, 1, 1, 1, FONT)
    end
    return y + height
end

local function clickRow(list, x, y)
    local item = list.items[list:rowAt(x, y)]
    local row = item and item.item
    local left = buttonX(list)
    if not row or not row.x or x < left or x > left + list.buttonWidth then return end
    close()
    PlacesWindow.teleport(row.x, row.y, row.z)
end

-- rows: list of {key, values...}, also with x, y, z where there is somewhere to go. See the list of server/PlagueHearts/Admin.lua.
function PlacesWindow.show(rows)
    close()
    local manager, core = getTextManager(), getCore()
    local letterHeight = manager:getFontHeight(FONT)
    local rowHeight, buttonWidth, width = letterHeight + 10, manager:MeasureStringX(FONT, getText("IGUI_PH_list_go")) + 24, 300
    for i = 1, #rows do width = math.max(width, manager:MeasureStringX(FONT, textOf(rows[i]))) end
    width = math.min(width + buttonWidth + PAD * 4 + 20, core:getScreenWidth() - 40)
    local listHeight = math.min(#rows * rowHeight, math.floor(core:getScreenHeight() * 0.7))

    local window = ISCollapsableWindow:new(0, 0, width, 100)
    local top = window:titleBarHeight()
    window:setHeight(top + listHeight + PAD)
    window:setX((core:getScreenWidth() - width) / 2)
    window:setY((core:getScreenHeight() - window:getHeight()) / 2)
    window:setTitle(getText("IGUI_PH_list_title"))
    window:setResizable(false)
    window.close = close
    window:initialise()
    window:addToUIManager() -- it makes the bar of the window, so the list goes after it

    local list = ISScrollingListBox:new(1, top, width - 2, listHeight)
    list:initialise()
    list:instantiate()
    list.itemheight, list.letterHeight, list.buttonWidth = rowHeight, letterHeight, buttonWidth
    list.doDrawItem, list.onMouseDown, list.onMouseDoubleClick = drawRow, clickRow, function() end
    for i = 1, #rows do list:addItem(textOf(rows[i]), rows[i]) end
    window:addChild(list)
    current = window
    return list
end

return PlacesWindow
