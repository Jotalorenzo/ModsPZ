-- First-run setup and periodic loops.
if isClient() then return end

local AbilitiesServer = require "PlagueHearts/AbilitiesServer"
local Candidates = require "PlagueHearts/Candidates"
local Config = require "PlagueHearts/Config"
local HeartCombat = require "PlagueHearts/HeartCombat"
local LabStations = require "PlagueHearts/LabStations"
local LifecycleServer = require "PlagueHearts/LifecycleServer"
local Materialize = require "PlagueHearts/Materialize"
local Spawner = require "PlagueHearts/Spawner"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"
local Zones = require "PlagueHearts/Zones"
require "PlagueHearts/Commands"
require "PlagueHearts/Admin"

local Init = {}

local TIER1_PCT = 70 -- of the initial tier 1/2 hearts

-- Runs the first time the server loads the mod, whatever the age of the world.
function Init.setup()
    local s = State.get()
    if s.initialized then return end
    local cfg = Config.get()
    for _ = 1, cfg.tier3Count do
        local site = Candidates.pick("heart", 3)
        if site then State.newHeart(site) end
    end
    for _ = 1, cfg.initialHearts do
        local tier = World.rng(1, 100) <= TIER1_PCT and 1 or 2
        local site = Candidates.pick("heart", tier) or Candidates.pick("heart", 3 - tier)
        if site then State.newHeart(site) end
    end
    LabStations.placeAll()
    s.initialized = true
    World.log("world set up with " .. State.countAlive() .. " hearts")
end

-- Real-time loops, all driven from OnTick. fn runs every `everyMs`.
local loops = {}
function Init.every(everyMs, name, fn) loops[#loops + 1] = { every = everyMs, next = 0, fn = World.guard(name, fn) } end

local ready = false

local function onTick()
    if not ready then return end
    local now = getTimestampMs()
    for i = 1, #loops do
        local loop = loops[i]
        if now >= loop.next then
            loop.next = now + loop.every
            loop.fn()
        end
    end
end

local function start()
    if ready then return end
    World.guard("setup", Init.setup)()
    ready = true
    World.log("loaded (server)")
end

local function hookBuilding()
    if not ISBuildIsoEntity or not ISBuildIsoEntity.create then return end
    local original = ISBuildIsoEntity.create
    function ISBuildIsoEntity:create(x, y, ...)
        World.guard("rememberBuild", State.rememberBuild)(x, y)
        return original(self, x, y, ...)
    end
end

Init.every(1000, "materialize", Materialize.tick)
Init.every(Zones.PERIOD_MS, "zones", Zones.tick)
Init.every(1000, "spawner", Spawner.tick)
Init.every(1000, "abilities", AbilitiesServer.tick)
Init.every(200, "spits", AbilitiesServer.resolve)
Init.every(200, "blasts", HeartCombat.resolveBlasts)
Init.every(10000, "hearts", HeartCombat.tick)
Init.every(10000, "lifecycle", LifecycleServer.tick)

Events.OnServerStarted.Add(start)
Events.OnGameStart.Add(function() if not isServer() then start() end end) -- single player
Events.OnGameTimeLoaded.Add(hookBuilding)
Events.OnTick.Add(onTick)

return Init
