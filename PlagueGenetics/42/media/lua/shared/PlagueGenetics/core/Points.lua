-- Who earns how many points when a heart is destroyed (design §5.1). Pure.
local Points = {}

-- The margin keeps 28.999999999999996 from losing a point.
local function whole(n) return math.floor(n + 1e-9) end

-- participants: the table of PlagueHearts, {[username] = {...}}. online: list of connected usernames.
-- safehouseOf(username) -> list of ids of the safehouses the user belongs to, empty or nil if none.
-- Returns {[username] = {points, participated}}. Taking part pays in full, also if disconnected. Connected players who
-- did not take part but share a safehouse with somebody who did get the half share.
function Points.award(heart, participants, online, safehouseOf, cfg)
    local full = cfg.participantPoints[heart.tier] * cfg.pointsMultiplier
    local awards, shelters = {}, {}
    for username in pairs(participants) do
        awards[username] = { points = whole(full), participated = true }
        local ids = safehouseOf(username) or {}
        for i = 1, #ids do shelters[ids[i]] = true end
    end
    for i = 1, #online do
        local username = online[i]
        if not awards[username] then
            local ids = safehouseOf(username) or {}
            for j = 1, #ids do
                if shelters[ids[j]] then awards[username] = { points = whole(full * cfg.halfShareFraction), participated = false } end
            end
        end
    end
    return awards
end

return Points
