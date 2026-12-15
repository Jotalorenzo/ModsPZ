-- Messages from the server to the clients. The server sends keys and data; the client translates.
local Net = { MODULE = "PlagueGenetics" }

function Net.send(player, command, args)
    if isServer() then sendServerCommand(player, Net.MODULE, command, args)
    else triggerEvent("OnServerCommand", Net.MODULE, command, args) end -- single player
end

function Net.broadcast(command, args)
    if isServer() then sendServerCommand(Net.MODULE, command, args)
    else triggerEvent("OnServerCommand", Net.MODULE, command, args) end
end

-- A notice on the player's screen. The kinds are in client/PlagueGenetics/Notifications.lua.
function Net.notify(player, kind, data) Net.send(player, "notify", { kind = kind, data = data }) end

return Net
