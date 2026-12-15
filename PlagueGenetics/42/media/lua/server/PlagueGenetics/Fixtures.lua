-- The production station and the water reserve of a base: where they can be built and where they are.
-- bases[id].station, bases[id].reserve = {x, y, z}, nil without one. One of each in the safehouse of the table, once the base has the
-- upgrade that unlocks it. The pass over the area finds the ones nobody has written down (the table is now of another community).
-- What they do is in Production.lua and Services.lua.
if isClient() then return end

local AreaScan = require "PlagueGenetics/AreaScan"
local BaseTable = require "PlagueGenetics/BaseTable"
local Config = require "PlagueGenetics/Config"
local FixtureObject = require "PlagueGenetics/FixtureObject"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local Fixtures = {}

-- The object of that kind of the community. nil and true if it cannot be known: its place is not loaded.
-- One that is gone is forgotten here.
function Fixtures.find(id, kind)
    local base = State.get().bases[id]
    local at = base[kind]
    if not at then return nil end
    local square = World.square(at.x, at.y, at.z)
    if not square then return nil, true end
    local object = FixtureObject.on(square, kind)
    if not object then base[kind] = nil end
    return object
end

local function placeOf(object)
    local square = object:getSquare()
    return { x = square:getX(), y = square:getY(), z = square:getZ() }
end

-- The community that may have one of that kind there, or nil.
local function allowed(kind, x, y, username)
    local id = BaseTable.communityOfHome(x, y, username)
    if not id or not FixtureObject.unlocked(kind, State.get().bases[id].upgrades) then return nil end
    return id
end

local function isValid(kind, square)
    local id = allowed(kind, square:getX(), square:getY())
    if not id then return false end
    local object, unknown = Fixtures.find(id, kind)
    return object == nil and not unknown
end

local function onCreate(kind, params)
    local object, player = params.thumpable, params.character
    local square = object:getSquare()
    local id = allowed(kind, square:getX(), square:getY(), player:getUsername())
    if not id then
        square:RemoveTileObject(object)
        World.log("removed a " .. kind .. " built by " .. player:getUsername() .. " outside his base")
        return { objectAlreadyTransmitted = true } -- no client has seen it
    end
    object:setIsDismantable(false)
    State.get().bases[id][kind] = placeOf(object)
    if kind == "station" then
        object:setIsContainer(true)
        object:getContainer():setCapacity(Config.get().stationCapacity)
        object:getContainer():setExplored(true)
    end
    AreaScan.visit(square)
    BaseTable.changed()
    return nil
end

-- The functions named in scripts/PlagueGenetics_entities.txt. In multiplayer, client/FixtureCheck.lua has the first ones of the clients.
-- If anything fails, OnIsValid says no and nothing is spent.
PlagueGeneticsFixtures = {}
for kind, fixture in pairs(FixtureObject.KINDS) do
    PlagueGeneticsFixtures[fixture.name .. "_OnIsValid"] = function(params) return isValid(kind, params.square) end
    PlagueGeneticsFixtures[fixture.name .. "_OnCreate"] = function(params) return onCreate(kind, params) end
end

AreaScan.onObject("the furniture of the base", function(object, _, _, id)
    local kind = FixtureObject.kindOf(object)
    if not kind then return end
    local square = object:getSquare()
    local home = allowed(kind, square:getX(), square:getY())
    if home and home == id and not State.get().bases[id][kind] then State.get().bases[id][kind] = placeOf(object) end
end)

return Fixtures
