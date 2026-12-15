-- What each perk, base upgrade, mutation and rejection effect does, as data. No numbers here: they live in Config.
--
-- Entry: { id, level, effects = {...}, replaces = {ids}, minApi = n }
--   replaces: while this entry is owned, the effects of those entries are ignored.
--   minApi: needs that version of the PlagueHearts API.
-- Effect: { kind, target, op, value | config[, index], ... }
--   target: what it changes, one of Catalog.TARGETS.
--   value: key in Config.get().values. config: key in Config.get() itself (with index if it is a list).
--   op, how to read the number v:  more = x (1 + v/100)   less = x (1 - v/100)   add = + v
--                                  chance = probability v/100                    amount = v as it is
--   An effect without a number is a yes/no switch and has no op.
-- Extra fields:
--   xp: skills = {names in Perks}, or byCategory = true (the skills of the chosen weapon category)
--   weaponDamage, weaponWear: byCategory = true
--   traits: trait = the game's id, opposites = negative traits; if the player has one, it is removed instead
--   production: resource = what is added each day
--   foodIllness: source = "spoiled" limits it to food gone bad
--   tiers = {1, 2}: only in zones of those tiers
-- How several sources combine (core/Effects.lua does it for a player):
--   an entry named in `replaces` of another owned entry is ignored; then, across the entries that are left,
--   more, less: the multipliers multiply each other     chance: the highest one wins, they never add up
--   add: they add up                                    amount (radii, limits, intervals): the highest one wins
-- Texts: IGUI_PG_<id> and IGUI_PG_<id>_desc (mutations: _gain and _loss), with %1, %2... = Catalog.textArgs(effects, cfg).
local Catalog = {}

Catalog.TARGETS = {
    -- PlagueHearts modifiers
    contaminationRate = true, contaminationFall = true, filterDrain = true, heartDamage = true,
    -- character
    staminaRegen = true, staminaDrain = true, carryBonus = true, hungerRate = true, thirstRate = true, healRate = true,
    tempTolerance = true, coldResist = true, foodIllness = true, medicalPower = true, bleedRate = true,
    scratchCancel = true, panicRate = true, noise = true, moveSpeed = true, cough = true, coughRadius = true, aim = true,
    nightSight = true, daySight = true, peripheralSight = true, nausea = true,
    xp = true, traits = true, weaponDamage = true, weaponWear = true, refundChance = true, craftSpeed = true,
    instinct = true, sensePlague = true, sensePlagueJitter = true,
    -- base (healRate and refundChance too, inside the base area)
    cropGrowth = true, cropYield = true, cropDisease = true, cropOffSeason = true,
    production = true, productionAmount = true, buildSpeed = true, structureHealth = true, structureRepair = true,
    generatorFuel = true, rainCollector = true, waterReserve = true,
    radar = true, radarTier = true, suitRepair = true, heartAlert = true,
    -- superior zombie
    zombieToughness = true, zombieDamage = true, zombieSprint = true, zombieNightSense = true,
}

-- skills: names in Perks. weapon: the script's weapon category; firearms have none and are told apart by being ranged.
Catalog.weaponCategories = {
    { id = "axe", skills = { "Axe" }, weapon = "base:axe" },
    { id = "long_blunt", skills = { "Blunt" }, weapon = "base:blunt" },
    { id = "short_blunt", skills = { "SmallBlunt" }, weapon = "base:smallblunt" },
    { id = "long_blade", skills = { "LongBlade" }, weapon = "base:longblade" },
    { id = "short_blade", skills = { "SmallBlade" }, weapon = "base:smallblade" },
    { id = "spear", skills = { "Spear" }, weapon = "base:spear" },
    { id = "firearm", skills = { "Aiming", "Reloading" }, ranged = true },
}

