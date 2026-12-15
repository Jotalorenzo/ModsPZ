-- What the record of a player adds up to, worked out from the data of Catalog (how sources combine: see its header).
-- Pure: no game calls. A new perk, mutation or rejection effect only needs its entry in Catalog.
--
-- Effects.forPlayer(pdata, catalog, cfg) returns a table with every field always there:
--   multipliers (1 = nothing): contaminationRate, contaminationFall, filterDrain, heartDamage, staminaRegen, staminaDrain,
--     hungerRate, thirstRate, healRate, tempTolerance, medicalPower, bleedRate, foodIllness, foodIllnessSpoiled (food gone
--     bad only, on top of foodIllness), panicRate, noise, moveSpeed, aim, craftSpeed
--   carryBonus: weight units. coldResist, scratchCancel, refundChance: 0 to 1.
--   nausea: the least food sickness, 0 to 100, 0 = none. cough (in-game minutes between coughs), coughRadius, sensePlagueRadius, sensePlagueJitter: 0 = none. sensePlague: bool
--   xp[skill], weaponDamage[category], weaponWear[category]: multipliers, only for those that change
--   traits: list of {id, opposites}. The trait of a rejection overrules a perk that gives its opposite: the perk gives nothing.
--   tierLimited[field][tier]: extra multiplier in the zones of that tier only. Read it with Effects.at.
--   client: what the client applies: instinct (bool), instinctRadius, and the multipliers nightSight, daySight,
--     peripheralSight
--
-- Effects.forBase(upgrades, catalog, cfg), the same for a community ({[branch] = level}):
--   multipliers: cropGrowth, cropYield, productionAmount, buildSpeed, structureHealth, generatorFuel, rainCollector, healRate,
--   refundChance: 0 to 1. structureRepair: % of the full health per hour. waterReserve: litres, 0 = none.
--   radar, heartAlert: tiles, 0 = none.
--   switches (nil without them): cropDisease, cropOffSeason, suitRepair, radarTier
--   production[resource]: objects a day, before productionAmount (see core/Production.lua)
local Effects = {}

local MULTIPLIERS = { "contaminationRate", "contaminationFall", "filterDrain", "heartDamage", "staminaRegen", "staminaDrain",
    "hungerRate", "thirstRate", "healRate", "tempTolerance", "medicalPower", "bleedRate", "foodIllness", "foodIllnessSpoiled",
    "panicRate", "noise", "moveSpeed", "aim", "craftSpeed" }
local CLIENT_MULTIPLIERS = { "nightSight", "daySight", "peripheralSight" }
local ZEROS = { "carryBonus", "coldResist", "scratchCancel", "refundChance", "nausea", "cough", "coughRadius", "sensePlagueRadius", "sensePlagueJitter" }

local BASE_MULTIPLIERS = { "cropGrowth", "cropYield", "productionAmount", "buildSpeed", "structureHealth", "generatorFuel", "rainCollector",
    "healRate" }
local BASE_ZEROS = { "refundChance", "structureRepair", "waterReserve", "radar", "heartAlert" }

local function neutral()
    local e = { xp = {}, weaponDamage = {}, weaponWear = {}, traits = {}, tierLimited = {}, sensePlague = false,
        client = { instinct = false, instinctRadius = 0 } }
    for _, key in ipairs(MULTIPLIERS) do e[key] = 1 end
    for _, key in ipairs(ZEROS) do e[key] = 0 end
    for _, key in ipairs(CLIENT_MULTIPLIERS) do e.client[key] = 1 end
    return e
end

-- Ids may be kept as a set ({id = true}) or as a list ({"id"}).
local function has(ids, id)
    if not ids then return false end
    if ids[id] then return true end
    for i = 1, #ids do if ids[i] == id then return true end end
    return false
end

local function multiplier(op, value) return math.max(0, op == "less" and 1 - value / 100 or 1 + value / 100) end
local function times(t, key, m) t[key] = (t[key] or 1) * m end

local function categoryOf(pdata, catalog)
    for _, category in ipairs(catalog.weaponCategories) do
        if category.id == pdata.combatCategory then return category end
    end
    return nil
end

local apply = {}

