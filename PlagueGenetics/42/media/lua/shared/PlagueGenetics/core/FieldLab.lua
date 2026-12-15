-- Field lab of a base (design §7.5): radar, early warning and hazmat repair. Pure.
local FieldLab = {}

local function distance(at, heart) return math.sqrt((heart.x - at.x) ^ 2 + (heart.y - at.y) ^ 2) end
FieldLab.distance = distance

-- at: {x, y} of the table. hearts: list of {x, y, tier}. Returns the living hearts at most `radius` tiles away, nearest first, as
-- {dx, dy, distance, tier}: where they are from the table, never in world coordinates. tier only if withTier.
function FieldLab.radar(at, hearts, radius, withTier)
    local list = {}
    if not at or radius <= 0 then return list end
    for i = 1, #hearts do
        local d = distance(at, hearts[i])
        if d <= radius then
            list[#list + 1] = { dx = math.floor(hearts[i].x - at.x), dy = math.floor(hearts[i].y - at.y), distance = math.floor(d + 0.5),
                tier = withTier and hearts[i].tier or nil, exact = d }
        end
    end
    table.sort(list, function(a, b) return a.exact < b.exact end)
    for i = 1, #list do list[i].exact = nil end
    return list
end

-- One of "N", "NE", "E", "SE", "S", "SW", "W", "NW" for a displacement; y grows to the south.
function FieldLab.direction(dx, dy)
    local ax, ay = math.abs(dx), math.abs(dy)
    local south, east = dy > 0, dx > 0
    if ay >= 2.414 * ax then return south and "S" or "N" end
    if ax >= 2.414 * ay then return east and "E" or "W" end
    return (south and "S" or "N") .. (east and "E" or "W")
end

-- Whether a heart is within the range of the early warning of a table.
function FieldLab.inRange(at, heart, radius)
    return at ~= nil and radius > 0 and distance(at, heart) <= radius
end

-- Adds one event to what is waiting to be told: {born, evolved, nearest}. pending may be nil. kind: "born" or "evolved".
function FieldLab.addAlert(pending, kind, away)
    pending = pending or { born = 0, evolved = 0, nearest = nil }
    pending[kind] = pending[kind] + 1
    away = math.floor(away + 0.5)
    if not pending.nearest or away < pending.nearest then pending.nearest = away end
    return pending
end

-- Whether the hazmat table can repair this: suitRepair says whether the upgrade is there; item = {clothing, breached, holes} or nil.
-- Returns true, or false and the reason.
function FieldLab.canRepair(suitRepair, item)
    if not suitRepair then return false, "no_suit_repair" end
    if not item then return false, "no_item" end
    if not item.clothing then return false, "not_clothing" end
    if not item.breached and item.holes <= 0 then return false, "not_damaged" end
    return true
end

return FieldLab
