-- Routes client commands. Handlers: fn(player, args). Admin handlers reject everybody else.
if isClient() then return end

local World = require "PlagueHearts/World"

local Commands = {}

local handlers = {}

function Commands.register(name, fn, adminOnly) handlers[name] = { fn = fn, adminOnly = adminOnly } end

function Commands.isAdmin(player)
    if not isServer() then return true end -- single player: your own world
    return tostring(player:getAccessLevel()):lower() == "admin"
end

function Commands.reply(player, command, args)
    if isServer() then sendServerCommand(player, "PlagueHearts", command, args)
    else triggerEvent("OnServerCommand", "PlagueHearts", command, args) end
end

function Commands.broadcast(command, args)
    if isServer() then sendServerCommand("PlagueHearts", command, args)
    else triggerEvent("OnServerCommand", "PlagueHearts", command, args) end
end

function Commands.dispatch(module, command, player, args)
    if module ~= "PlagueHearts" then return end
    local handler = handlers[command]
    if not handler or not player then return end
    if handler.adminOnly and not Commands.isAdmin(player) then
        World.log("rejected admin command '" .. tostring(command) .. "' from " .. tostring(player:getUsername()))
        return
    end
    handler.fn(player, args or {})
end

Events.OnClientCommand.Add(World.guard("client command", Commands.dispatch))

return Commands
