-- Every tunable number of the mod. Sandbox options (SandboxVars.PlagueHearts) override these defaults.
-- Times are in-game minutes/days unless the name or comment says otherwise.
local Config = {}

-- Per tier: Config.get().tiers[n][key] <- sandbox option Tier<n><Key>
local TIER_DEFAULTS = {
    radius          = { 25, 40, 60 },
    sporeDensity    = { 1, 1.5, 2 },
    filterDrainMult = { 1, 1.2, 1.3 },       -- vanilla empties an oxygen tank in ~5.5 real minutes at 1
    popTarget       = { 12, 18, 25 },
    refillSeconds   = { 30, 25, 20 },       -- real seconds
    sprinterPct     = { 0, 10, 20 },
    toughnessMult   = { 1, 1.25, 1.5 },
    extraDamage     = { 0, 2, 4 },
    heartHP         = { 100, 250, 500 },
    waveSize        = { 6, 10, 14 },
    fragMin         = { 1, 2, 4 },
    fragMax         = { 2, 3, 5 },
    spitterChance   = { 0, 0.0667, 0.0625 }, -- T2 1/15; T3 1/8 shared with exploderChance
    exploderChance  = { 0, 0, 0.0625 },
}

local GLOBAL_DEFAULTS = {
    initialHearts = 10, tier3Count = 3, maxHearts = 20,
    evolveDays = 10, spreadDays = 7, spreadRadius = 300, tier3Spreads = false,
    contamRisePerMin = 8, contamFallPerMin = 2, deconFallPerMin = 40, -- per real minute
    infectAt100 = true,
    cureFragments = 5, cureNeedsStation = true,
    regenGraceMin = 30, regenPctPerHour = 10, heartHPPerPlayer = 0.35,
    exclusionRadius = 75, globalZombieCap = 75, zoneZombieCap = 40,
    spitRangeMin = 3, spitRangeMax = 10, spitCooldownS = 8, spitDamage = 8,
    acidPoolRadius = 2, acidPoolSeconds = 12, acidPoolDamage = 4, breachChance = 0.25,
    labStationsTarget = 4, participationWindowMin = 60, dissipateMin = 20,
}

local THRESHOLD_DEFAULTS = { 25, 50, 75, 100 }

-- Fixed on purpose: not worth a sandbox option.
Config.ACTIVE_MARGIN = 30           -- a heart is active when a player is within radius + this
Config.SPAWN_MIN_DIST = 15          -- zombies never appear closer than this to a player
Config.REFILL_BATCH = 3             -- zombies added per refill once a zone has been filled
Config.ATTACK_RANGE = 2
Config.ATTACK_MIN_INTERVAL_MS = 1000 -- faster blows are ignored; the attack action lands one every 1.5 s
-- A bullet does its weapon damage times this: pistol ~2.4, rifles ~4-5, shotgun ~5.5 per shot.
Config.SHOT_DAMAGE_MULT = 3
Config.SHOT_WIDTH = 1.3             -- tiles off the line of fire that still hit: the heart is drawn taller than its square
-- Explosives take their script ExplosionPower (pipe bomb 90, aerosol bomb 70) or, if they only burn, FireStartingEnergy
-- (flame trap 40, molotov 30), times this; down to half of it at the edge of the blast.
Config.BLAST_DAMAGE_MULT = 1
Config.BLAST_DELAY_MS = 300         -- so that the blast cannot burn the fragments the heart drops
Config.LAB_RANGE = 3
Config.LAB_MIN_SEPARATION = 500
Config.CURE_RANGE = 2
-- Share of a filter or tank used per real minute = its script UseDelta * this (the rate at which vanilla drains oxygen):
-- gas mask filter ~35 min, respirator filters ~17, rag ~3.5, oxygen tank ~5.5.
Config.DRAIN_PER_MIN = 2.88
Config.SPIT_RESOLVE_MS = 600
Config.SPIT_DODGE_DIST = 1.5
Config.CLUE_OFFSET = 40
Config.PLUME_RANGE = 80

Config.OUTFITS = {
    { "Generic01", "Generic02", "Generic03", "Generic04", "Generic05", "Tourist", "Student" },
    { "Generic01", "Generic03", "ConstructionWorker", "Mechanic", "MetalWorker", "Police", "PoliceState" },
    { "ArmyCamoGreen", "ArmyCamoGreen", "ArmyCamoDesert", "PrivateMilitia", "HazardSuit" },
}

-- Protective clothing by full type, for garments that the tag/body-location rules in GearAdapter miss
-- (other mods may add theirs: require "PlagueHearts/Config".GEAR_TYPES["Mod.Item"] = "fullBody").
-- Values: "mask", "gloves", "fullBody", "hazmat".
Config.GEAR_TYPES = {}

local function pascal(key) return key:sub(1, 1):upper() .. key:sub(2) end

local function read(name, default)
    local vars = SandboxVars and SandboxVars.PlagueHearts
    local value = vars and vars[name]
    if value == nil then return default end
    return value
end

function Config.get()
    local c = { tiers = {}, thresholds = {} }
    for tier = 1, 3 do
        local t = { outfits = Config.OUTFITS[tier] }
        for key, defaults in pairs(TIER_DEFAULTS) do
            t[key] = read("Tier" .. tier .. pascal(key), defaults[tier])
        end
        t.fragMax = math.max(t.fragMin, t.fragMax)
        c.tiers[tier] = t
    end
    for key, default in pairs(GLOBAL_DEFAULTS) do c[key] = read(pascal(key), default) end
    for i = 1, 4 do c.thresholds[i] = read("Threshold" .. i, THRESHOLD_DEFAULTS[i]) end
    return c
end

-- Flat list {name, default} of every sandbox option.
function Config.options()
    local list = {}
    for tier = 1, 3 do
        for key, defaults in pairs(TIER_DEFAULTS) do
            list[#list + 1] = { name = "Tier" .. tier .. pascal(key), default = defaults[tier] }
        end
    end
    for key, default in pairs(GLOBAL_DEFAULTS) do list[#list + 1] = { name = pascal(key), default = default } end
    for i = 1, 4 do list[#list + 1] = { name = "Threshold" .. i, default = THRESHOLD_DEFAULTS[i] } end
    return list
end

return Config
