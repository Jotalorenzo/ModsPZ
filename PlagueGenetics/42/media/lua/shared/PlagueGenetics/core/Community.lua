-- Which community a group of players belongs to (design §7.1). Pure. Members are lists of usernames, compared as they are.
local Community = {}

-- How many of `members` are among `others`.
local function common(members, others)
    local known, count = {}, 0
    for i = 1, #others do known[others[i]] = true end
    for i = 1, #members do if known[members[i]] then count = count + 1 end end
    return count
end

function Community.shares(members, others) return common(members, others) > 0 end

-- Whether the first list goes before the second: the first number that differs decides, the higher one wins.
local function isBefore(a, b)
    for i = 1, #a do
        if a[i] ~= b[i] then return a[i] > b[i] end
    end
    return false
end

-- The community that takes a table built or opened in a safehouse: one that has any of its members, or nil for a new one.
--   bases: {[id] = {members, home}}     safehouseMembers: of that safehouse
--   home (optional): id of that safehouse
--   inUse (optional): {[id] = true} for those whose table still stands in another safehouse of theirs; they are left out
--   progress (optional): fn(base) -> number, what it would lose
-- With several, in this order:
--   1 those with some progress: an empty one, made by moving without removing the old table, never hides it
--   2 the one that lives in that safehouse
--   3 the one that shares most members       4 the one with more progress       5 the lowest id
function Community.resolve(bases, safehouseMembers, home, inUse, progress)
    local found, best = nil, nil
    for id, base in pairs(bases) do
        local shared = common(base.members, safehouseMembers)
        if shared > 0 and not (inUse and inUse[id]) then
            local worth = progress and progress(base) or 0
            local rank = { worth > 0 and 1 or 0, home and base.home == home and 1 or 0, shared, worth, -id }
            if not found or isBefore(rank, best) then found, best = id, rank end
        end
    end
    return found
end

return Community
