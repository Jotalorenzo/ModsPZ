-- Fog tint, drifting spores, ambient sound, the entry notice and the heart's life bar. The heart itself is a prop
-- of the world (HeartProp.lua).
if isServer() then return end

local ClientState = require "PlagueHearts/ClientState"
local Config = require "PlagueHearts/Config"
local HeartProp = require "PlagueHearts/HeartProp"

local ZoneFX = {}

local EDGE = 6                             -- tiles over which the fog thickens
local TIER_STRENGTH = { 0.45, 0.65, 0.85 }
local FOG_ALPHA = 0.3                      -- at strength 1
local MAX_SPORES = 90
local NOTICE_MS = 5000
local BAR_ABOVE = 0.6                      -- life bar height over the tile centre, as a share of the heart's texture
local BAR_W, BAR_H = 120, 8                -- pixels
local HEART_RANGE = 45                     -- tiles
local PLUME_W, PLUME_H = 110, 620          -- pixels at zoom 1
local GLOW_SIZE = 320

-- 0..1: how thick the spores are at a point.
function ZoneFX.strength(hearts, x, y)
    local best = 0
    for i = 1, #hearts do
        local heart = hearts[i]
        local depth = (heart.radius - ClientState.dist(heart, x, y)) / EDGE
        if depth > 0 then best = math.max(best, math.min(1, depth) * TIER_STRENGTH[heart.tier] * heart.factor) end
    end
    return best
end

-- Life bar above the heart: green, yellow, red.
local function drawLife(hp, x, y)
    local r, g = math.min(1, 2 - 2 * hp), math.min(1, 2 * hp)
    getRenderer():renderRect(x - BAR_W / 2 - 2, y - 2, BAR_W + 4, BAR_H + 4, 0, 0, 0, 0.75)
    getRenderer():renderRect(x - BAR_W / 2, y, math.max(1, math.floor(BAR_W * hp)), BAR_H, 0.85 * r, 0.75 * g, 0.1, 0.95)
    getTextManager():DrawStringCentre(UIFont.Small, x, y - getTextManager():getFontHeight(UIFont.Small) - 3, math.ceil(hp * 100) .. "%", 1, 1, 1, 1)
end

-- Life bar over the heart, while its tile is in view.
local function drawHeartBar(heart)
    local square = getCell():getGridSquare(heart.x, heart.y, heart.z)
    if not square or not square:isCanSee(0) then return end
    local size = (HeartProp.SIZE[heart.tier] or HeartProp.SIZE[1]) / getCore():getZoom(0)
    local sx, sy = isoToScreenX(0, heart.x + 0.5, heart.y + 0.5, heart.z), isoToScreenY(0, heart.x + 0.5, heart.y + 0.5, heart.z)
    drawLife(heart.hp, sx, sy - size * BAR_ABOVE)
end

-- Seen from afar: a column of spores over the heart, or a glow at the edge of the screen on its side when it is out of view.
local function drawPlume(heart, player, now)
    local zoom, left, top, w, h = getCore():getZoom(0), getPlayerScreenLeft(0), getPlayerScreenTop(0), getPlayerScreenWidth(0), getPlayerScreenHeight(0)
    local sx, sy = isoToScreenX(0, heart.x + 0.5, heart.y + 0.5, heart.z), isoToScreenY(0, heart.x + 0.5, heart.y + 0.5, heart.z)
    local near = math.max(0, 1 - ClientState.dist(heart, player:getX(), player:getY()) / (heart.radius + Config.PLUME_RANGE))
    local alpha = (0.2 + 0.35 * near) * (0.85 + 0.15 * math.sin(now / 1300))
    if sx >= left and sx <= left + w and sy >= top and sy <= top + h then
        local pw, ph = PLUME_W / zoom, PLUME_H / zoom
        getRenderer():render(getTexture("media/textures/PlaguePlume.png"), sx - pw / 2, sy - ph, pw, ph, 1, 1, 1, alpha, nil)
        return
    end
    local x, y = math.max(left, math.min(left + w, sx)), math.max(top, math.min(top + h, sy))
    getRenderer():render(getTexture("media/textures/PlagueGlow.png"), x - GLOW_SIZE / 2, y - GLOW_SIZE / 2, GLOW_SIZE, GLOW_SIZE, 1, 1, 1, alpha, nil)
end

-- Every spore follows a fixed looping path, so there is no per-particle state.
local function drawSpores(strength, now)
    local w, h, left, top = getPlayerScreenWidth(0), getPlayerScreenHeight(0), getPlayerScreenLeft(0), getPlayerScreenTop(0)
    local texture, renderer = getTexture("media/textures/PlagueSpore.png"), getRenderer()
    for i = 1, math.floor(MAX_SPORES * strength) do
        local size = 4 + i % 7
        local x = (i * 197 + now * (0.008 + (i % 5) * 0.004) + 30 * math.sin(now / 1700 + i)) % w
        local y = (i * 331 - now * (0.006 + (i % 4) * 0.004) + 20 * math.cos(now / 2100 + i)) % h
        renderer:render(texture, left + x, top + y, size, size, 0.75, 0.85, 0.35, 0.35 + 0.3 * math.sin(now / 900 + i), nil)
    end
end

local ambient = nil
local function updateAmbient(on)
    local sounds = getSoundManager()
    if on then
        if not ambient or not sounds:isPlayingUISound(ambient) then ambient = sounds:playUISound("PlagueHeartAmbient") end
    elseif ambient then
        sounds:stopUISound(ambient)
        ambient = nil
    end
end

local wasInside = false

-- Big fading text: the entry notice, screams...
local notice = { key = nil, untilMs = 0 }
function ZoneFX.notice(key, arg) notice.key, notice.arg, notice.untilMs = key, arg, getTimestampMs() + NOTICE_MS end

local function drawNotice(now)
    if now >= notice.untilMs then return end
    getTextManager():DrawStringCentre(UIFont.Large, getPlayerScreenLeft(0) + getPlayerScreenWidth(0) / 2, getPlayerScreenTop(0) + getPlayerScreenHeight(0) / 4,
        notice.arg and getText(notice.key, notice.arg) or getText(notice.key), 0.85, 0.9, 0.4, math.min(1, (notice.untilMs - now) / 1000))
end

function ZoneFX.draw()
    local player, now = ClientState.player(), getTimestampMs()
    local strength = player and ZoneFX.strength(ClientState.hearts, player:getX(), player:getY()) or 0
    local inside = strength > 0
    updateAmbient(inside)
    if inside and not wasInside then ZoneFX.notice("IGUI_PH_Entered") end
    wasInside = inside
    if not player then return end

    for i = 1, #ClientState.hearts do
        local heart = ClientState.hearts[i]
        if heart.alive then drawPlume(heart, player, now) end
        if heart.alive and ClientState.dist(heart, player:getX(), player:getY()) <= HEART_RANGE then drawHeartBar(heart) end
    end
    drawNotice(now)
    if not inside then return end
    local left, top, w, h = getPlayerScreenLeft(0), getPlayerScreenTop(0), getPlayerScreenWidth(0), getPlayerScreenHeight(0)
    getRenderer():renderRect(left, top, w, h, 0.35, 0.42, 0.1, FOG_ALPHA * strength)
    drawSpores(strength, now)
end

-- The sound itself comes from the server (playServerSound).
ClientState.on("scream", function(args)
    local player = ClientState.player()
    if player and ClientState.dist(args, player:getX(), player:getY()) <= HEART_RANGE * 2 then ZoneFX.notice("IGUI_PH_Scream") end
end)

Events.OnPreUIDraw.Add(ZoneFX.draw)

return ZoneFX
