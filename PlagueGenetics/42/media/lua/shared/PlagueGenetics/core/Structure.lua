-- Health of walls, doors and barricades (design §7.5, Defensas). Pure, whole numbers as in the game.
local Structure = {}

-- The health an object keeps when its maximum goes from `from` to `to`: the same share of it. What stands does not fall.
function Structure.rescale(health, from, to)
    if health <= 0 or from <= 0 then return health end
    return math.max(1, math.floor(health * to / from + 0.5))
end

-- percent: of the full health, for each hour. Never lowers it.
function Structure.repair(health, full, percent, hours)
    if health >= full then return health end
    return math.min(full, health + math.max(1, math.floor(full * percent / 100 * hours)))
end

return Structure
