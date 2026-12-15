-- Injecting the cure into oneself or a player within reach.
require "TimedActions/ISBaseTimedAction"
local Config = require "PlagueHearts/Config"
local CureRecipe = require "PlagueHearts/CureRecipe"

ISPlagueInject = ISBaseTimedAction:derive("ISPlagueInject")

function ISPlagueInject:isValid()
    local dx, dy = self.target:getX() - self.character:getX(), self.target:getY() - self.character:getY()
    return self.character:getInventory():getCountTypeRecurse(CureRecipe.CURE) > 0 and not self.target:isDead()
        and dx * dx + dy * dy <= Config.CURE_RANGE * Config.CURE_RANGE
end

function ISPlagueInject:waitToStart()
    if self.target == self.character then return false end
    self.character:faceThisObject(self.target)
    return self.character:shouldBeTurning()
end

function ISPlagueInject:start()
    self:setActionAnim(CharacterActionAnims.Bandage)
    self:setAnimVariable("BandageType", "LeftArm")
    self:setOverrideHandModels(nil, nil)
end

function ISPlagueInject:complete()
    require("PlagueHearts/Cure").apply(self.character, self.target)
    return true
end

function ISPlagueInject:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return 200
end

function ISPlagueInject:new(character, target)
    local o = ISBaseTimedAction.new(self, character)
    o.target = target
    o.maxTime = o:getDuration()
    return o
end
