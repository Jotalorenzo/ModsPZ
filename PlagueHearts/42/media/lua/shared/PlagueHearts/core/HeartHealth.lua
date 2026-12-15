-- Damage, screams and regeneration of a heart. Pure: works on the heart's saved table.
local HeartHealth = {}

local SCREAMS = { 75, 50, 25 }

-- Returns {destroyed, screams = {pct...}}. destroyed is true only for the blow that takes it to 0.
function HeartHealth.applyDamage(heart, damage)
    local result = { destroyed = false, screams = {} }
    if heart.hp <= 0 or not (damage > 0) then return result end
    heart.hp = math.max(0, heart.hp - damage)
    for i = 1, #SCREAMS do
        local key = tostring(SCREAMS[i]) -- string keys: a sparse numeric table does not survive ModData well
        if heart.hp <= heart.maxHp * SCREAMS[i] / 100 and not heart.screamsFired[key] then
            heart.screamsFired[key] = true
            result.screams[#result.screams + 1] = SCREAMS[i]
        end
    end
    result.destroyed = heart.hp == 0
    return result
end

function HeartHealth.regen(heart, nowMin, playersInZone, cfg)
    if playersInZone > 0 then
        heart.lastPlayerSeen, heart.regenFrom = nowMin, nil
        return
    end
    if heart.hp <= 0 or heart.hp >= heart.maxHp then return end
    local from = heart.regenFrom or heart.lastPlayerSeen + cfg.regenGraceMin
    if nowMin <= from then return end
    heart.regenFrom = nowMin
    heart.hp = math.min(heart.maxHp, heart.hp + heart.maxHp * cfg.regenPctPerHour / 100 * (nowMin - from) / 60)
    for i = 1, #SCREAMS do
        if heart.hp > heart.maxHp * SCREAMS[i] / 100 then heart.screamsFired[tostring(SCREAMS[i])] = nil end
    end
end

return HeartHealth
