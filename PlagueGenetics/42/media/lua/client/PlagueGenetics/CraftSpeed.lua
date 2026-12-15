-- The crafting bar of "Maestro artesano". The server times the action by itself (ActionEffects.lua); this keeps the bar in step.
if isServer() then return end

local ClientState = require "PlagueGenetics/ClientState"

Events.OnGameStart.Add(function()
    if not isClient() or not ISHandcraftAction then return end -- in single player the server side has already done it
    local original = ISHandcraftAction.getDuration
    function ISHandcraftAction:getDuration()
        local time, speed = original(self), ClientState.effects().craftSpeed
        if speed and time > 1 and self.character == getPlayer() then return time / speed end
        return time
    end
end)
