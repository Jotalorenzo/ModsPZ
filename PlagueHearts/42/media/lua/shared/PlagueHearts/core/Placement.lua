-- Where hearts and lab stations may stand. Pure rules: no game API.
local Placement = {}

local function dist2(ax, ay, bx, by) local dx, dy = ax - bx, ay - by; return dx * dx + dy * dy end

local function distToRect2(x, y, r)
    local nx = math.max(r.x, math.min(x, r.x + r.w - 1))
    local ny = math.max(r.y, math.min(y, r.y + r.h - 1))
    return dist2(x, y, nx, ny)
end

-- site = {x, y, z, tier, kind = "heart"|"lab"}
-- ctx = {hearts, labs, safehouses = {{x,y,w,h}}, playerBuilt = {{x,y}}, spawnPoints = {{x,y}}, cfg}
function Placement.isValid(site, ctx)
    local cfg = ctx.cfg
    local ex2 = cfg.exclusionRadius * cfg.exclusionRadius
    for i = 1, #ctx.safehouses do
        if distToRect2(site.x, site.y, ctx.safehouses[i]) < ex2 then return false, "exclusion" end
    end
    for i = 1, #ctx.playerBuilt do
        if dist2(site.x, site.y, ctx.playerBuilt[i].x, ctx.playerBuilt[i].y) < ex2 then return false, "exclusion" end
    end
    for i = 1, #ctx.spawnPoints do
        if dist2(site.x, site.y, ctx.spawnPoints[i].x, ctx.spawnPoints[i].y) < ex2 then return false, "exclusion" end
    end
    for _, heart in pairs(ctx.hearts) do
        if heart.status ~= "destroyed" then
            local min = cfg.tiers[heart.tier].radius
            if site.kind ~= "lab" then min = math.max(min, cfg.tiers[site.tier].radius) * 2 end
            if dist2(site.x, site.y, heart.x, heart.y) < min * min then return false, "overlap" end
        end
    end
    if site.kind ~= "lab" then
        local r = cfg.tiers[site.tier].radius
        for _, lab in pairs(ctx.labs) do
            if dist2(site.x, site.y, lab.x, lab.y) < r * r then return false, "overlap" end
        end
    end
    return true
end

-- Tries the candidates in random order. Returns the first valid one, or nil.
function Placement.choose(candidates, ctx, rng)
    local order = {}
    for i = 1, #candidates do order[i] = i end
    for left = #order, 1, -1 do
        local pick = rng(1, left)
        local site = candidates[order[pick]]
        if Placement.isValid(site, ctx) then return site end
        order[pick] = order[left]
    end
    return nil
end

-- Admin file: one "kind;tier;x;y;z" per line, # for comments. Returns sites, errors (list of rejected lines).
function Placement.parseLocations(lines)
    local sites, errors = {}, {}
    for i = 1, #lines do
        local line = lines[i]:gsub("%s", "")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local kind, tier, x, y, z = line:match("^(%a+);(%d+);(%d+);(%d+);(%-?%d+)$")
            tier = tonumber(tier)
            if (kind == "heart" and tier >= 1 and tier <= 3) or kind == "lab" then
                sites[#sites + 1] = { kind = kind, tier = tier, x = tonumber(x), y = tonumber(y), z = tonumber(z) }
            else
                errors[#errors + 1] = lines[i]
            end
        end
    end
    return sites, errors
end

return Placement
