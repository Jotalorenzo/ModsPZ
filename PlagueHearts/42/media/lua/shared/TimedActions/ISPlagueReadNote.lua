-- Reading a field note (server/PlagueHearts/Clues.lua).
require "TimedActions/ISBaseTimedAction"

ISPlagueReadNote = ISBaseTimedAction:derive("ISPlagueReadNote")

function ISPlagueReadNote:isValid() return self.character:getInventory():containsRecursive(self.item) end

function ISPlagueReadNote:start()
    self:setAnimVariable("ReadType", "photo")
    self:setActionAnim(CharacterActionAnims.Read)
    self:setOverrideHandModels(nil, self.item)
end

function ISPlagueReadNote:complete()
    require("PlagueHearts/Clues").onNoteRead(self.character, self.item)
    return true
end

function ISPlagueReadNote:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return 120
end

function ISPlagueReadNote:new(character, item)
    local o = ISBaseTimedAction.new(self, character)
    o.item = item
    o.stopOnWalk = false
    o.maxTime = o:getDuration()
    return o
end
