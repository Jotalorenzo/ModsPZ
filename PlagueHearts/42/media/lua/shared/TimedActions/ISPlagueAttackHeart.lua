-- Beating a heart with the weapon in hand. Same scheme as vanilla's tree chopping: the client plays the animation,
-- the server runs the same action and lands the blows on its own timer.
require "TimedActions/ISBaseTimedAction"

ISPlagueAttackHeart = ISBaseTimedAction:derive("ISPlagueAttackHeart")

local SWING_MS = 1500

function ISPlagueAttackHeart:isValid()
    local weapon = self.character:getPrimaryHandItem()
    return self.heart:getObjectIndex() >= 0 and weapon ~= nil and instanceof(weapon, "HandWeapon") and not weapon:isBroken()
        and self.character:isEnduranceSufficientForAction()
end

function ISPlagueAttackHeart:waitToStart()
    self.character:faceThisObject(self.heart)
    return self.character:shouldBeTurning()
end

function ISPlagueAttackHeart:update()
    self.character:faceThisObject(self.heart)
    self.character:setMetabolicTarget(Metabolics.ForestryAxe)
end

function ISPlagueAttackHeart:start()
    self:setActionAnim(CharacterActionAnims.Chop_tree)
    self:setOverrideHandModels(self.character:getPrimaryHandItem(), nil)
end

function ISPlagueAttackHeart:serverStart() emulateAnimEvent(self.netAction, SWING_MS, "ChopTree", nil) end

function ISPlagueAttackHeart:getDuration() return -1 end

function ISPlagueAttackHeart:complete() return true end

local function finish(action)
    if isServer() then action.netAction:forceComplete() else action:forceComplete() end
end

function ISPlagueAttackHeart:animEvent(event)
    if event ~= "ChopTree" or isClient() then return end
    local weapon = self.character:getPrimaryHandItem()
    local State, HeartCombat = require "PlagueHearts/State", require "PlagueHearts/HeartCombat"
    local id = self.heart:getModData().ph_id
    if HeartCombat.onAttack(self.character, id) then
        playServerSound("PlagueHeartHit", self.heart:getSquare())
        if weapon:damageCheck(0, 2, false) then ItemUtils.checkWeapon(self.character) end
        self:useEndurance(weapon)
    end
    local heart = State.heart(id)
    if not heart or heart.status == "destroyed" then finish(self) end
end

-- As ISChopTreeAction:useEndurance.
function ISPlagueAttackHeart:useEndurance(weapon)
    if not weapon:isUseEndurance() then return end
    local use = weapon:getWeight() * weapon:getFatigueMod(self.character) * self.character:getFatigueMod() * weapon:getEnduranceMod() * 0.1 * 0.041
    if weapon:isTwoHandWeapon() and self.character:getSecondaryHandItem() ~= weapon then use = use + weapon:getWeight() / 300 end
    self.character:getStats():remove(CharacterStat.ENDURANCE, use)
end

function ISPlagueAttackHeart:new(character, heart)
    local o = ISBaseTimedAction.new(self, character)
    o.heart = heart
    o.maxTime = o:getDuration()
    o.caloriesModifier = 8
    return o
end
