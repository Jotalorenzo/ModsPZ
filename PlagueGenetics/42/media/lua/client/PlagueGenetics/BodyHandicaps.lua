-- The slower movement of "Piel endurecida" and the aim of "Temblor de manos": in multiplayer both are worked out by the client of
-- the player. OnPlayerUpdate runs before the game uses them, and the game clears them by itself when this stops.
if isServer() then return end

local ClientState = require "PlagueGenetics/ClientState"

local BodyHandicaps = {}

-- The game moves the character (1 - slowFactor) times, as when something holds him, and takes a bit off that number in each step
-- before using it. Only in multiplayer: in single player the same number also turns the walk into a crawl.
function BodyHandicaps.slow(player, moveSpeed, multiplier)
    local factor = 1 - moveSpeed + multiplier / 100
    if player:getSlowFactor() >= factor then return end -- something slows him more
    player:setSlowTimer(1)
    player:setSlowFactor(factor)
end

-- The aiming delay is what the game takes off the chance to hit, in points, until the sight is steady: it never gets steady.
function BodyHandicaps.tremble(player, aim)
    local weapon, points = player:getPrimaryHandItem(), (1 - aim) * 100
    if not player:isAiming() or not weapon or not instanceof(weapon, "HandWeapon") or not weapon:isRanged() then return end
    if player:getAimingDelay() < points then player:setAimingDelay(points) end
end

Events.OnPlayerUpdate.Add(function(player)
    local effects = ClientState.effects()
    if not (effects.moveSpeed or effects.aim) or player ~= getPlayer() or player:isDead() then return end
    if effects.moveSpeed and effects.moveSpeed < 1 and isClient() then
        BodyHandicaps.slow(player, effects.moveSpeed, getGameTime():getMultiplier())
    end
    if effects.aim and effects.aim < 1 then BodyHandicaps.tremble(player, effects.aim) end
end)

return BodyHandicaps
