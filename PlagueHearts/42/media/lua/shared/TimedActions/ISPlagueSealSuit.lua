-- Sealing a breached protective garment with one use of duct tape.
require "TimedActions/ISBaseTimedAction"

ISPlagueSealSuit = ISBaseTimedAction:derive("ISPlagueSealSuit")

ISPlagueSealSuit.TAPE = "Base.DuctTape"

function ISPlagueSealSuit:isValid()
    local inventory = self.character:getInventory()
    return inventory:contains(self.item) and inventory:getCountTypeRecurse(ISPlagueSealSuit.TAPE) > 0
end

function ISPlagueSealSuit:start()
    self:setActionAnim(CharacterActionAnims.Craft)
    self:setOverrideHandModels(nil, nil)
end

function ISPlagueSealSuit:complete()
    local tape = self.character:getInventory():getFirstTypeRecurse(ISPlagueSealSuit.TAPE)
    if not tape or not self.item then return false end
    tape:UseAndSync()
    require("PlagueHearts/GearAdapter").seal(self.character, self.item)
    return true
end

function ISPlagueSealSuit:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return 250
end

function ISPlagueSealSuit:new(character, item)
    local o = ISBaseTimedAction.new(self, character)
    o.item = item
    o.stopOnWalk = false
    o.maxTime = o:getDuration()
    return o
end
