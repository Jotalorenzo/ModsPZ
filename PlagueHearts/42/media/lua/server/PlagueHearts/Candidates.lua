-- Finds sites on whatever map the server runs: the admin's list first, then the mod's list for the
-- base map, then an automatic search over the building definitions (works on modded maps too).
local Config = require "PlagueHearts/Config"
local Placement = require "PlagueHearts/core/Placement"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"

local Candidates = {}

Candidates.FILE = "PlagueHearts_locations.txt" -- in Zomboid/Lua/

-- Base map. A site only counts if it falls on a building that still has one of the rooms listed for its
-- category, so on a map without these places they are skipped.
local DEFAULTS = {
    "heart;3;7520;11800;0",  -- Rosewood prison
    "heart;3;12405;3660;0",  -- Louisville general hospital
    "heart;3;5540;12474;0",  -- military research base, south-west forest
    "lab;0;8362;11614;0",    -- laboratory, Rosewood
    "lab;0;12956;2043;0",    -- hospital, Louisville
    "lab;0;3816;14687;0",    -- laboratory, Irvington
    "lab;0;15410;3170;0",    -- laboratory, east of Louisville
}

-- Room names per category (rooms of the base map; map mods reuse them).
local function set(...) local t = {}; for _, name in ipairs({ ... }) do t[name] = true end return t end
local ROOMS = {
    heart3 = set("prisoncells", "hospitalroom", "armystorage", "armyhanger", "armory"),
    heart2 = set("grocery", "grocerystorage", "departmentstore", "gunstore", "gunstorestorage", "policestorage", "policegunstorage",
        "policeoffice", "medclinic", "medicalstorage", "pharmacy", "warehouse", "toolstore", "electronicsstore", "furniturestore", "clothesstore"),
    heart1 = set("livingroom", "kitchen", "gasstore", "gas2go", "conveniencestore", "cornerstore", "zippeestore", "generalstore", "liquorstore", "bar", "diningroom"),
    lab = set("laboratory", "lab", "hospitalroom", "hospitalstorage"),
}
local T3_MIN_ROOMS = 40 -- "a big hospital, a prison, a base", not a small clinic

local cache = nil

local function listHas(buildingRooms, names)
    for i = 0, buildingRooms:size() - 1 do
        local room = buildingRooms:get(i)
        if names[room:getName()] and room:getZ() == 0 then return true end
    end
    return false
end

-- Largest ground-floor room of the building that belongs to the category, as a point inside it.
local function pointInRoom(rooms, names)
    local best, bestArea
    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i)
        if names[room:getName()] and room:getZ() == 0 and (not bestArea or room:getArea() > bestArea) then
            local x = room:getX() + math.floor(room:getW() / 2)
            local y = room:getY() + math.floor(room:getH() / 2)
            if room:isInside(x, y, 0) then best, bestArea = { x = x, y = y }, room:getArea() end
        end
    end
    return best
end

