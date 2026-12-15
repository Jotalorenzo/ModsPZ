-- Injecting a mutation into oneself or a player within reach. The server runs complete() and measures the time by itself.
-- The game builds this action again on the server from the parameters of new(), so each one is kept in a field of the same name.
require "TimedActions/ISBaseTimedAction"
local Config = require "PlagueGenetics/Config"
local LabItems = require "PlagueGenetics/LabItems"

ISPlagueGeneticsInject = ISBaseTimedAction:derive("ISPlagueGeneticsInject")

local DURATION = 200

-- The client stops it when the target walks away. What really counts is checked by server/PlagueGenetics/Lab.lua at the end.
function ISPlagueGeneticsInject:isValid()
    if not self.target or self.target:isDead() then return false end
    local dx, dy, range = self.target:getX() - self.character:getX(), self.target:getY() - self.character:getY(), Config.get().injectRange
    return dx * dx + dy * dy <= range * range
        and self.character:getInventory():getAllTypeRecurse(LabItems.injection(tostring(self.mutId))):size() > 0
end

function ISPlagueGeneticsInject:waitToStart()
    if self.target == self.character then return false end
    self.character:faceThisObject(self.target)
    return self.character:shouldBeTurning()
end

function ISPlagueGeneticsInject:start()
    self:setActionAnim(CharacterActionAnims.Bandage)
    self:setAnimVariable("BandageType", "LeftArm")
    self:setOverrideHandModels(nil, nil)
end

function ISPlagueGeneticsInject:complete()
    require("PlagueGenetics/Lab").inject(self.character, self.target, self.mutId, self.lifeId, self.targetLifeId)
    return true
end

function ISPlagueGeneticsInject:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return DURATION
end

-- lifeId: the life of who injects, as his client knows it. The one of the target is only known by the server.
function ISPlagueGeneticsInject:new(character, target, mutId, lifeId)
    local o = ISBaseTimedAction.new(self, character)
    o.target, o.mutId, o.lifeId = target, mutId, lifeId
    if target and not isClient() then o.targetLifeId = require("PlagueGenetics/Lab").lifeOf(target) end
    o.maxTime = o:getDuration()
    return o
end
