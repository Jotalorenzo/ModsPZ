-- How many zombies a zone is missing and what each one is. Pure.
local Spawning = {}

-- Room left under the zone and global caps.
function Spawning.room(aliveCount, globalAlive, cfg)
    return math.max(0, math.min(cfg.zoneZombieCap - aliveCount, cfg.globalZombieCap - globalAlive))
end

function Spawning.deficit(heart, aliveCount, globalAlive, cfg)
    return math.max(0, math.min(cfg.tiers[heart.tier].popTarget - aliveCount, Spawning.room(aliveCount, globalAlive, cfg)))
end

-- {outfit, sprinter, ability = "none"|"spitter"|"exploder"}
function Spawning.pickVariant(tier, rng, cfg)
    local t = cfg.tiers[tier]
    local roll, ability = (rng(1, 10000) - 0.5) / 10000, "none"
    if roll < t.spitterChance then ability = "spitter"
    elseif roll < t.spitterChance + t.exploderChance then ability = "exploder" end
    return { outfit = t.outfits[rng(1, #t.outfits)], sprinter = rng(1, 100) <= t.sprinterPct, ability = ability }
end

return Spawning
