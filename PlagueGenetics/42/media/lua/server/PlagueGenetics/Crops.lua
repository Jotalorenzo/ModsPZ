-- Crops of a base. All of farming runs in the Lua of the server (SFarmingSystem), also for the plants that are not loaded.
--   growth     each hour brings the next stage of a plant that is still growing closer by the extra part of an hour. A plant that can
--              be harvested is left alone: from there on the next stages are going to seed and rotting
--   yield      a share more in the number the game rolls once for each harvest
--   mutated    no disease takes hold, and no month or cold is a bad one
if isClient() then return end

local BaseEffects = require "PlagueGenetics/BaseEffects"
local Init = require "PlagueGenetics/Init"
local World = require "PlagueGenetics/World"

local Crops = {}

local DISEASES = { "mildewLvl", "aphidLvl", "fliesLvl", "slugsLvl" }

local function effectsOf(plant) return BaseEffects.at(plant.x, plant.y) end

local function cure(plant, e)
    local changed = false
    if e.cropDisease then
        local flies = plant:hasVisibleFlies()
        for i = 1, #DISEASES do
            if plant[DISEASES[i]] > 0 then plant[DISEASES[i]], changed = 0, true end
        end
        if flies and plant:getSquare() then plant:getSquare():setHasFlies(false) end
    end
    -- "Cursed" is how the game marks a plant sown or caught out of its season.
    if e.cropOffSeason and plant.cursed then plant.cursed, changed = false, true end
    if changed then plant:saveData() end
end

function Crops.hourly()
    local system = SFarmingSystem.instance
    for i = 1, system:getLuaObjectCount() do
        local plant = system:getLuaObjectByIndex(i)
        local e = plant and plant.state == "seeded" and effectsOf(plant)
        if e then
            if e.cropGrowth ~= 1 and plant.nextGrowing and not plant.hasVegetable then
                plant.nextGrowing = plant.nextGrowing - (e.cropGrowth - 1)
            end
            cure(plant, e)
        end
    end
end

-- The extra part is rolled when it is not a whole number.
local function withBonus(amount, plant)
    local e = plant and plant.x and effectsOf(plant)
    if not e or e.cropYield == 1 or amount <= 0 then return amount end
    local more = amount * e.cropYield
    local whole = math.floor(more)
    return whole + (World.random() < more - whole and 1 or 0)
end

-- answer: what the method says for a plant with that switch, instead of what the game says.
local function override(method, switch, answer)
    World.wrap("SPlantGlobalObject", method, function(original, plant, ...)
        local e = plant.x and effectsOf(plant)
        if e and e[switch] then return answer end
        return original(plant, ...)
    end)
end

Init.onReady(function()
    local roll = getVegetablesNumber -- only called by SFarmingSystem:harvest, once
    if roll then
        getVegetablesNumber = function(min, max, minAllowed, maxAllowed, plant, skill)
            return withBonus(roll(min, max, minAllowed, maxAllowed, plant, skill), plant)
        end
    end
    for _, disease in ipairs { "mildew", "aphid", "flies", "slugs" } do override(disease, "cropDisease", nil) end
    override("isBadMonth", "cropOffSeason", false)
    override("isRiskMonth", "cropOffSeason", false)
    override("isSowMonth", "cropOffSeason", true)
    override("isColdHardy", "cropOffSeason", true)
    Events.EveryHours.Add(World.guard("the crops of the bases", Crops.hourly))
end)

return Crops
