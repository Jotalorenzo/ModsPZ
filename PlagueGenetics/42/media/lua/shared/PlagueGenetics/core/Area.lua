-- The area of a base (design §7.1): a circle around its table. Pure.
local Area = {}

-- at: {x, y}, nil for no table. Floors do not count.
function Area.contains(at, x, y, radius)
    if not at then return false end
    local dx, dy = x - at.x, y - at.y
    return dx * dx + dy * dy <= radius * radius
end

-- Whether the border is worth showing to somebody at x, y: inside the area or at most `margin` tiles outside it.
function Area.nearEdge(at, x, y, radius, margin)
    return Area.contains(at, x, y, radius + margin)
end

-- Points on the circle of that radius, `step` tiles apart: two lists, xs and ys, that close on themselves.
function Area.ring(at, radius, step)
    local count = math.max(8, math.ceil(2 * math.pi * radius / step))
    local xs, ys = {}, {}
    for i = 1, count do
        local angle = 2 * math.pi * (i - 1) / count
        xs[i], ys[i] = at.x + radius * math.cos(angle), at.y + radius * math.sin(angle)
    end
    return xs, ys
end

-- The positions of the points that are no more than `range` tiles from x, y on each axis.
function Area.near(xs, ys, x, y, range)
    local found = {}
    for i = 1, #xs do
        if math.abs(xs[i] - x) <= range and math.abs(ys[i] - y) <= range then found[#found + 1] = i end
    end
    return found
end

return Area