Catalog.playerBranches = {
    { id = "resistance", perks = {
        { id = "res_lungs1", effects = {
            { kind = "modifier", target = "contaminationRate", op = "less", value = "res_lungs1" } } },
        { id = "res_filters", minApi = 2, effects = {
            { kind = "modifier", target = "filterDrain", op = "less", value = "res_filters" } } },
        -- Cancels a fresh scratch or laceration after a blow. Own effect: the game's trait would do far more.
        { id = "res_skin", effects = {
            { kind = "stat", target = "scratchCancel", op = "chance", value = "res_skin" } } },
        { id = "res_lungs2", replaces = { "res_lungs1" }, effects = {
            { kind = "modifier", target = "contaminationRate", op = "less", value = "res_lungs2" } } },
        { id = "res_decon", minApi = 2, effects = {
            { kind = "modifier", target = "contaminationFall", op = "more", value = "res_decon" } } },
    } },
    { id = "body", perks = {
        { id = "body_wind", effects = {
            { kind = "stat", target = "staminaRegen", op = "more", value = "body_wind" } } },
        { id = "body_carry1", effects = {
            { kind = "stat", target = "carryBonus", op = "add", value = "body_carry1" } } },
        { id = "body_feet", effects = {
            { kind = "trait", target = "traits", trait = "base:graceful", opposites = { "base:clumsy" } } } },
        { id = "body_carry2", effects = {
            { kind = "stat", target = "carryBonus", op = "add", value = "body_carry2" } } },
        { id = "body_organized", effects = {
            { kind = "trait", target = "traits", trait = "base:organized", opposites = { "base:disorganized" } } } },
    } },
    { id = "perception", perks = {
        { id = "per_hearing", effects = {
            { kind = "trait", target = "traits", trait = "base:keenhearing", opposites = { "base:hardofhearing", "base:deaf" } } } },
        { id = "per_cat", effects = {
            { kind = "trait", target = "traits", trait = "base:nightvision", opposites = {} } } },
        { id = "per_eagle", effects = {
            { kind = "trait", target = "traits", trait = "base:eagleeyed", opposites = { "base:shortsighted" } } } },
        { id = "per_instinct", effects = {
            { kind = "client", target = "instinct", op = "amount", config = "instinctRadius" } } },
        { id = "per_sense", effects = {
            { kind = "sense", target = "sensePlague", op = "amount", config = "sensePlagueRadius" },
            { kind = "sense", target = "sensePlagueJitter", op = "amount", config = "sensePlagueJitter" } } },
    } },
    { id = "craft", perks = {
        { id = "craft_forager", effects = {
            { kind = "xp", target = "xp", skills = { "PlantScavenging" }, op = "more", value = "craft_forager" } } },
        { id = "craft_artisan1", effects = {
            { kind = "refund", target = "refundChance", op = "chance", value = "craft_artisan1" } } },
        { id = "craft_hands", effects = {
            { kind = "xp", target = "xp", skills = { "Woodwork", "MetalWelding", "Mechanics" }, op = "more", value = "craft_hands" } } },
        { id = "craft_artisan2", replaces = { "craft_artisan1" }, effects = {
            { kind = "refund", target = "refundChance", op = "chance", value = "craft_artisan2" } } },
        { id = "craft_master", replaces = { "craft_artisan2" }, effects = {
            { kind = "refund", target = "refundChance", op = "chance", value = "craft_master" },
            { kind = "stat", target = "craftSpeed", op = "more", value = "craft_master_speed" } } },
    } },
    { id = "combat", perks = {
        -- Buying it chooses the weapon category, once per character.
        { id = "com_specialty1", effects = {
            { kind = "xp", target = "xp", byCategory = true, op = "more", value = "com_specialty1" } } },
        { id = "com_heart1", effects = {
            { kind = "modifier", target = "heartDamage", op = "more", value = "com_heart1" } } },
        { id = "com_specialty2", effects = {
            { kind = "stat", target = "weaponDamage", byCategory = true, op = "more", value = "com_specialty2" } } },
        { id = "com_heart2", replaces = { "com_heart1" }, effects = {
            { kind = "modifier", target = "heartDamage", op = "more", value = "com_heart2" } } },
        { id = "com_specialty3", replaces = { "com_specialty2" }, effects = {
            { kind = "stat", target = "weaponDamage", byCategory = true, op = "more", value = "com_specialty3" },
            { kind = "stat", target = "weaponWear", byCategory = true, op = "less", value = "com_specialty3_wear" } } },
    } },
    { id = "survival", perks = {
        { id = "sur_heal", effects = {
            { kind = "stat", target = "healRate", op = "more", value = "sur_heal" } } },
        { id = "sur_stomach", effects = {
            { kind = "stat", target = "hungerRate", op = "less", value = "sur_stomach" } } },
        { id = "sur_hide", effects = {
            { kind = "stat", target = "tempTolerance", op = "more", value = "sur_hide" } } },
        { id = "sur_defenses", effects = {
            { kind = "stat", target = "coldResist", op = "chance", value = "sur_defenses" },
            { kind = "stat", target = "foodIllness", op = "less", value = "sur_defenses_food" } } },
        { id = "sur_medic", effects = {
            { kind = "stat", target = "medicalPower", op = "more", value = "sur_medic" },
            { kind = "xp", target = "xp", skills = { "Doctor" }, op = "more", value = "sur_medic_xp" } } },
    } },
}

