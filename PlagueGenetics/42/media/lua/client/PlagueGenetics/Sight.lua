-- What the mutations and rejections do to the sight, on the client that sees it. The game has no number to change for any of the
-- three, only traits, so they are imitated:
--   nightSight       the light of the night is raised towards the one of the day, only on this screen
--   daySight         a pale glare over the world in daylight outdoors, less of it when it is cloudy
--   peripheralSight  the sides of the screen go dark; together they take that share of its width
if isServer() then return end

local ClientState = require "PlagueGenetics/ClientState"

local Sight = {}

local DAYLIGHT = 1 -- the ambient light of a clear noon
local GLARE = { r = 0.93, g = 0.92, b = 0.82 }
local STRIPS = 12  -- steps of the gradient of each side

local function unit(n) return math.max(0, math.min(1, n)) end

-- The ambient light to see with, for the one there is. nightSight: 1 = nothing, 2 = as by day.
function Sight.ambient(now, daylight, nightSight)
    return now + (DAYLIGHT - now) * unit(nightSight - 1) * (1 - unit(daylight))
end

function Sight.glare(daySight, daylight, clouds) return unit(1 - daySight) * unit(daylight) * (1 - unit(clouds)) end

-- The strips of the left side: list of {x, w, alpha}, from the edge inwards. The right side is its mirror.
function Sight.sides(width, peripheralSight)
    local side, strips = math.floor(width * unit(1 - peripheralSight) / 2 + 0.5), {}
    for i = 1, STRIPS do
        local from, to = math.floor(side * (i - 1) / STRIPS), math.floor(side * i / STRIPS)
        strips[i] = { x = from, w = to - from, alpha = 1 - (i - 1) / STRIPS }
    end
    return strips
end

-- Between the update of the weather, which works the light out again every time, and the drawing. Nothing is left behind.
Events.OnPlayerUpdate.Add(function(player)
    local client = ClientState.effects().client
    if not client or not client.nightSight or player ~= getPlayer() then return end
    local climate = getClimateManager()
    climate:setAmbient(Sight.ambient(climate:getAmbient(), climate:getDayLightStrength(), client.nightSight))
end)

-- Before the windows: only the world is covered.
function Sight.draw()
    local client, player = ClientState.effects().client, getPlayer()
    if not client or not player or player:isDead() then return end
    local left, top, width, height = getPlayerScreenLeft(0), getPlayerScreenTop(0), getPlayerScreenWidth(0), getPlayerScreenHeight(0)
    if client.daySight and player:isOutside() then
        local climate = getClimateManager()
        local alpha = Sight.glare(client.daySight, climate:getDayLightStrength(), climate:getCloudIntensity())
        if alpha > 0 then getRenderer():renderRect(left, top, width, height, GLARE.r, GLARE.g, GLARE.b, alpha) end
    end
    if client.peripheralSight then
        for _, strip in ipairs(Sight.sides(width, client.peripheralSight)) do
            getRenderer():renderRect(left + strip.x, top, strip.w, height, 0, 0, 0, strip.alpha)
            getRenderer():renderRect(left + width - strip.x - strip.w, top, strip.w, height, 0, 0, 0, strip.alpha)
        end
    end
end

Events.OnPreUIDraw.Add(Sight.draw)

return Sight
