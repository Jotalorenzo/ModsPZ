-- Rules of the acid abilities. Pure. Positions are {x, y, z}; times in real seconds.
local Config = require "PlagueHearts/Config"

local Abilities = {}

local function dist(a, b) local dx, dy = a.x - b.x, a.y - b.y; return math.sqrt(dx * dx + dy * dy) end

function Abilities.canSpit(distance, hasLOS, nowS, lastSpitS, cfg)
    return hasLOS and distance >= cfg.spitRangeMin and distance <= cfg.spitRangeMax
        and (not lastSpitS or nowS - lastSpitS >= cfg.spitCooldownS)
end

-- The spit lands where the target was: moving away dodges it.
function Abilities.spitHits(atFire, atResolve)
    return atFire.z == atResolve.z and dist(atFire, atResolve) <= Config.SPIT_DODGE_DIST
end

-- pool = {x, y, z, expiresS}
function Abilities.inPool(position, pool, nowS, cfg)
    return nowS <= pool.expiresS and position.z == pool.z and dist(position, pool) <= cfg.acidPoolRadius
end

function Abilities.rollBreach(rng, cfg) return rng(1, 10000) <= cfg.breachChance * 10000 end

return Abilities
