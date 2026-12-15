-- The cough of "Pulmones de colmena", as the one of a cold: voice, words and, for who coughs, the gesture.
-- The server decides when (server/PlagueGenetics/MutationNoise.lua) and makes the noise that zombies hear.
--   cough {id = online id of who coughs}
if isServer() then return end

local Net = require "PlagueGenetics/Net"

local function cough(player)
    player:playerVoiceSound("Cough")
    player:Say(getText("IGUI_PlayerText_Cough"))
    if player ~= getPlayer() then return end
    player:setVariable("Ext", "Cough")
    player:reportEvent("EventDoExt")
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Net.MODULE or command ~= "cough" then return end
    local player = getPlayer()
    if isClient() then player = getPlayerByOnlineID(args.id) end -- nil if this client does not have him near
    if player and not player:isDead() then cough(player) end
end)
