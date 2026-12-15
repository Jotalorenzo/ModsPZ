-- The weapon specialty, on the client of the attacker. In multiplayer the damage to a zombie is worked out here, and the server
-- accepts it (CombatManager.isHitRolledByClient): raising it there would be lost. The wear of firearms is rolled here as well.
-- The weapon only has the raised numbers from the blow until the next tick. They are never saved nor sent in between.
-- Damage to players and animals is rolled by the server with its own copy of the weapon: the specialty does not reach it.
if isServer() then return end

local ClientState = require "PlagueGenetics/ClientState"
local WeaponSpecialty = require "PlagueGenetics/WeaponSpecialty"

local WeaponEffects = {}

-- OnWeaponSwingHitPoint: the swing reaches its point (or the shot is fired), before the game works out the damage.
function WeaponEffects.onHitPoint(player, weapon)
    WeaponSpecialty.restoreDamage()
    if not weapon or player ~= getPlayer() or player:isDoShove() then return end
    local effects = ClientState.effects()
    WeaponSpecialty.boostDamage(weapon, effects.weaponDamage)
    if weapon:isRanged() then
        WeaponSpecialty.spareWear(weapon, effects.weaponWear, function() return ZombRandFloat(0, 1) end)
    end
end

function WeaponEffects.restore()
    WeaponSpecialty.restoreDamage()
    WeaponSpecialty.restoreWear()
end

-- Added last, when the game starts: by then the game has sent the state of a firearm, and PlagueHearts has taken the damage of
-- the shot against a heart, which has its own perk.
Events.OnGameStart.Add(function()
    Events.OnWeaponSwingHitPoint.Add(WeaponEffects.onHitPoint)
    Events.OnTick.Add(WeaponEffects.restore)
end)

return WeaponEffects
