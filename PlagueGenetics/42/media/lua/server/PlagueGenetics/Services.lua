-- Services of a base: generators that burn less, rain collectors that take in more and the water reserve.
if isClient() then return end

local AreaScan = require "PlagueGenetics/AreaScan"
local Effects = require "PlagueGenetics/core/Effects"
local FixtureObject = require "PlagueGenetics/FixtureObject"

-- The game burns the fuel of each hour at once, also that of the hours a generator spent not loaded. Part of what went down since
-- the last look comes back. The fuel seen then is kept in the generator: modData.pg_fuel. Empty is empty: it has already stopped.
local function generator(object, e)
    local mult, data = e and e.generatorFuel or 1, object:hasModData() and object:getModData()
    if mult == 1 then
        if data and data.pg_fuel then data.pg_fuel = nil end
        return
    end
    data = object:getModData()
    local now = object:getFuel()
    local fixed = Effects.correct(data.pg_fuel, now, mult, -1, 0, object:getMaxFuel())
    if fixed ~= now then object:setFuel(fixed) end
    data.pg_fuel = object:getFuel()
end

-- How fast a collector fills is a number of its own that the game saves. modData.pg_rain = {base = the game's, set = what this mod left}.
-- If it is no longer what was left there, the object is another one (a lid was opened) and the marks do not count.
local function collector(object, fluids, times)
    local data, now = object:hasModData() and object:getModData(), fluids:getRainCatcher()
    local marks = data and data.pg_rain
    if marks and math.abs(marks.set - now) > 0.0001 then marks = nil end
    local base = marks and marks.base or now
    if base <= 0 then return end
    if math.abs(base * times - now) > 0.0001 then fluids:setRainCatcher(base * times) end
    if times ~= 1 then object:getModData().pg_rain = { base = base, set = base * times }
    elseif data and data.pg_rain then data.pg_rain = nil end
end

AreaScan.onObject("services", function(object, e)
    if instanceof(object, "IsoGenerator") then return generator(object, e) end
    local fluids = object:getFluidContainer()
    if not fluids then return end
    local times = e and e.rainCollector or 1
    if FixtureObject.kindOf(object) == "reserve" then
        local litres = e and e.waterReserve or 0
        if litres > 0 and fluids:getCapacity() ~= litres then fluids:setCapacity(litres) end
        if litres == 0 then times = 0 end -- without its base it keeps its water and does not fill again
    end
    collector(object, fluids, times)
end)
