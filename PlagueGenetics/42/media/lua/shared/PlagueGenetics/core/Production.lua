-- What the production station of a base makes (design §7.5). Pure.
local Production = {}

-- The order in which the room of the container is shared out.
local ORDER = { "compost", "firewood", "scrap", "cloth", "thread", "parts" }

-- e: Effects.forBase. Returns {[resource] = amount for a whole day}, with halves.
function Production.daily(e)
    local daily = {}
    for resource, amount in pairs(e.production) do daily[resource] = amount * e.productionAmount end
    return daily
end

-- Days to pay now: none for a station never seen before or if the clock went back. What goes over `most` is lost.
function Production.owed(lastDay, today, most)
    return lastDay and math.max(0, math.min(most, today - lastDay)) or 0
end
-- The last day paid after paying `today`: never an earlier one than before, so a clock that goes back pays nothing twice.
function Production.paidDay(lastDay, today)
    return lastDay and math.max(lastDay, today) or today
end


-- What is made in that many days, at most `room` objects: list of {resource, count}. If not everything fits, one of each in turn.
-- rest: {[resource] = part of an object left from other days}, kept up to date here.
function Production.make(daily, days, room, rest)
    local list, wanted = {}, {}
    for _, resource in ipairs(ORDER) do
        if daily[resource] then
            local amount = (rest[resource] or 0) + daily[resource] * days
            local whole = math.floor(amount + 1e-6)
            rest[resource] = math.max(0, amount - whole)
            if whole > 0 then
                list[#list + 1] = { resource = resource, count = 0 }
                wanted[#list] = whole
            end
        end
    end
    local given = true
    while given do
        given = false
        for i = 1, #list do
            if room >= 1 and list[i].count < wanted[i] then
                list[i].count, room, given = list[i].count + 1, room - 1, true
            end
        end
    end
    for i = #list, 1, -1 do if list[i].count == 0 then table.remove(list, i) end end
    return list
end

return Production
