-- What the hearts do each in-game day. Pure: decides, the server applies.
local Placement = require "PlagueHearts/core/Placement"

local Lifecycle = {}

function Lifecycle.due(heart, day, cfg)
    if heart.status == "destroyed" then return nil end
    local age = day - heart.lastEvolveDay
    if heart.tier == 1 then return age >= cfg.evolveDays and "evolve" or nil end
    if heart.tier == 3 and not cfg.tier3Spreads then return nil end
    return age >= cfg.spreadDays and "spawn" or nil
end

-- A valid site for a child of that heart, or nil.
function Lifecycle.childSite(heart, ctx, candidatesFor, rng)
    local pool, near, r2 = candidatesFor(heart), {}, ctx.cfg.spreadRadius * ctx.cfg.spreadRadius
    for i = 1, #pool do
        local dx, dy = pool[i].x - heart.x, pool[i].y - heart.y
        if dx * dx + dy * dy <= r2 then near[#near + 1] = pool[i] end
    end
    return Placement.choose(near, ctx, rng)
end

-- Returns {type = "evolve", id} and {type = "spawn", site, parent} actions.
function Lifecycle.daily(hearts, day, ctx, candidatesFor, rng, cfg)
    local actions, living, all = {}, {}, {}
    for _, heart in pairs(hearts) do
        all[#all + 1] = heart
        if heart.status ~= "destroyed" then living[#living + 1] = heart end
    end
    table.sort(living, function(a, b) return a.id < b.id end)
    local count = #living
    -- Own copy of the hearts, so that children born today also keep their distance from each other.
    local world = setmetatable({ hearts = all }, { __index = ctx })
    for i = 1, #living do
        local heart = living[i]
        local due = Lifecycle.due(heart, day, cfg)
        if due == "evolve" then
            actions[#actions + 1] = { type = "evolve", id = heart.id }
        elseif due == "spawn" and count < cfg.maxHearts then
            local site = Lifecycle.childSite(heart, world, candidatesFor, rng)
            if site then
                count = count + 1
                all[#all + 1] = site
                actions[#actions + 1] = { type = "spawn", site = site, parent = heart.id }
            end
        end
    end
    return actions
end

return Lifecycle
