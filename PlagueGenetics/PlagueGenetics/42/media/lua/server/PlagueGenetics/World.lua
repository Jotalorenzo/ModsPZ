-- Small helpers over the game API shared by the server modules.
if isClient() then return end

local World = {}

function World.log(text) print("[PlagueGenetics] " .. tostring(text)) end

-- A failure here must never break a loop of the game or an event of another mod.
function World.guard(name, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then World.log("ERROR in " .. name .. ": " .. tostring(err)) end
    end
end

-- Everybody connected, dead or alive. In single player, the local player.
function World.players()
    local list, online = {}, isServer() and getOnlinePlayers()
    if online then
        for i = 0, online:size() - 1 do list[#list + 1] = online:get(i) end
    elseif not isServer() and getPlayer() then
        list[1] = getPlayer()
    end
    return list
end

-- The connected player with that exact username, or nil.
function World.playerNamed(username)
    local players = World.players()
    for i = 1, #players do
        if players[i]:getUsername() == username then return players[i] end
    end
    return nil
end

-- nil if it is not loaded.
function World.square(x, y, z) return getCell():getGridSquare(x, y, z) end

-- Ids of the safehouses the user belongs to, {} if none. The game keeps the owner out of the member list.
-- The id is the corner of the safehouse: the game's own getId() changes with every restart.
function World.safehousesOf(username)
    local ids, list = {}, SafeHouse.getSafehouseList()
    if not list then return ids end
    for i = 0, list:size() - 1 do
        local safehouse = list:get(i)
        local members = safehouse:getPlayers()
        if safehouse:getOwner() == username or (members and members:contains(username)) then
            ids[#ids + 1] = safehouse:getX() .. "," .. safehouse:getY()
        end
    end
    return ids
end

return World
