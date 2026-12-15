-- Every tunable number of the mod. Sandbox options (SandboxVars.PlagueGenetics) override these defaults.
-- Distances are tiles and days are in-game days. Chances and fractions here go from 0 to 1;
-- the numbers of perks, upgrades and mutations (VALUE_DEFAULTS) are percentages, see below.
local Config = {}

local GLOBAL_DEFAULTS = {
    pointsMultiplier = 1, halfShareFraction = 0.5, coreWeight = 5,
    mutationFragments = 3, mutationTissue = 1, maxMutations = 3,
    rejectionChance = 0.15, rejectionPermanentShare = 0.5, rejectionSicknessDays = 1,
    legacyFraction = 0.5, mutationPointValue = 8, legacyRespawnRadius = 40,
    superiorToughnessMult = 1.5, superiorDamageMult = 1.25, -- of a normal zombie; a PlagueHearts Tier 3 has 1.5 toughness
    superiorNightRange = 20,    -- tiles at which one with the plague eyes finds people in the dark, before mut_eyes_zombie
    baseRadius = 40, tableRange = 3, -- how far from the table of the base it can be used
    productionCap = 100,        -- items in the station's container; production stops there
    productionMaxDays = 3,      -- days the station can owe while its place is not loaded; the rest is lost
    stationCapacity = 50,       -- weight that players can put in the station
    repairZombieDistance = 20,  -- no repair of what has a zombie this near
    areaMargin = 10,            -- the border of the area is seen from this far outside it (tiles)
    areaAlpha = 22,             -- opacity of that border (percent)
    alertGap = 60,              -- seconds between two early warnings to the same base; what happens meanwhile is told together
    radarListMax = 8,           -- hearts the radar of the table window lists
    injectRange = 2, labRange = 3,
    instinctRadius = 15, sensePlagueRadius = 300, sensePlagueJitter = 40,
    logSize = 50,
}

-- Lists, one option per position: Config.get()[key][i] <- sandbox option <option><i>
local LIST_DEFAULTS = {
    participantPoints = { option = "ParticipantPointsT", values = { 2, 4, 8 } },       -- by heart tier
    corePoints        = { option = "CorePointsT",        values = { 2, 4, 10 } },      -- by heart tier
    tissuePerTier     = { option = "TissuePerTierT",     values = { 0, 1, 2 } },       -- by heart tier
    levelCosts        = { option = "LevelCost",          values = { 1, 2, 3, 4, 5 } }, -- by level, both trees
    levelTierReq      = { option = "LevelTierReq",       values = { 0, 0, 2, 3, 3 } }, -- by level, both trees
    radarRadius       = { option = "RadarRadius",        values = { 500, 1000 } },     -- field lab levels 1 and 5
}

-- Config.get().values[key] <- sandbox option in PascalCase (res_lungs1 -> ResLungs1).
-- The key is the id of the perk, upgrade, mutation or rejection effect in Catalog; a second number is <id>_<what>.
-- Unit: percentage, always positive (15 = 15 %); Catalog says whether it adds or takes away (`op`).
-- The exceptions, plain amounts, say so in their comment.
local VALUE_DEFAULTS = {
    -- Resistance
    res_lungs1 = 15, res_filters = 25, res_skin = 20, res_lungs2 = 30, res_decon = 100,
    -- Body
    body_wind = 10,
    body_carry1 = 2, body_carry2 = 2,               -- weight units
    -- Craft
    craft_forager = 25, craft_artisan1 = 10, craft_hands = 25, craft_artisan2 = 20,
    craft_master = 30, craft_master_speed = 20,
    -- Combat
    com_specialty1 = 25, com_heart1 = 15, com_specialty2 = 10, com_heart2 = 30,
    com_specialty3 = 20, com_specialty3_wear = 25,
    -- Survival
    sur_heal = 15, sur_stomach = 15, sur_hide = 25,
    sur_defenses = 50, sur_defenses_food = 50,
    sur_medic = 25, sur_medic_xp = 25,

    -- Base: crops
    crops1 = 15, crops2 = 20, crops3 = 30, crops4 = 40,
    -- Base: production. Items per in-game day, except production4 and production5 (percentages)
    production1 = 1, production1_firewood = 4,
    production2 = 4,
    production3 = 4, production3_thread = 1,
    production4 = 50,
    production5 = 100, production5_parts = 2,
    -- Base: workshop
    workshop1 = 10, workshop2 = 20, workshop3 = 20, workshop4 = 35, workshop5 = 30,
    -- Base: defenses (defense4 and defense5_repair: percentage of full health per in-game hour)
    defense1 = 25, defense2 = 50, defense3 = 75, defense4 = 2, defense5 = 100, defense5_repair = 5,
    -- Base: services
    services1 = 15, services2 = 50, services3 = 30, services4 = 100,
    services5 = 400,                                -- litres; a vanilla rain collector holds 400 to 600
    -- Base: field lab (its radar uses radarRadius)
    fieldlab2 = 25,

    -- Mutations
    mut_muscle = 8,                                 -- weight units
    mut_muscle_hunger = 30, mut_muscle_zombie = 25,
    mut_heart = 40, mut_heart_drain = 25, mut_heart_panic = 50,
    mut_skin = 50, mut_skin_speed = 10, mut_skin_noise = 30, mut_skin_zombie = 25,
    mut_blood = 80, mut_blood_heal = 50, mut_blood_thirst = 75,
    mut_eyes = 100, mut_eyes_day = 25, mut_eyes_zombie = 50,
    mut_lungs = 90,
    mut_lungs_cough = 60,                           -- average in-game minutes between coughs
    mut_lungs_noise = 12,                           -- tiles at which zombies hear one
    mut_metabolism = 100, mut_metabolism_hunger = 60,

    -- Rejection effects
    rej_vision = 20, rej_tremor = 15, rej_skin = 25, rej_stomach = 50, sickness_regen = 50, sickness_drain = 50,
    sickness_nausea = 60, -- of 100: 50 is the "nauseous" moodle; near 90 the game would take health away
}

-- baseRadius -> BaseRadius, res_lungs1 -> ResLungs1
local function pascal(key)
    local name = ""
    for word in key:gmatch("[^_]+") do name = name .. word:sub(1, 1):upper() .. word:sub(2) end
    return name
end

local function read(name, default)
    local vars = SandboxVars and SandboxVars.PlagueGenetics
    local value = vars and vars[name]
    if value == nil then return default end
    return value
end

function Config.get()
    local c = { values = {} }
    for key, default in pairs(GLOBAL_DEFAULTS) do c[key] = read(pascal(key), default) end
    for key, list in pairs(LIST_DEFAULTS) do
        c[key] = {}
        for i = 1, #list.values do c[key][i] = read(list.option .. i, list.values[i]) end
    end
    for key, default in pairs(VALUE_DEFAULTS) do c.values[key] = read(pascal(key), default) end
    return c
end

-- Flat list {name, default} of every sandbox option.
function Config.options()
    local options = {}
    for key, default in pairs(GLOBAL_DEFAULTS) do options[#options + 1] = { name = pascal(key), default = default } end
    for _, list in pairs(LIST_DEFAULTS) do
        for i = 1, #list.values do options[#options + 1] = { name = list.option .. i, default = list.values[i] } end
    end
    for key, default in pairs(VALUE_DEFAULTS) do options[#options + 1] = { name = pascal(key), default = default } end
    return options
end

return Config