local function scan()
    cache = { heart1 = {}, heart2 = {}, heart3 = {}, lab = {}, userBuilt = {} }
    local buildings = getWorld():getMetaGrid():getBuildings()
    for i = 0, buildings:size() - 1 do
        local b = buildings:get(i)
        local rooms = b:getRooms()
        if b:isUserDefined() then
            cache.userBuilt[#cache.userBuilt + 1] = { x = b:getX() + math.floor(b:getW() / 2), y = b:getY() + math.floor(b:getH() / 2) }
        else
            for key, names in pairs(ROOMS) do
                local point = (key ~= "heart3" or rooms:size() >= T3_MIN_ROOMS) and pointInRoom(rooms, names)
                if point then
                    local kind = key == "lab" and "lab" or "heart"
                    table.insert(cache[key], { kind = kind, tier = tonumber(key:match("%d")) or 0, x = point.x, y = point.y, z = 0 })
                end
            end
        end
    end
    World.log("map scan: " .. #cache.heart1 .. " T1, " .. #cache.heart2 .. " T2, " .. #cache.heart3 .. " T3 and " .. #cache.lab .. " lab sites")
    return cache
end

function Candidates.reset() cache = nil end

local function spawnPoints()
    local points = {}
    local ok, regions = pcall(function() return SpawnRegionMgr.getSpawnRegions() end)
    if not ok or not regions then return points end
    for _, region in ipairs(regions) do
        for _, list in pairs(region.points or {}) do
            for _, p in ipairs(list) do
                -- B41-style points are relative to a 300x300 cell; current ones are absolute.
                points[#points + 1] = { x = (p.worldX or 0) * 300 + p.posX, y = (p.worldY or 0) * 300 + p.posY }
            end
        end
    end
    return points
end

function Candidates.context()
    cache = cache or scan()
    local s = State.get()
    local ctx = { hearts = s.hearts, labs = s.labStations, safehouses = {}, playerBuilt = {}, spawnPoints = spawnPoints(), cfg = Config.get() }
    local houses = SafeHouse.getSafehouseList()
    for i = 0, houses:size() - 1 do
        local h = houses:get(i)
        ctx.safehouses[#ctx.safehouses + 1] = { x = h:getX(), y = h:getY(), w = h:getW(), h = h:getH() }
    end
    for i = 1, #cache.userBuilt do ctx.playerBuilt[i] = cache.userBuilt[i] end
    for _, p in pairs(s.built) do ctx.playerBuilt[#ctx.playerBuilt + 1] = p end
    return ctx
end

local function readLines(name)
    local lines, reader = {}, getFileReader(name, false)
    if not reader then return lines end
    local line = reader:readLine()
    while line do lines[#lines + 1] = line; line = reader:readLine() end
    reader:close()
    return lines
end

local function onMap(site) return getWorld():getMetaGrid():isValidSquare(site.x, site.y) end

local function matchesDefault(site)
    local grid = getWorld():getMetaGrid()
    local b = grid:getBuildingAt(site.x, site.y, 0) or grid:getBuildingAt(site.x, site.y) -- a bunker may share the spot
    return b ~= nil and (listHas(b:getRooms(), ROOMS.lab) or (site.kind == "heart" and listHas(b:getRooms(), ROOMS.heart3)))
end

-- "overlap" is the normal outcome for entries already in use, so it is not logged.
local function fromList(lines, kind, tier, ctx, check, source, extra)
    local sites, errors = Placement.parseLocations(lines)
    for i = 1, #errors do World.log(source .. ": cannot read line '" .. errors[i] .. "'") end
    for i = 1, #sites do
        local site = sites[i]
        if site.kind == kind and (kind == "lab" or site.tier == tier) then
            if not check(site) then World.log(source .. ": " .. kind .. " at " .. site.x .. "," .. site.y .. " is not on this map")
            else
                local ok, reason = Placement.isValid(site, ctx)
                if ok and (not extra or extra(site)) then return site end
                if not ok and reason ~= "overlap" then World.log(source .. ": " .. kind .. " at " .. site.x .. "," .. site.y .. " skipped (" .. reason .. ")") end
            end
        end
    end
    return nil
end

-- Every automatic site of that kind (shared tables: copy before changing).
function Candidates.all(kind, tier)
    cache = cache or scan()
    return cache[kind == "lab" and "lab" or "heart" .. tier]
end

-- extra(site, listed) is an optional additional filter. listed: the site comes from the admin file.
function Candidates.pick(kind, tier, extra)
    local ctx = Candidates.context()
    if kind == "lab" or tier == 3 then
        local site = fromList(readLines(Candidates.FILE), kind, tier, ctx, onMap, Candidates.FILE, extra and function(s) return extra(s, true) end)
            or fromList(DEFAULTS, kind, tier, ctx, matchesDefault, "base map list", extra)
        if site then return site end
    end
    local pool = Candidates.all(kind, tier)
    if extra then
        local filtered = {}
        for i = 1, #pool do if extra(pool[i]) then filtered[#filtered + 1] = pool[i] end end
        pool = filtered
    end
    return Placement.choose(pool, ctx, World.rng)
end

return Candidates
