-- The look of the windows of this mod (colours of menus_perks.html) and the few things the game does not draw by itself.
-- `ui` is always the element that is drawing, from its prerender or render; x, y are relative to it.
if isServer() then return end

local Style = {}

local function rgb(r, g, b) return { r = r / 255, g = g / 255, b = b / 255 } end

Style.colors = {
    panel = rgb(20, 23, 19), border = rgb(58, 63, 54), box = rgb(24, 27, 21), boxBorder = rgb(74, 79, 68), hover = rgb(138, 135, 120),
    owned = rgb(27, 49, 20), green = rgb(82, 156, 58), ownedText = rgb(183, 235, 159),
    locked = rgb(13, 14, 12), lockedBorder = rgb(82, 87, 75),
    amber = rgb(196, 139, 40), gain = rgb(92, 214, 69), red = rgb(217, 70, 70), text = rgb(214, 211, 196), muted = rgb(138, 135, 120),
}

local DASH, SPACE = 10, 6

function Style.fill(ui, x, y, w, h, color) ui:drawRect(x, y, w, h, 1, color.r, color.g, color.b) end

function Style.border(ui, x, y, w, h, color, thickness)
    local t = thickness or 1
    Style.fill(ui, x, y, w, t, color)
    Style.fill(ui, x, y + h - t, w, t, color)
    Style.fill(ui, x, y + t, t, h - 2 * t, color)
    Style.fill(ui, x + w - t, y + t, t, h - 2 * t, color)
end

function Style.dashedBorder(ui, x, y, w, h, color)
    for at = 0, w - 1, DASH + SPACE do
        local length = math.min(DASH, w - at)
        Style.fill(ui, x + at, y, length, 1, color)
        Style.fill(ui, x + at, y + h - 1, length, 1, color)
    end
    for at = 0, h - 1, DASH + SPACE do
        local length = math.min(DASH, h - at)
        Style.fill(ui, x, y + at, 1, length, color)
        Style.fill(ui, x + w - 1, y + at, 1, length, color)
    end
end

function Style.width(font, text) return getTextManager():MeasureStringX(font, text) end
function Style.lineHeight(font) return getTextManager():getFontHeight(font) end

-- The text in lines that fit in `width`. With maxLines, what is left over is cut with "...".
function Style.wrap(font, text, width, maxLines)
    local manager, lines = getTextManager(), {}
    local wrapped = maxLines and manager:WrapText(font, text, width, maxLines, "...") or manager:WrapText(font, text, width)
    for line in wrapped:gmatch("[^\n]+") do lines[#lines + 1] = line end
    return lines
end

-- Draws a list of lines and returns the y below them. With centreIn, each one is centred in that width.
function Style.lines(ui, lines, x, y, color, font, centreIn)
    local height = Style.lineHeight(font)
    for i = 1, #lines do
        local left = centreIn and x + math.floor((centreIn - Style.width(font, lines[i])) / 2) or x
        ui:drawText(lines[i], left, y, color.r, color.g, color.b, 1, font)
        y = y + height
    end
    return y
end

function Style.place(element, at)
    element:setX(at.x)
    element:setY(at.y)
    element:setWidth(at.w)
    element:setHeight(at.h)
end

-- What every ISCollapsableWindow of this mod has in common, once created. Returns it.
function Style.window(window, title)
    local back, border = Style.colors.panel, Style.colors.border
    window:setTitle(title)
    window:setResizable(false)
    window:setWantKeyEvents(true)
    window.backgroundColor = { r = back.r, g = back.g, b = back.b, a = 0.96 }
    window.borderColor = { r = border.r, g = border.g, b = border.b, a = 1 }
    window:initialise()
    return window
end

-- Colours of an ISButton. main: the green one, for the action of the window.
function Style.button(button, enabled, main)
    local c, green = Style.colors, main and enabled
    local back, border = green and c.owned or c.box, green and c.green or c.boxBorder
    button.enable = enabled -- not setEnable: it would paint the border red
    button.backgroundColor = { r = back.r, g = back.g, b = back.b, a = 1 }
    button.backgroundColorMouseOver = { r = back.r * 1.6, g = back.g * 1.6, b = back.b * 1.6, a = 1 }
    button.borderColor = { r = border.r, g = border.g, b = border.b, a = 1 }
    button.textColor = { r = c.text.r, g = c.text.g, b = c.text.b, a = 1 }
end

return Style
