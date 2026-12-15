-- What the server last told this client. Display only: nothing here decides anything.
if isServer() then return end

local ClientState = { hearts = {}, contam = 0, level = 0, missing = {} }

local handlers = {}
-- fn(args) for a server command
function ClientState.on(command, fn) handlers[command] = fn end

ClientState.on("heartState", function(args) ClientState.hearts = args.hearts or {} end)
-- Between two heartState: each blow brings the life left (0 = destroyed).
ClientState.on("heartHp", function(args)
    for i = 1, #ClientState.hearts do
        local heart = ClientState.hearts[i]
        if heart.id == args.id then heart.hp, heart.alive = args.hp, args.hp > 0 end
    end
end)
ClientState.on("contamination", function(args)
    ClientState.contam, ClientState.level = args.value or 0, args.level or 0
    ClientState.protection, ClientState.tier, ClientState.missing = args.protection, args.tier, args.missing or {}
end)

-- Local player if there is one alive on screen.
function ClientState.player()
    local player = getPlayer()
    if not player or player:isDead() or not isIngameState() then return nil end
    return player
end

function ClientState.dist(heart, x, y)
    local dx, dy = heart.x - x, heart.y - y
    return math.sqrt(dx * dx + dy * dy)
end

Events.OnServerCommand.Add(function(module, command, args)
    if module == "PlagueHearts" and handlers[command] then handlers[command](args or {}) end
end)
Events.OnCreatePlayer.Add(function(_, player) sendClientCommand(player, "PlagueHearts", "requestSync", {}) end)

return ClientState
