-- Multiplayer: passes a player's open drawers and doors on to the other players nearby (only a look, nothing in
-- the world changes on the server).

local MODULE = "ShelfContents3D"
local RANGE = 60

local function onClientCommand(module, command, player, args)
    if module ~= MODULE or command ~= "open" or player == nil or type(args) ~= "table" then return end
    local d = args.d
    if type(d) ~= "string" or #d == 0 or #d > 8000 then return end
    local players = getOnlinePlayers and getOnlinePlayers() or nil
    if players == nil then return end
    local px, py = player:getX(), player:getY()
    local out = { d = d, p = player:getOnlineID() }
    for i = 0, players:size() - 1 do
        local o = players:get(i)
        if o ~= nil and o ~= player then
            local dx, dy = o:getX() - px, o:getY() - py
            if dx * dx + dy * dy <= RANGE * RANGE then
                sendServerCommand(o, MODULE, "open", out)
            end
        end
    end
end

if isServer() and Events ~= nil and Events.OnClientCommand ~= nil then
    Events.OnClientCommand.Add(onClientCommand)
end
