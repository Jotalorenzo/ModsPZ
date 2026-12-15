-- Contamination bar: shown inside a zone or while contaminated.
if isServer() then return end

local ClientState = require "PlagueHearts/ClientState"

local HUD = {}

local WIDTH, HEIGHT, TOP = 240, 12, 60
local LEVEL_COLORS = { [0] = { 0.55, 0.75, 0.3 }, { 0.8, 0.8, 0.2 }, { 0.9, 0.6, 0.15 }, { 0.9, 0.3, 0.15 }, { 0.7, 0.1, 0.5 } }
local PROTECTION_COLORS = { full = { 0.5, 0.9, 0.5 }, partial = { 0.95, 0.75, 0.3 }, none = { 0.95, 0.35, 0.3 } }

local function protectionState(value)
    if value >= 0.999 then return "full" end
    return value > 0 and "partial" or "none"
end

function HUD.draw()
    if not ClientState.player() or (not ClientState.tier and ClientState.contam <= 0) then return end
    local x = getPlayerScreenLeft(0) + (getPlayerScreenWidth(0) - WIDTH) / 2
    local y = getPlayerScreenTop(0) + TOP
    local color = LEVEL_COLORS[ClientState.level] or LEVEL_COLORS[0]
    local text, line = getTextManager(), getTextManager():getFontHeight(UIFont.Small) + 2
    local function write(s, c) text:DrawStringCentre(UIFont.Small, x + WIDTH / 2, y, s, c[1], c[2], c[3], 1); y = y + line end

    write(getText("IGUI_PH_Contamination", math.floor(ClientState.contam)), color)
    getRenderer():renderRect(x - 1, y - 1, WIDTH + 2, HEIGHT + 2, 0, 0, 0, 0.7)
    getRenderer():renderRect(x, y, math.floor(WIDTH * ClientState.contam / 100), HEIGHT, color[1], color[2], color[3], 0.9)
    y = y + HEIGHT + 4
    if not ClientState.tier then return end
    local state = protectionState(ClientState.protection or 0)
    write(getText("IGUI_PH_Tier" .. ClientState.tier), { 0.9, 0.9, 0.9 })
    write(getText("IGUI_PH_Protection_" .. state), PROTECTION_COLORS[state])
    for i = 1, #ClientState.missing do write(getText("IGUI_PH_Missing_" .. ClientState.missing[i]), PROTECTION_COLORS.none) end
end

Events.OnPreUIDraw.Add(HUD.draw)

return HUD