Catalog.baseBranches = {
    { id = "crops", levels = {
        { id = "crops1", effects = {
            { kind = "stat", target = "cropGrowth", op = "more", value = "crops1" } } },
        { id = "crops2", effects = {
            { kind = "stat", target = "cropYield", op = "more", value = "crops2" } } },
        { id = "crops3", replaces = { "crops1" }, effects = {
            { kind = "stat", target = "cropGrowth", op = "more", value = "crops3" } } },
        { id = "crops4", replaces = { "crops2" }, effects = {
            { kind = "stat", target = "cropYield", op = "more", value = "crops4" } } },
        { id = "crops5", effects = {
            { kind = "stat", target = "cropDisease" },       -- they do not fall ill
            { kind = "stat", target = "cropOffSeason" } } }, -- they grow out of season
    } },
    { id = "production", levels = { -- level 1 also unlocks the production station
        { id = "production1", effects = {
            { kind = "stat", target = "production", resource = "compost", op = "add", value = "production1" },
            { kind = "stat", target = "production", resource = "firewood", op = "add", value = "production1_firewood" } } },
        { id = "production2", effects = {
            { kind = "stat", target = "production", resource = "scrap", op = "add", value = "production2" } } },
        { id = "production3", effects = {
            { kind = "stat", target = "production", resource = "cloth", op = "add", value = "production3" },
            { kind = "stat", target = "production", resource = "thread", op = "add", value = "production3_thread" } } },
        { id = "production4", effects = {
            { kind = "stat", target = "productionAmount", op = "more", value = "production4" } } },
        { id = "production5", replaces = { "production4" }, effects = {
            { kind = "stat", target = "productionAmount", op = "more", value = "production5" },
            { kind = "stat", target = "production", resource = "parts", op = "add", value = "production5_parts" } } },
    } },
    { id = "workshop", levels = {
        { id = "workshop1", effects = {
            { kind = "refund", target = "refundChance", op = "chance", value = "workshop1" } } },
        { id = "workshop2", effects = {
            { kind = "stat", target = "buildSpeed", op = "more", value = "workshop2" } } },
        { id = "workshop3", replaces = { "workshop1" }, effects = {
            { kind = "refund", target = "refundChance", op = "chance", value = "workshop3" } } },
        { id = "workshop4", replaces = { "workshop2" }, effects = {
            { kind = "stat", target = "buildSpeed", op = "more", value = "workshop4" } } },
        { id = "workshop5", replaces = { "workshop3" }, effects = {
            { kind = "refund", target = "refundChance", op = "chance", value = "workshop5" } } },
    } },
    { id = "defense", levels = {
        { id = "defense1", effects = {
            { kind = "stat", target = "structureHealth", op = "more", value = "defense1" } } },
        { id = "defense2", replaces = { "defense1" }, effects = {
            { kind = "stat", target = "structureHealth", op = "more", value = "defense2" } } },
        { id = "defense3", replaces = { "defense2" }, effects = {
            { kind = "stat", target = "structureHealth", op = "more", value = "defense3" } } },
        { id = "defense4", effects = {
            { kind = "stat", target = "structureRepair", op = "amount", value = "defense4" } } },
        { id = "defense5", replaces = { "defense3", "defense4" }, effects = {
            { kind = "stat", target = "structureHealth", op = "more", value = "defense5" },
            { kind = "stat", target = "structureRepair", op = "amount", value = "defense5_repair" } } },
    } },
    { id = "services", levels = {
        { id = "services1", effects = {
            { kind = "stat", target = "generatorFuel", op = "less", value = "services1" } } },
        { id = "services2", effects = {
            { kind = "stat", target = "rainCollector", op = "more", value = "services2" } } },
        { id = "services3", replaces = { "services1" }, effects = {
            { kind = "stat", target = "generatorFuel", op = "less", value = "services3" } } },
        { id = "services4", replaces = { "services2" }, effects = {
            { kind = "stat", target = "rainCollector", op = "more", value = "services4" } } },
        { id = "services5", effects = {
            { kind = "stat", target = "waterReserve", op = "amount", value = "services5" } } },
    } },
    { id = "fieldlab", levels = {
        { id = "fieldlab1", effects = {
            { kind = "sense", target = "radar", op = "amount", config = "radarRadius", index = 1 } } },
        { id = "fieldlab2", effects = {
            { kind = "stat", target = "healRate", op = "more", value = "fieldlab2" } } },
        { id = "fieldlab3", effects = {
            { kind = "stat", target = "suitRepair" } } },
        { id = "fieldlab4", effects = {
            { kind = "sense", target = "heartAlert", op = "amount", config = "radarRadius", index = 1 } } },
        { id = "fieldlab5", replaces = { "fieldlab1" }, effects = {
            { kind = "sense", target = "radar", op = "amount", config = "radarRadius", index = 2 },
            { kind = "sense", target = "radarTier" } } }, -- the radar also shows the tier
    } },
}

