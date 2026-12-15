-- The other furniture of a base: the production station and the water reserve. Their entities are in scripts/PlagueGenetics_entities.txt.
-- kind: also the field of the community (bases[id]) that says where it is. upgrade: what the base needs to build it.
local FixtureObject = { KINDS = {
    station = { name = "PG_ProductionStation", branch = "production", level = 1 },
    reserve = { name = "PG_WaterReserve", branch = "services", level = 5 },
} }

local kinds = {}
for kind, fixture in pairs(FixtureObject.KINDS) do kinds[fixture.name] = kind end

-- "station", "reserve" or nil. The game gives the object the name of its entity.
function FixtureObject.kindOf(object) return kinds[object:getName() or ""] end

-- The one of that kind on that square, or nil.
function FixtureObject.on(square, kind)
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        if objects:get(i):getName() == FixtureObject.KINDS[kind].name then return objects:get(i) end
    end
    return nil
end

-- upgrades: {[branch] = level} of the community.
function FixtureObject.unlocked(kind, upgrades)
    local fixture = FixtureObject.KINDS[kind]
    return (upgrades[fixture.branch] or 0) >= fixture.level
end

return FixtureObject
