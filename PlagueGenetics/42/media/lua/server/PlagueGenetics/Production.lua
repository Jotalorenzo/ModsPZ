-- The production station: once per in-game day it puts in its container what the base has unlocked, see core/Production.lua.
-- bases[id].producedDay = last day already paid; productionRest = halves left over.
-- A station whose place is not loaded is paid when it is again: up to Config productionMaxDays days, the rest is lost. Time does
-- not go by with the server off. The day a station is built (or rebuilt) pays nothing.
if isClient() then return end

local BaseEffects = require "PlagueGenetics/BaseEffects"
local BaseTable = require "PlagueGenetics/BaseTable"
local Config = require "PlagueGenetics/Config"
local Fixtures = require "PlagueGenetics/Fixtures"
local Init = require "PlagueGenetics/Init"
local Rules = require "PlagueGenetics/core/Production"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local Production = {}

local ITEMS = { compost = "Base.CompostBag", firewood = "Base.Firewood", scrap = "Base.ScrapMetal", cloth = "Base.RippedSheets",
    thread = "Base.Thread", parts = "Base.EngineParts" }

local function produce(id, today, cfg)
    local base = State.get().bases[id]
    local object, unknown = Fixtures.find(id, "station")
    if unknown then return end -- not loaded: the days wait
    local container = object and object:getContainer()
    if not container then base.producedDay = nil return end
    local days = Rules.owed(base.producedDay, today, cfg.productionMaxDays)
    base.producedDay = Rules.paidDay(base.producedDay, today) -- before anything that may fail: a day is never paid twice, nor one before it
    if days == 0 then return end
    base.productionRest = base.productionRest or {}
    local room = cfg.productionCap - container:getItems():size()
    local made = Rules.make(Rules.daily(BaseEffects.of(id)), days, room, base.productionRest)
    for i = 1, #made do
        for _ = 1, made[i].count do sendAddItemToContainer(container, container:AddItem(instanceItem(ITEMS[made[i].resource]))) end
    end
end

-- Asked for every hour: a day is paid in its first hour, or as soon as the station is loaded.
function Production.daily()
    local cfg, today = Config.get(), World.day()
    for _, at in ipairs(BaseTable.inUse()) do World.guard("the production of community " .. at.id, produce)(at.id, today, cfg) end
end

Init.onReady(function() Events.EveryHours.Add(World.guard("the production", Production.daily)) end)

return Production
