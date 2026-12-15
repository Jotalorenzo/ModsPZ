-- Who did what against a heart. Pure: works on heart.participation[username] = {damage, kills, timeInZone, lastSeen}.
local Participation = {}

local FIELDS = { damage = "damage", kill = "kills", time = "timeInZone" }

function Participation.record(heart, username, kind, amount, nowMin)
    local p = heart.participation[username]
    if not p then
        p = { damage = 0, kills = 0, timeInZone = 0 }
        heart.participation[username] = p
    end
    p[FIELDS[kind]] = p[FIELDS[kind]] + amount
    if kind ~= "kill" then p.lastSeen = nowMin end
end

-- {[username] = {damage, kills, timeInZone}}: everybody who hurt the heart, plus those in its zone within the window.
function Participation.finalize(heart, nowMin, windowMin)
    local result = {}
    for username, p in pairs(heart.participation) do
        if p.damage > 0 or (p.lastSeen and nowMin - p.lastSeen <= windowMin) then
            result[username] = { damage = p.damage, kills = p.kills, timeInZone = p.timeInZone }
        end
    end
    return result
end

return Participation
