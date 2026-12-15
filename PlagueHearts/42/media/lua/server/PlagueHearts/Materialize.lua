-- Turns hearts and lab stations (data) into world objects once their square is loaded. Data rules: a lost object is recreated.
local Drops = require "PlagueHearts/core/Drops"
local State = require "PlagueHearts/State"
local Candidates = require "PlagueHearts/Candidates"
local World = require "PlagueHearts/World"

local Materialize = {}

Materialize.HEART, Materialize.LAB, Materialize.CACHE = "PlagueHeart", "PlagueLab", "PlagueCache"
-- Vanilla tiles that players can neither pick up nor scrap (heart, lab). Clients draw the real heart over its tile (client/ZoneFX.lua).
local SPRITES = {
    PlagueHeart = "floors_burnt_01_1",
    PlagueLab = "location_community_medical_01_155",
    PlagueCache = "location_military_generic_01_0",
}
local SEARCH_RADIUS = 4
local BUILD_SCAN, BUILD_MIN = 40, 3
local RETRY_MS = 10 * 60 * 1000

function Materialize.find(sq, name, id)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o:getName() == name and o:getModData().ph_id == id then return o end
    end
    return nil
end

local function create(sq, name, id)
    local o = IsoObject.new(sq, SPRITES[name], name, false)
    o:getModData().ph_id = id
    if name == Materialize.CACHE then o:createContainersFromSpriteProperties() end
    return o
end

local CACHE_RADIUS = 2

local function spawnCache(heart)
    local sq = World.freeSquareNear(heart.x, heart.y, heart.z, CACHE_RADIUS, true) or World.square(heart.x, heart.y, heart.z)
    local cache = create(sq, Materialize.CACHE, heart.id)
    local container = cache:getContainer()
    if container then
        local loot = Drops.rollCache(heart.tier, World.rng)
        for i = 1, #loot do
            for _ = 1, loot[i].count do container:AddItem(loot[i].item) end
        end
        container:setExplored(true) -- or the game would add its own loot on top
        heart.cacheCount = container:getItems():size()
    end
    sq:transmitAddObjectToSquare(cache, -1)
    heart.cacheSpawned = true
end

-- The heart's cache, if it is still there.
function Materialize.cache(heart)
    local found
    for x = heart.x - CACHE_RADIUS, heart.x + CACHE_RADIUS do
        for y = heart.y - CACHE_RADIUS, heart.y + CACHE_RADIUS do
            local sq = World.square(x, y, heart.z)
            local cache = sq and Materialize.find(sq, Materialize.CACHE, heart.id)
            if cache then found = cache end
        end
    end
    return found
end

-- After evolving: anything taken from the cache means it was looted, and the new tier brings its own.
local function renewCache(heart)
    heart.renewCache = nil
    local cache = Materialize.cache(heart)
    local container = cache and cache:getContainer()
    if not container or container:getItems():size() < (heart.cacheCount or 0) then spawnCache(heart) end
end

-- Player builds made before the mod was installed are unknown until their area loads. Vanilla areas have
-- practically no IsoThumpable objects, so a few of them mean a base.
local function rememberOldBuilds(entity)
    local found = 0
    for x = entity.x - BUILD_SCAN, entity.x + BUILD_SCAN do
        for y = entity.y - BUILD_SCAN, entity.y + BUILD_SCAN do
            local sq = World.square(x, y, 0)
            local objects = sq and sq:getSpecialObjects()
            for i = 0, (objects and objects:size() or 0) - 1 do
                if instanceof(objects:get(i), "IsoThumpable") then
                    found = found + 1
                    if found >= BUILD_MIN then State.rememberBuild(x, y); return true end
                end
            end
        end
    end
    return false
end

local function moveTo(entity, site) entity.x, entity.y, entity.z = site.x, site.y, site.z or 0 end

local function place(entity, sq, name, tier)
    if Materialize.find(sq, name, entity.id) then
        entity.status = "materialized"
        return true
    end
    if entity.status == "latent" then
        if entity.retryAtMs and getTimestampMs() < entity.retryAtMs then return false end
        local nearBase = tier and not entity.forced and rememberOldBuilds(entity)
        local free = not nearBase and World.freeSquareNear(entity.x, entity.y, entity.z, SEARCH_RADIUS)
        if not free then
            local site = Candidates.pick(tier and "heart" or "lab", tier, function(s) return s.x ~= entity.x or s.y ~= entity.y end)
            World.log(name .. " " .. entity.id .. (nearBase and " is next to a player base at " or " has no room at ") .. entity.x .. "," .. entity.y .. (site and "; moved" or "; no other site"))
            if site then moveTo(entity, site) else entity.retryAtMs = getTimestampMs() + RETRY_MS end
            return false
        end
        sq = free
        moveTo(entity, { x = sq:getX(), y = sq:getY(), z = sq:getZ() })
    end
    sq:transmitAddObjectToSquare(create(sq, name, entity.id), -1)
    entity.status = "materialized"
    return true
end

local function at(entity, sq) return entity.x == sq:getX() and entity.y == sq:getY() and entity.z == sq:getZ() end

function Materialize.onSquareLoaded(sq)
    local s = State.get()
    for _, heart in pairs(s.hearts) do
        if at(heart, sq) then
            if heart.status == "destroyed" then Materialize.remove(heart)
            elseif place(heart, sq, Materialize.HEART, heart.tier) and not heart.cacheSpawned then
                heart.renewCache = nil
                spawnCache(heart)
            elseif heart.status == "materialized" and heart.renewCache then renewCache(heart) end
        end
    end
    for _, lab in pairs(s.labStations) do
        if at(lab, sq) then place(lab, sq, Materialize.LAB) end
    end
end

-- Removes the heart's object. Returns its square if loaded; until then the heart cannot be forgotten.
function Materialize.remove(heart)
    local sq = World.square(heart.x, heart.y, heart.z)
    local o = sq and Materialize.find(sq, Materialize.HEART, heart.id)
    if o then sq:transmitRemoveItemFromSquare(o) end
    if sq then heart.objectGone = true end
    return sq
end

-- ~1 s loop. Hearts and labs are a few dozen at most, so asking for their squares is much cheaper than
-- listening to LoadGridsquare, and by then the neighbouring squares are loaded too.
function Materialize.tick()
    local s = State.get()
    for _, group in ipairs({ s.hearts, s.labStations }) do
        local squares = {}
        for _, entity in pairs(group) do squares[#squares + 1] = World.square(entity.x, entity.y, entity.z) end
        for i = 1, #squares do Materialize.onSquareLoaded(squares[i]) end
    end
end

return Materialize