-- zombie: what the superior zombie of a dead player inherits.
Catalog.mutations = {
    { id = "mut_muscle",
        gain = { { kind = "stat", target = "carryBonus", op = "add", value = "mut_muscle" } },
        loss = { { kind = "stat", target = "hungerRate", op = "more", value = "mut_muscle_hunger" } },
        zombie = { { kind = "stat", target = "zombieDamage", op = "more", value = "mut_muscle_zombie" } } },
    { id = "mut_heart",
        gain = {
            { kind = "stat", target = "staminaRegen", op = "more", value = "mut_heart" },
            { kind = "stat", target = "staminaDrain", op = "less", value = "mut_heart_drain" } },
        loss = { { kind = "stat", target = "panicRate", op = "more", value = "mut_heart_panic" } },
        zombie = { { kind = "stat", target = "zombieSprint" } } },
    { id = "mut_skin",
        gain = { { kind = "stat", target = "scratchCancel", op = "chance", value = "mut_skin" } },
        loss = {
            { kind = "stat", target = "moveSpeed", op = "less", value = "mut_skin_speed" },
            { kind = "stat", target = "noise", op = "more", value = "mut_skin_noise" } },
        zombie = { { kind = "stat", target = "zombieToughness", op = "more", value = "mut_skin_zombie" } } },
    { id = "mut_blood",
        gain = {
            { kind = "stat", target = "bleedRate", op = "less", value = "mut_blood" },
            { kind = "stat", target = "healRate", op = "more", value = "mut_blood_heal" } },
        loss = { { kind = "stat", target = "thirstRate", op = "more", value = "mut_blood_thirst" } } },
    { id = "mut_eyes",
        gain = { { kind = "client", target = "nightSight", op = "more", value = "mut_eyes" } },
        loss = { { kind = "client", target = "daySight", op = "less", value = "mut_eyes_day" } },
        zombie = { { kind = "stat", target = "zombieNightSense", op = "more", value = "mut_eyes_zombie" } } },
    { id = "mut_lungs",
        gain = { { kind = "modifier", target = "contaminationRate", op = "less", value = "mut_lungs", tiers = { 1, 2 } } },
        loss = {
            { kind = "stat", target = "cough", op = "amount", value = "mut_lungs_cough" },
            { kind = "stat", target = "coughRadius", op = "amount", value = "mut_lungs_noise" } } },
    { id = "mut_metabolism",
        gain = { { kind = "stat", target = "foodIllness", source = "spoiled", op = "less", value = "mut_metabolism" } },
        loss = { { kind = "stat", target = "hungerRate", op = "more", value = "mut_metabolism_hunger" } } },
}

