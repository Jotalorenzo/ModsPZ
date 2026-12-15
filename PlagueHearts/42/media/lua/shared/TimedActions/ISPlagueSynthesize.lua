-- Making the cure at a laboratory station (station is nil when the sandbox waives it).
require "TimedActions/ISBaseTimedAction"
local CureRecipe = require "PlagueHearts/CureRecipe"

ISPlagueSynthesize = ISBaseTimedAction:derive("ISPlagueSynthesize")

function ISPlagueSynthesize:isValid() return CureRecipe.plan(self.character:getInventory()) ~= nil end

function ISPlagueSynthesize:waitToStart()
    if not self.station then return false end
    self.character:faceThisObject(self.station)
    return self.character:shouldBeTurning()
end

function ISPlagueSynthesize:start()
    self:setActionAnim(CharacterActionAnims.Craft)
    self:setOverrideHandModels(nil, nil)
end

function ISPlagueSynthesize:complete()
    require("PlagueHearts/Cure").craft(self.character)
    return true
end

function ISPlagueSynthesize:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return 600
end

function ISPlagueSynthesize:new(character, station)
    local o = ISBaseTimedAction.new(self, character)
    o.station = station
    o.maxTime = o:getDuration()
    return o
end
