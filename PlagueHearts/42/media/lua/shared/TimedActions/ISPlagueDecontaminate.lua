-- "Decontaminate" at any water source. Vanilla only offers washing to dirty characters.
-- The server runs complete() itself and Zones.lua hooks it to start the fast decay.
require "TimedActions/ISBaseTimedAction"

ISPlagueDecontaminate = ISBaseTimedAction:derive("ISPlagueDecontaminate")

ISPlagueDecontaminate.WATER = 5 -- units

function ISPlagueDecontaminate:isValid() return self.sink:getFluidAmount() >= ISPlagueDecontaminate.WATER end

function ISPlagueDecontaminate:update() self.character:faceThisObjectAlt(self.sink) end

function ISPlagueDecontaminate:start()
    self:setActionAnim("WashFace")
    self:setOverrideHandModels(nil, nil)
end

function ISPlagueDecontaminate:complete()
    if instanceof(self.sink, "IsoWorldInventoryObject") then
        self.sink:useFluid(ISPlagueDecontaminate.WATER)
    elseif self.sink:useFluid(ISPlagueDecontaminate.WATER) > 0 then
        self.sink:transmitModData()
    end
    return true
end

function ISPlagueDecontaminate:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return 400
end

function ISPlagueDecontaminate:new(character, sink)
    local o = ISBaseTimedAction.new(self, character)
    o.sink = sink
    o.maxTime = o:getDuration()
    o.forceProgressBar = true
    return o
end
