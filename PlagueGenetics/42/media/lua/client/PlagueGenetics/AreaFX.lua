-- A faint border on the ground at the radius of the area of the player's base, only for its members (the client only knows the base
-- of its player), and only when he is inside it or at most Config areaMargin tiles outside. A dotted ring: small, low-alpha squares,
-- no texture, the colour of pale dust. Cheap: the points of the circle are worked out once, each frame only those that can be on the
-- screen are converted, and the ones that fall outside it are skipped. The option to hide it is in the options page of the mod
-- (PlayerTreeUI.lua creates it: "areaBorder").
if isServer() then return end

local Area = require "PlagueGenetics/core/Area"
local ClientState = require "PlagueGenetics/ClientState"
local Config = require "PlagueGenetics/Config"

local AreaFX = {}

local STEP = 0.5           -- tiles between two points of the ring
local DOT = 2              -- pixels
local TILE_PX = 22         -- fewest pixels that a tile of distance takes on the screen at zoom 1 (the diagonal of the diamond)
local RED, GREEN, BLUE = 0.78, 0.82, 0.7

local ring, tick = nil, nil -- the points of the ring (xs, ys) of the table that is known, and the tick box of the options

-- Whether the player wants to see it. The option is created by PlayerTreeUI, which loads after this file: it is looked for here.
function AreaFX.enabled()
    if not tick then
        local options = PZAPI and PZAPI.ModOptions and PZAPI.ModOptions:getOptions("PlagueGenetics")
        tick = options and options:getOption("areaBorder")
    end
    return tick == nil or tick:getValue() ~= false
end

-- The points of the ring of that base, kept while the table and the radius are the same.
function AreaFX.ringOf(base)
    local key = base.table.x .. "," .. base.table.y .. "," .. base.radius
    if not ring or ring.key ~= key then
        local xs, ys = Area.ring(base.table, base.radius, STEP)
        ring = { key = key, xs = xs, ys = ys }
    end
    return ring
end

-- How many tiles from the player can be seen on a screen of this size (the zoom of the game is above 1 when it is zoomed out).
function AreaFX.viewRange(width, height, zoom)
    return math.ceil(math.sqrt(width * width + height * height) / 2 * zoom / TILE_PX)
end

-- The dots to draw: list of {x, y} in tiles. Nothing when the border is not to be seen. Pure but for reading the state.
function AreaFX.dots(base, px, py, margin, range, stride)
    if not base or not base.table or not Area.nearEdge(base.table, px, py, base.radius, margin) then return {} end
    local points, dots = AreaFX.ringOf(base), {}
    local near = Area.near(points.xs, points.ys, px, py, range)
    for i = 1, #near, stride do dots[#dots + 1] = { x = points.xs[near[i]], y = points.ys[near[i]] } end
    return dots
end

function AreaFX.draw()
    local base, player = ClientState.base(), getPlayer()
    if not base or not base.table or not player or player:isDead() or not AreaFX.enabled() then return end
    local cfg, core = Config.get(), getCore()
    local zoom = core:getZoom(0)
    local width, height = getPlayerScreenWidth(0), getPlayerScreenHeight(0)
    local dots = AreaFX.dots(base, player:getX(), player:getY(), cfg.areaMargin, AreaFX.viewRange(width, height, zoom), math.max(1, math.floor(zoom)))
    if #dots == 0 then return end
    local left, top, z, alpha, renderer = getPlayerScreenLeft(0), getPlayerScreenTop(0), math.floor(player:getZ()), cfg.areaAlpha / 100, getRenderer()
    for i = 1, #dots do
        local sx, sy = isoToScreenX(0, dots[i].x, dots[i].y, z), isoToScreenY(0, dots[i].x, dots[i].y, z)
        if sx >= left and sx <= left + width and sy >= top and sy <= top + height then
            renderer:renderRect(sx, sy, DOT, DOT, RED, GREEN, BLUE, alpha)
        end
    end
end

Events.OnPreUIDraw.Add(AreaFX.draw)

return AreaFX
