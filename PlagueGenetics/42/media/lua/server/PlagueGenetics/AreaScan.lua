-- Goes through the objects of the areas of the bases a few chunks per tick, once per in-game hour and when an effect on objects
-- changes, so that a whole area never falls on one tick. Structures and Services say what to do with each object.
-- An object may keep a change made by an effect (more health...) after the effect is over: the table is gone, the safehouse was
-- given up, the area is smaller. That is why State.areas[x,y] = {x, y, radius} remembers each place worked on, and it is gone through
-- until it has been seen whole without a base.
-- Only "special" objects are looked at (doors, windows, barricades, generators, everything that is built): the rest of the map has
-- nothing for anybody.
if isClient() then return end

local BaseEffects = require "PlagueGenetics/BaseEffects"
local BaseTable = require "PlagueGenetics/BaseTable"
local Config = require "PlagueGenetics/Config"
local Init = require "PlagueGenetics/Init"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local AreaScan = {}

local CHUNK = 8            -- tiles of a side of a chunk, fixed by the game
local CHUNKS_PER_TICK = 4

local visitors = {}
-- fn(object, e, hours, id) for each object. e: the effects there (read only), nil outside every area, when whatever was done to it has to
-- be undone. hours: in-game hours since the last hourly pass, 0 in the other ones: fn must be able to run again without adding up.
function AreaScan.onObject(name, fn) visitors[#visitors + 1] = World.guard(name, fn) end

local openers = {}
function AreaScan.beforePass(fn) openers[#openers + 1] = fn end

-- Also for what has just been built, so that it does not wait for the next pass.
function AreaScan.visit(square, hours)
    local objects = square:getSpecialObjects()
    if objects:size() == 0 then return end
    local e, id = BaseEffects.at(square:getX(), square:getY())
    local list = {} -- a visitor may take an object out of the square
    for i = 0, objects:size() - 1 do list[i + 1] = objects:get(i) end
    for i = 1, #list do
        for v = 1, #visitors do visitors[v](list[i], e, hours or 0, id) end
    end
end

-- ---- A pass ----

local pass = nil   -- {chunks = list of {cx, cy, areas = keys}, next, hours, missing = {[key] = true}, tables = {[key] = true}}
local waiting = nil -- hours of the pass that was asked for while another one was running

local function chunksOf(areas)
    local chunks, at = {}, {}
    for key, area in pairs(areas) do
        local r = area.radius
        for cx = math.floor((area.x - r) / CHUNK), math.floor((area.x + r) / CHUNK) do
            for cy = math.floor((area.y - r) / CHUNK), math.floor((area.y + r) / CHUNK) do
                -- the tile of the chunk nearest to the table
                local dx = math.max(cx * CHUNK - area.x, 0, area.x - cx * CHUNK - CHUNK + 1)
                local dy = math.max(cy * CHUNK - area.y, 0, area.y - cy * CHUNK - CHUNK + 1)
                if dx * dx + dy * dy <= r * r then
                    local id = cx .. "," .. cy
                    if not at[id] then
                        at[id] = { cx = cx, cy = cy, areas = {} }
                        chunks[#chunks + 1] = at[id]
                    end
                    table.insert(at[id].areas, key)
                end
            end
        end
    end
    return chunks
end

-- hours: see onObject.
function AreaScan.start(hours)
    if pass then waiting = (waiting or 0) + hours return end
    local s, cfg, tables = State.get(), Config.get(), {}
    s.areas = s.areas or {}
    for _, at in ipairs(BaseTable.inUse()) do
        local key = at.x .. "," .. at.y
        local old = s.areas[key]
        s.areas[key] = { x = at.x, y = at.y, radius = math.max(cfg.baseRadius, old and old.radius or 0) }
        tables[key] = true
    end
    local chunks = chunksOf(s.areas)
    if #chunks == 0 then return end
    pass = { chunks = chunks, next = 1, hours = hours, missing = {}, tables = tables, radius = cfg.baseRadius }
    for i = 1, #openers do openers[i]() end
end

local function visitChunk(entry)
    local chunk = getCell():getChunkForGridSquare(entry.cx * CHUNK, entry.cy * CHUNK, 0)
    if not chunk then
        for _, key in ipairs(entry.areas) do pass.missing[key] = true end
        return
    end
    for z = chunk:getMinLevel(), chunk:getMaxLevel() do
        for x = 0, CHUNK - 1 do
            for y = 0, CHUNK - 1 do
                local square = chunk:getGridSquare(x, y, z)
                if square then AreaScan.visit(square, pass.hours) end
            end
        end
    end
end

local function finish()
    local areas = State.get().areas
    for key, area in pairs(areas) do
        if not pass.missing[key] then areas[key] = pass.tables[key] and { x = area.x, y = area.y, radius = pass.radius } or nil end
    end
    pass = nil
    if waiting then
        local hours = waiting
        waiting = nil
        AreaScan.start(hours)
    end
end

function AreaScan.tick()
    if not pass then return end
    for _ = 1, CHUNKS_PER_TICK do
        local entry = pass.chunks[pass.next]
        if not entry then return finish() end
        pass.next = pass.next + 1
        visitChunk(entry)
    end
end

-- ---- When ----

-- What the objects depend on. Another text: they have to be looked at now.
local function signature()
    local text = tostring(Config.get().baseRadius)
    for _, at in ipairs(BaseTable.inUse()) do
        local e = BaseEffects.of(at.id)
        text = text .. "|" .. table.concat({ at.x, at.y, e.structureHealth, e.generatorFuel, e.rainCollector, e.waterReserve }, " ")
    end
    return text
end

local known = nil
PlayerEffects.afterPass("the areas of the bases", function()
    local now = signature()
    if now ~= known then
        known = now
        AreaScan.start(0)
    end
end)

Init.onReady(function()
    Events.OnTick.Add(World.guard("the pass over the areas", AreaScan.tick))
    Events.EveryHours.Add(World.guard("the pass of each hour", function() AreaScan.start(1) end))
end)

return AreaScan