-- unless: traits that make it pointless; who has one never gets this effect. Its traits overrule those of the perks (core/Effects.lua).
Catalog.rejectionEffects = {
    { id = "rej_vision", effects = {
        { kind = "client", target = "peripheralSight", op = "less", value = "rej_vision" } } },
    { id = "rej_tremor", effects = {
        { kind = "stat", target = "aim", op = "less", value = "rej_tremor" } } },
    { id = "rej_skin", effects = {
        { kind = "stat", target = "bleedRate", op = "more", value = "rej_skin" } } },
    { id = "rej_stomach", effects = {
        { kind = "stat", target = "foodIllness", op = "more", value = "rej_stomach" } } },
    { id = "rej_hearing", unless = { "base:hardofhearing", "base:deaf" }, effects = { -- the game only knows hearing as traits
        { kind = "trait", target = "traits", trait = "base:hardofhearing", opposites = { "base:keenhearing" } } } },
}

-- What the sickness of a rejection does while it lasts (pdata.sickness, see server/PlagueGenetics/Sickness.lua).
Catalog.sickness = { id = "sickness", effects = {
    { kind = "stat", target = "staminaRegen", op = "less", value = "sickness_regen" },
    { kind = "stat", target = "staminaDrain", op = "more", value = "sickness_drain" },
    { kind = "stat", target = "nausea", op = "amount", value = "sickness_nausea" },
} }

local perks, branches, baseBranches, mutations, rejections = {}, {}, {}, {}, {}
for _, mutation in ipairs(Catalog.mutations) do mutations[mutation.id] = mutation end
for _, rejection in ipairs(Catalog.rejectionEffects) do rejections[rejection.id] = rejection end
for _, branch in ipairs(Catalog.playerBranches) do
    for level, perk in ipairs(branch.perks) do
        perk.level = level
        perks[perk.id] = perk
        branches[perk.id] = branch
    end
end
for _, branch in ipairs(Catalog.baseBranches) do
    baseBranches[branch.id] = branch
    for level, upgrade in ipairs(branch.levels) do upgrade.level = level end
end

function Catalog.perk(id) return perks[id] end

function Catalog.mutation(id) return mutations[id] end
function Catalog.rejection(id) return rejections[id] end

-- The branch table ({id, perks}) that holds a perk.
function Catalog.branchOf(perkId) return branches[perkId] end

-- The branch of the base ({id, levels}) with that id.
function Catalog.baseBranch(id) return baseBranches[id] end

-- The number of an effect, as written in Config; nil for a yes/no effect.
function Catalog.valueOf(effect, cfg)
    if effect.value then return cfg.values[effect.value] end
    if not effect.config then return nil end
    local value = cfg[effect.config]
    if effect.index then return value[effect.index] end
    return value
end

-- The numbers of a list of effects, in order: the %1, %2... of its description.
function Catalog.textArgs(effects, cfg)
    local args = {}
    for _, effect in ipairs(effects) do
        local value = Catalog.valueOf(effect, cfg)
        if value ~= nil then args[#args + 1] = value end
    end
    return args
end

return Catalog
