-- Defenses of a base: more health for walls, fences, doors and barricades of the area, and their slow repair.
-- Each object remembers how many times its health is multiplied now, so a new level, a lost table or a restart only moves it from
-- that multiplier to the right one, keeping the proportion of the damage, and the same pass twice changes nothing.
--   IsoThumpable (what is built)   has a maximum that can be changed: modData.pg_base = the game's, pg_mult
--   IsoDoor (doors of the map)     its maximum cannot be changed, but its health may go over it: modData.pg_mult
--   IsoBarricade                   the same, and the game does not save its modData: modData.pg_barricade1 (pg_barricade2: the other
--                                  side) of what it covers. Lua reads the planks only as an average, so they are taken off and put back.
-- The walls of the map have no health in the game: nothing breaks them.
if isClient() then return end

local AreaScan = require "PlagueGenetics/AreaScan"
local BaseEffects = require "PlagueGenetics/BaseEffects"
local Config = require "PlagueGenetics/Config"
local Init = require "PlagueGenetics/Init"
local Structure = require "PlagueGenetics/core/Structure"
local World = require "PlagueGenetics/World"

local Structures = {}

local PLANK = 1000      -- health of a new plank, as in the game
local SAVED_MOST = 32000 -- the game saves the health of a barricade in 16 bits

-- ---- Zombies ----

-- The game's list is only gone through when something damaged turns up, once per pass.
local near = nil
AreaScan.beforePass(function() near = nil end)

local function zombieNear(x, y, distance)
    if not near then
        near = {}
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local zombie = list:get(i)
            near[i + 1] = { zombie:getX(), zombie:getY() }
        end
    end
    for i = 1, #near do
        if (near[i][1] - x) ^ 2 + (near[i][2] - y) ^ 2 <= distance * distance then return true end
    end
    return false
end

local function repaired(object, health, full, e, hours)
    if not e or e.structureRepair == 0 or hours == 0 or health >= full then return health end
    local square = object:getSquare()
    if zombieNear(square:getX(), square:getY(), Config.get().repairZombieDistance) then return health end
    return Structure.repair(health, full, e.structureRepair, hours)
end

-- ---- What is built ----

local EDGES = { "collideN", "collideW", "HoppableN", "HoppableW", "TallHoppableN", "TallHoppableW", "WindowN", "WindowW" }

-- Furniture and containers are not defenses.
local function isDefense(object)
    if object:isDoor() or object:isDoorFrame() then return true end
    local properties = object:getProperties()
    for i = 1, #EDGES do if properties:has(IsoFlagType[EDGES[i]]) then return true end end
    return false
end

-- The multiplier of an object and the maximum of the game, from its modData. The marks of another object (the one it was made
-- from, a copy) do not fit its maximum and are ignored.
local function marksOf(object)
    local data = object:hasModData() and object:getModData()
    local base, mult = data and data.pg_base, data and data.pg_mult
    if base and mult and math.floor(base * mult + 0.5) == object:getMaxHealth() then return base, mult end
    return object:getMaxHealth(), 1
end

local function built(object, e, hours)
    if not isDefense(object) then return end
    local target, base, mult = e and e.structureHealth or 1, marksOf(object)
    local full, health = object:getMaxHealth(), object:getHealth()
    if mult ~= target then
        local new = math.floor(base * target + 0.5)
        health = Structure.rescale(health, full, new)
        full = new
        object:setMaxHealth(full)
        local data = object:getModData()
        data.pg_base, data.pg_mult = target ~= 1 and base or nil, target ~= 1 and target or nil
    end
    health = repaired(object, health, full, e, hours)
    if health ~= object:getHealth() then object:setHealth(health) end -- tells the clients by itself
end

-- ---- Doors of the map ----

local function mapDoor(object, e, hours)
    local data = object:hasModData() and object:getModData()
    local target, mult, health = e and e.structureHealth or 1, data and data.pg_mult or 1, object:getHealth()
    local new = health
    if mult ~= target then
        new = Structure.rescale(health, mult, target)
        object:getModData().pg_mult = target ~= 1 and target or nil
    end
    new = repaired(object, new, math.floor(object:getMaxHealth() * target), e, hours)
    if new ~= health then
        object:setHealth(new)
        object:sync() -- a client sends back the health it knows when it uses the door
    end
