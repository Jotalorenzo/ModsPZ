-- Experience and weapon wear.
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local WeaponSpecialty = require "PlagueGenetics/WeaponSpecialty"
local World = require "PlagueGenetics/World"

local SkillEffects = {}

local granting = false -- our own extra fires the same event

-- `amount` is what the character has just got, after every multiplier of the game: the extra is worked out from it.
-- addXpMultiplier is not used: it is the place of the skill books.
function SkillEffects.onXp(player, perk, amount)
    if granting or not amount or amount <= 0 or not instanceof(player, "IsoPlayer") then return end
    local username = player:getUsername()
    if not username then return end
    for skill, mult in pairs(PlayerEffects.of(username).xp) do
        if Perks[skill] == perk then
            granting = true
            local ok, err = pcall(addXpNoMultiplier, player, perk, amount * (mult - 1))
            granting = false
            if not ok then error(err, 0) end
            return
        end
    end
end

-- The game rolls the wear right after this event, so a share of the hits is told that this weapon does not wear.
-- Firearms are not worn here: their wear is rolled by the client of the shooter (client/WeaponEffects.lua).
function SkillEffects.onHit(attacker, weapon)
    if not weapon or weapon:isRanged() then return end -- in single player the shot in progress may be spared right now
    WeaponSpecialty.restoreWear()
    if not instanceof(attacker, "IsoPlayer") or attacker:isDoShove() then return end
    WeaponSpecialty.spareWear(weapon, PlayerEffects.of(attacker:getUsername()).weaponWear, World.random)
end

Init.onReady(function()
    Events.AddXP.Add(World.guard("experience", SkillEffects.onXp))
    Events.OnWeaponHitXp.Add(World.guard("weapon wear", SkillEffects.onHit))
    Events.OnTick.Add(World.guard("weapon wear", WeaponSpecialty.restoreWear))
end)

return SkillEffects
