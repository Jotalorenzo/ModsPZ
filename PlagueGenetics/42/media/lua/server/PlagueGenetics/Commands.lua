-- Routes client commands. Handlers: fn(player, args). Those registered with {admin = true} reject everybody else.
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local Net = require "PlagueGenetics/Net"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local Commands = {}

local handlers = {}

function Commands.register(name, fn, options)
    handlers[name] = { fn = fn, admin = options ~= nil and options.admin == true }
end

function Commands.isAdmin(player)
    if not isServer() then return true end -- single player: your own world
    return tostring(player:getAccessLevel()):lower() == "admin"
end

-- args comes from the client: handlers check everything in it.
function Commands.dispatch(module, command, player, args)
    if module ~= Net.MODULE then return end
    local handler = handlers[command]
    if not handler or not player then return end
    if handler.admin and not Commands.isAdmin(player) then
        World.log("rejected admin command '" .. tostring(command) .. "' from " .. tostring(player:getUsername()))
        return
    end
    handler.fn(player, type(args) == "table" and args or {})
end

local syncs = {}
-- fn(player) sends that player more of what his client has to know, each time it asks.
function Commands.onSync(name, fn) syncs[#syncs + 1] = World.guard(name, fn) end

-- The client sends it when its character appears. 42.22 has no server event for a player connecting.
Commands.register("requestSync", function(player)
    local username = player:getUsername()
    local award = State.claim(username)
    State.changed(username) -- the player has just appeared: the state is sent once, with whatever was paid
    for i = 1, #syncs do syncs[i](player) end
    if not award then return end
    World.log(username .. " connected and was paid " .. award.points .. " pending points (T" .. award.maxTier .. ")")
    Net.notify(player, "points", { points = award.points, tier = award.maxTier, participated = true, pending = true })
end)

Init.onReady(function() Events.OnClientCommand.Add(World.guard("client command", Commands.dispatch)) end)

return Commands