end

-- ---- Barricades ----

-- The only way to more health than the game's maximum: damage below zero, to the plank that receives the blows.
local function give(barricade, health) barricade:Damage(-health) end

-- Multiplies by `times` whatever the barricade is made of.
local function scaleBarricade(barricade, times)
    local function scaled(health) return math.min(SAVED_MOST, Structure.rescale(health, 1, times)) end
    if barricade:isMetal() or barricade:isMetalBar() then
        return give(barricade, scaled(barricade:getHealth()) - barricade:getHealth())
    end
    local planks = {}
    local count = barricade:getNumPlanks()
    local all = barricade:getHealth() * count
    for i = count, 1, -1 do
        barricade:Damage(SAVED_MOST * 2)
        local rest = barricade:getHealth() * (i - 1)
        planks[i], all = math.max(1, all - rest), rest
    end
    for i = 1, count do
        barricade:addPlank(nil, nil)
        give(barricade, scaled(planks[i]) - PLANK)
    end
end

-- What has been repaired goes to the plank that receives the blows.
local function repairBarricade(barricade, mult, e, hours)
    local pieces = math.max(1, barricade:getNumPlanks())
    local health = barricade:getHealth() * pieces -- both are those of one plank
    local new = repaired(barricade, health, math.floor(barricade:getMaxHealth() * pieces * mult), e, hours)
    if new > health then give(barricade, new - health) end
end

local SIDES = { { "getBarricadeOnSameSquare", "pg_barricade1" }, { "getBarricadeOnOppositeSquare", "pg_barricade2" } }

local function barricades(object, e, hours)
    local target = e and e.structureHealth or 1
    for i = 1, 2 do
        local barricade, mark = object[SIDES[i][1]](object), SIDES[i][2]
        local mult = object:hasModData() and object:getModData()[mark] or 1
        if not barricade then
            if mult ~= 1 then object:getModData()[mark] = nil end
        else
            if mult ~= target then
                scaleBarricade(barricade, target / mult)
                object:getModData()[mark] = target ~= 1 and target or nil
            end
            repairBarricade(barricade, target, e, hours)
        end
    end
end

AreaScan.onObject("defenses", function(object, e, hours)
    if instanceof(object, "IsoThumpable") then built(object, e, hours)
    elseif instanceof(object, "IsoDoor") then mapDoor(object, e, hours)
    elseif not instanceof(object, "IsoWindow") then return end
    barricades(object, e, hours)
end)

-- ---- Barricading and picking up ----

-- The mark of a side belongs to the barricade that was there: a new one starts from the health of the game, and a plank added to
-- one that is already stronger gets its part at once.
local function barricading(original, self, ...)
    local object = self.item
    local function read()
        local side = nil
        local barricade = object and object:getBarricadeForCharacter(self.character)
        for i = 1, 2 do if barricade and object[SIDES[i][1]](object) == barricade then side = i end end
        return barricade, side, barricade and barricade:getNumPlanks() or 0, barricade and barricade:getHealth() or 0
    end
    local _, _, planks, health = read()
    local result = original(self, ...)
    local barricade, side, now, average = read()
    if not side then return result end
    local mark = SIDES[side][2]
    local mult = object:hasModData() and object:getModData()[mark] or 1
    if planks == 0 or now == 0 then
        if mult ~= 1 then object:getModData()[mark] = nil end
    elseif now > planks and mult ~= 1 then
        give(barricade, Structure.rescale(average * now - health * planks, 1, mult) - (average * now - health * planks))
    end
    AreaScan.visit(object:getSquare())
    return result
end

-- What is picked up leaves with the health of the game: where it is put next may be outside every area.
local function picking(original, self, saved, object)
    original(self, saved, object)
    local base, mult = marksOf(object)
    if mult == 1 then return end
    saved.maxHealth, saved.health = base, Structure.rescale(object:getHealth(), object:getMaxHealth(), base)
    if saved.modData then saved.modData.pg_base, saved.modData.pg_mult = nil, nil end
end

Init.onReady(function()
    World.wrap("ISBarricadeAction", "complete", barricading)
    World.wrap("ISMoveableSpriteProps", "saveThumpableParameters", picking)
end)

return Structures