function apply.traits(e, effect) e.traits[#e.traits + 1] = { id = effect.trait, opposites = effect.opposites or {} } end

function apply.xp(e, effect, value, category)
    local skills = effect.byCategory and (category and category.skills or {}) or effect.skills
    for _, skill in ipairs(skills) do times(e.xp, skill, multiplier(effect.op, value)) end
end

local function byCategory(e, effect, value, category)
    if category then times(e[effect.target], category.id, multiplier(effect.op, value)) end
end
apply.weaponDamage, apply.weaponWear = byCategory, byCategory

function apply.foodIllness(e, effect, value)
    times(e, effect.source == "spoiled" and "foodIllnessSpoiled" or "foodIllness", multiplier(effect.op, value))
end

function apply.instinct(e, _, value)
    e.client.instinct = true
    e.client.instinctRadius = math.max(e.client.instinctRadius, value)
end

function apply.sensePlague(e, _, value)
    e.sensePlague = true
    e.sensePlagueRadius = math.max(e.sensePlagueRadius, value)
end

function apply.production(e, effect, value) e.production[effect.resource] = (e.production[effect.resource] or 0) + value end

local function applyPlain(e, effect, value)
    local field, op = effect.target, effect.op
    if op == "more" or op == "less" then
        local m = multiplier(op, value)
        if effect.tiers then
            e.tierLimited[field] = e.tierLimited[field] or {}
            for _, tier in ipairs(effect.tiers) do times(e.tierLimited[field], tier, m) end
        else
            times(effect.kind == "client" and e.client or e, field, m)
        end
    elseif op == "add" then e[field] = (e[field] or 0) + value
    elseif op == "chance" then e[field] = math.max(e[field] or 0, math.min(1, math.max(0, value / 100)))
    elseif op == "amount" then e[field] = math.max(e[field] or 0, value)
    else e[field] = true end
end

-- The entries somebody has, without those that another one of them improves.
local function withoutReplaced(entries)
    local replaced, left = {}, {}
    for _, entry in ipairs(entries) do
        for _, id in ipairs(entry.replaces or {}) do replaced[id] = true end
    end
    for _, entry in ipairs(entries) do if not replaced[entry.id] then left[#left + 1] = entry end end
    return left
end

-- Without the first `count` traits (of perks) that go against a later one (of a rejection).
local function withoutOverruled(traits, count)
    local overruled, left = {}, {}
    for i = count + 1, #traits do
        for _, id in ipairs(traits[i].opposites) do overruled[id] = true end
    end
    for i, entry in ipairs(traits) do if i > count or not overruled[entry.id] then left[#left + 1] = entry end end
    return left
end

function Effects.forPlayer(pdata, catalog, cfg)
    local e, category = neutral(), categoryOf(pdata, catalog)
    local function add(list)
        for _, effect in ipairs(list) do (apply[effect.target] or applyPlain)(e, effect, catalog.valueOf(effect, cfg), category) end
    end
    local perks, owned = pdata.perks or {}, {}
    for _, branch in ipairs(catalog.playerBranches) do
        for _, perk in ipairs(branch.perks) do if perks[perk.id] then owned[#owned + 1] = perk end end
    end
    for _, perk in ipairs(withoutReplaced(owned)) do add(perk.effects) end
    local ofPerks = #e.traits
    for _, mutation in ipairs(catalog.mutations) do
        if has(pdata.mutations, mutation.id) then add(mutation.gain); add(mutation.loss) end
    end
    for _, rejection in ipairs(catalog.rejectionEffects) do
        if has(pdata.rejectionEffects, rejection.id) then add(rejection.effects) end
    end
    if pdata.sickness then add(catalog.sickness.effects) end
    e.traits = withoutOverruled(e.traits, ofPerks)
    return e
end

function Effects.forBase(upgrades, catalog, cfg)
    local e, owned = { production = {} }, {}
    for _, key in ipairs(BASE_MULTIPLIERS) do e[key] = 1 end
    for _, key in ipairs(BASE_ZEROS) do e[key] = 0 end
    for _, branch in ipairs(catalog.baseBranches) do
        for level, upgrade in ipairs(branch.levels) do
            if level <= (upgrades and upgrades[branch.id] or 0) then owned[#owned + 1] = upgrade end
        end
    end
    for _, upgrade in ipairs(withoutReplaced(owned)) do
        for _, effect in ipairs(upgrade.effects) do
            local how = effect.target == "production" and apply.production or applyPlain
            how(e, effect, catalog.valueOf(effect, cfg))
        end
    end
    return e
end

-- The multiplier of a field in a zone of that tier (nil outside, or if unknown).
function Effects.at(e, field, tier)
    local limited = tier and e.tierLimited[field]
    return e[field] * (limited and limited[tier] or 1)
end

-- What travels in playerState.effects: only what the client itself applies and only what is not neutral ({} without perks).
--   client (with only the fields that change), craftSpeed, weaponDamage, weaponWear
function Effects.forClient(e)
    local out, client, any = {}, {}, false
    if e.client.instinct then
        client.instinct, client.instinctRadius, any = true, e.client.instinctRadius, true
    end
    for _, key in ipairs(CLIENT_MULTIPLIERS) do
        if e.client[key] ~= 1 then client[key], any = e.client[key], true end
    end
    if any then out.client = client end
    for _, field in ipairs { "craftSpeed", "moveSpeed", "aim" } do
        if e[field] ~= 1 then out[field] = e[field] end
    end
    for _, field in ipairs { "weaponDamage", "weaponWear" } do
        for category, mult in pairs(e[field]) do
            out[field] = out[field] or {}
            out[field][category] = mult
        end
    end
    return out
end

-- A number the game moves by itself, seen before and now: what it should be with that multiplier.
-- direction: 1 corrects rises, -1 drops. A change the other way (eating, resting, a new wound) is left alone.
function Effects.correct(before, now, mult, direction, min, max)
    if not before or mult == 1 then return now end
    local change = now - before
    if change * direction <= 0 or now <= min or now >= max then return now end
    return math.max(min, math.min(max, now + change * (mult - 1)))
end

-- A stat that the game moves and that is never let under `least`. base: what it would be by itself (nil the first time), left:
-- what was written last, now: what it is. Returns the new base and what to write.
function Effects.floor(base, left, now, least)
    base = base and left and math.max(0, base + now - left) or now
    return base, math.max(base, least)
end

-- The same for the body temperature: what it drifted away from `normal` is divided by `tolerance`; coming back is left alone.
function Effects.temperature(before, now, tolerance, normal)
    if not before or tolerance == 1 or tolerance <= 0 then return now end
    local side = now > normal and 1 or -1
    local drift = (now - normal) * side - math.max(0, (before - normal) * side)
    if drift <= 0 then return now end
    return now - side * drift * (1 - 1 / tolerance)
end

return Effects
