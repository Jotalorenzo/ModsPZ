-- Making the injection of a mutation at a laboratory station. The server runs complete() and measures the time by itself.
-- The game builds this action again on the server from the parameters of new(), so each one is kept in a field of the same name.
require "TimedActions/ISBaseTimedAction"
local Config = require "PlagueGenetics/Config"
local LabItems = require "PlagueGenetics/LabItems"
local Mutations = require "PlagueGenetics/core/Mutations"

ISPlagueGeneticsSynthesize = ISBaseTimedAction:derive("ISPlagueGeneticsSynthesize")

local DURATION = 600

function ISPlagueGeneticsSynthesize:isValid()
    return Mutations.missing(LabItems.carried(self.character:getInventory()), Config.get()) == nil
end

function ISPlagueGeneticsSynthesize:waitToStart()
    if not self.station then return false end
    self.character:faceThisObject(self.station)
    return self.character:shouldBeTurning()
end

function ISPlagueGeneticsSynthesize:start()
    self:setActionAnim(CharacterActionAnims.Craft)
    self:setOverrideHandModels(nil, nil)
end

function ISPlagueGeneticsSynthesize:complete()
    require("PlagueGenetics/Lab").synthesize(self.character, self.mutId)
    return true
end

function ISPlagueGeneticsSynthesize:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return DURATION
end

-- station, the object to look at, is set by the client afterwards: the server looks for one by itself.
function ISPlagueGeneticsSynthesize:new(character, mutId)
    local o = ISBaseTimedAction.new(self, character)
    o.mutId = mutId
    o.maxTime = o:getDuration()
    return o
end
