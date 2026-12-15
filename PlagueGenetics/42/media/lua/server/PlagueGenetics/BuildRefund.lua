-- Materials back when building (amendment A13). Only for what is built through ISBuildIsoEntity, and never more than was spent:
--   what comes back is taken off the list of materials that the object keeps (its "need:", which the game turns into
--   getBuildMaterials and saves), and that list is all it can give when it is taken apart or destroyed;
--   the object is marked (modData.pg_refunded), because the furniture tool of the game gives other things instead of that list, so
--   for marked objects it is made to follow it; whatever is built over a marked object (the next stage of a wall) is marked too.
-- Nothing comes back for what has a way of giving materials that Lua cannot hold: several tiles, furniture that can be picked up,
-- fences that break into pieces, floors of earth, objects whose own code changes them. Nor if the building fails, or for who builds for free.
if isClient() then return end

local ActionEffects = require "PlagueGenetics/ActionEffects"
local AreaScan = require "PlagueGenetics/AreaScan"
local Init = require "PlagueGenetics/Init"
local World = require "PlagueGenetics/World"

local MARK = "pg_refunded"
local SCRAP_CHANCE = 0.8 -- of each material, the one of the game (chancePerRoll = 80)

-- Code of the game's buildings that leaves the object as it is. Read in 42.22.2. Any other may hand things over or replace it.
local KNOWN_CODE = {}
for _, name in ipairs { "floor", "door", "doorFrame", "doorFrameCanBePlastered", "fenceOrWall", "fenceOrWallCanBePlastered",
    "canBePlastered", "windowFrame", "windowFrameCanBePlastered" } do KNOWN_CODE["BuildRecipeCode." .. name .. ".OnCreate"] = true end

local function canRefund(building)
    if not building.buildPanelLogic or building.character:isBuildCheat() then return false end
    local script, face = building.objectInfo:getScript(), building:getFace()
    if script:isProp() or script:getOnCreate() and not KNOWN_CODE[script:getOnCreate()] then return false end
    if not face or face:getWidth() ~= 1 or face:getHeight() ~= 1 or face:getzLayers() ~= 1 then return false end
    local sprite = face:getTileInfo(0, 0, 0):getSpriteName()
    local props = ISMoveableSpriteProps.new(getSprite(sprite))
    if props.isMoveable or BrokenFences.getInstance():isBreakableSprite(sprite) then return false end
    return props.canScrap or not getSprite(sprite):getProperties():has(IsoFlagType.solidfloor) -- earth, sand and gravel are dug up
end

-- The materials that come back, already taken off the ones the object will remember. {} for none.
local function takeOff(building, x, y)
    if not canRefund(building) then return {} end
    local rolled, back = ActionEffects.roll(building.character, building.buildPanelLogic:getRecipeDataInProgress(), x, y, true), {}
    for i = 1, #rolled do
        local key = "need:" .. rolled[i]
        local count = building.modData[key]
        if count and count >= 1 then
            building.modData[key] = count > 1 and count - 1 or nil -- a 0 would still give one
            back[#back + 1] = rolled[i]
        end
    end
    if #back > 0 then building.modData[MARK] = true end
    return back
end

local function isMarked(object) return object:hasModData() and object:getModData()[MARK] == true end

-- {[object] = marked} of what is built on that square.
local function thumpablesOn(x, y, z)
    local found, square = {}, World.square(x, y, z)
    local objects = square and square:getSpecialObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local object = objects:get(i)
        if instanceof(object, "IsoThumpable") then found[object] = isMarked(object) end
    end
    return found
end

local function finish(building, x, y, z, before, back)
    local after, replaced, new = thumpablesOn(x, y, z), false, {}
    for object, marked in pairs(before) do if marked and after[object] == nil then replaced = true end end
    for object in pairs(after) do if before[object] == nil then new[#new + 1] = object end end
    if replaced then for i = 1, #new do new[i]:getModData()[MARK] = true end end
    if #back > 0 and new[1] then ActionEffects.giveBack(building.character, back) end
    if new[1] then AreaScan.visit(new[1]:getSquare()) end
end

local function creating(original, building, x, y, z, ...)
    local before, back = thumpablesOn(x, y, z), {}
    local class = building.updateModData
    -- Between spending the materials and making the object: the only moment when both lists are known.
    building.updateModData = function(self)
        class(self)
        World.guard("materials back when building", function() back = takeOff(self, x, y) end)()
    end
    local result = original(building, x, y, z, ...)
    building.updateModData = nil
    World.guard("what has been built", finish)(building, x, y, z, before, back)
    return result
end

-- ---- Taking apart ----

local function scrapping(original, self, character, definition, square, object, ...)
    if not object or not instanceof(object, "IsoThumpable") or not isMarked(object) then
        return original(self, character, definition, square, object, ...)
    end
    local materials, usable = object:getBuildMaterials(), {}
    local types = {}
    for fullType in pairs(materials) do types[#types + 1] = fullType end
    for i = 1, #types do
        for _ = 1, tonumber(materials[types[i]]) do
            if World.random() < SCRAP_CHANCE then usable[#usable + 1] = types[i] end
        end
        materials[types[i]] = nil -- the floor of the ground is not removed, it only changes its look
    end
    self.getScrapItemsList = function() return { usable = usable, unusable = {} } end
    local added = original(self, character, definition, square, object, ...)
    self.getScrapItemsList = nil
    return added
end

Init.onReady(function()
    World.wrap("ISBuildIsoEntity", "create", creating)
    World.wrap("ISMoveableSpriteProps", "scrapObjectInternal", scrapping)
end)
