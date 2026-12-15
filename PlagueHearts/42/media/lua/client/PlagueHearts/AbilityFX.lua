-- Acid: spits in flight, pools on the ground and the notice of a breached suit. The server has already decided who gets hurt.
if isServer() then return end

local ClientState = require "PlagueHearts/ClientState"
local ZoneFX = require "PlagueHearts/ZoneFX"

local AbilityFX = {}

local SPIT_SIZE, SPIT_HEIGHT = 18, 40 -- pixels at zoom 1
local DRY_MS = 2000                   -- pools fade during their last moments

local spits, pools = {}, {}

ClientState.on("spit", function(args) spits[#spits + 1] = { from = args.from, to = args.to, start = getTimestampMs(), ms = args.ms } end)
ClientState.on("acidPool", function(args) pools[#pools + 1] = { x = args.x, y = args.y, z = args.z, radius = args.radius, untilMs = getTimestampMs() + args.seconds * 1000 } end)
ClientState.on("acidHit", function(args)
    ZoneFX.notice(args.breached and "IGUI_PH_Missing_" .. args.breached .. "_breached" or "IGUI_PH_AcidHit")
end)

local function keep(list, alive)
    local kept = {}
    for i = 1, #list do if alive(list[i]) then kept[#kept + 1] = list[i] end end
    return kept
end

local function drawPool(pool, now)
    local x0, x1 = isoToScreenX(0, pool.x - pool.radius, pool.y + pool.radius, pool.z), isoToScreenX(0, pool.x + pool.radius, pool.y - pool.radius, pool.z)
    local width = x1 - x0
    local cy = isoToScreenY(0, pool.x, pool.y, pool.z)
    local alpha = 0.75 * math.min(1, (pool.untilMs - now) / DRY_MS)
    getRenderer():render(getTexture("media/textures/PlagueAcidPool.png"), x0, cy - width / 4, width, width / 2, 1, 1, 1, alpha, nil)
end

local function drawSpit(spit, now)
    local t, zoom = math.min(1, (now - spit.start) / spit.ms), getCore():getZoom(0)
    local x, y = spit.from.x + (spit.to.x - spit.from.x) * t, spit.from.y + (spit.to.y - spit.from.y) * t
    local size = SPIT_SIZE / zoom
    local lift = (SPIT_HEIGHT + 40 * math.sin(math.pi * t)) / zoom
    getRenderer():render(getTexture("media/textures/PlagueSpit.png"), isoToScreenX(0, x, y, spit.from.z) - size / 2, isoToScreenY(0, x, y, spit.from.z) - lift - size / 2,
        size, size, 1, 1, 1, 1, nil)
end

function AbilityFX.draw()
    local now = getTimestampMs()
    spits = keep(spits, function(s) return now < s.start + s.ms end)
    pools = keep(pools, function(p) return now < p.untilMs end)
    if not ClientState.player() then return end
    for i = 1, #pools do drawPool(pools[i], now) end
    for i = 1, #spits do drawSpit(spits[i], now) end
end

Events.OnPreUIDraw.Add(AbilityFX.draw)

return AbilityFX
