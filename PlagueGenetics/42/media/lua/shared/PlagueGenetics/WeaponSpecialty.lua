-- The weapon category of a weapon, and what the specialty does to it for an instant. Used by the server and by the client.
local Catalog = require "PlagueGenetics/Catalog"

local WeaponSpecialty = {}

local NEVER = 1000000 -- the game loses condition 1 time out of this

-- The id of Catalog.weaponCategories, or nil (bare hands, a pan, something improvised of no category).
function WeaponSpecialty.categoryOf(weapon)
    local ranged, script = weapon:isRanged(), weapon:getScriptItem()
    for _, category in ipairs(Catalog.weaponCategories) do
        if category.ranged then
            if ranged then return category.id end
        elseif not ranged and script:containsWeaponCategory(WeaponCategory.get(ResourceLocation.of(category.weapon))) then
            return category.id
        end
    end
    return nil
end

local function multiplierOf(weapon, byCategory)
    if not byCategory then return 1 end
    for _ in pairs(byCategory) do return byCategory[WeaponSpecialty.categoryOf(weapon)] or 1 end -- no perk: no need to look
    return 1
end

local spared -- {weapon, chance}

function WeaponSpecialty.restoreWear()
    if not spared then return end
    spared.weapon:setConditionLowerChance(spared.chance)
    spared = nil
end

-- byCategory: effects.weaponWear. With x0.75, one hit out of four does not wear the weapon. Undo it with restoreWear.
function WeaponSpecialty.spareWear(weapon, byCategory, random)
    WeaponSpecialty.restoreWear()
    local mult = multiplierOf(weapon, byCategory)
    if mult >= 1 or random() >= 1 - mult then return end
    spared = { weapon = weapon, chance = weapon:getConditionLowerChance() }
    weapon:setConditionLowerChance(NEVER)
end

local boosted -- {weapon, min, max, boostedMin}

function WeaponSpecialty.restoreDamage()
    if not boosted then return end
    -- Unless the game wrote its own numbers in between (a part was put on or taken off).
    if math.abs(boosted.weapon:getMinDamage() - boosted.boostedMin) < 0.0001 then
        boosted.weapon:setMinDamage(boosted.min)
        boosted.weapon:setMaxDamage(boosted.max)
    end
    boosted = nil
end

-- byCategory: effects.weaponDamage. Undo it with restoreDamage.
function WeaponSpecialty.boostDamage(weapon, byCategory)
    WeaponSpecialty.restoreDamage()
    local mult = multiplierOf(weapon, byCategory)
    if mult == 1 then return end
    local min, max = weapon:getMinDamage(), weapon:getMaxDamage()
    -- getMaxDamage comes already lowered by a blunt edge: back to the number that was written in it.
    if weapon:hasSharpness() and max > min then max = min + (max - min) / weapon:getSharpnessMultiplier() end
    weapon:setMinDamage(min * mult)
    weapon:setMaxDamage(max * mult)
    boosted = { weapon = weapon, min = min, max = max, boostedMin = weapon:getMinDamage() }
end

return WeaponSpecialty
