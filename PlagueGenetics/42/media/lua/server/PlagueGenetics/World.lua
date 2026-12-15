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

-- For an event that fires all the time: runs fn at most once every `ms` real milliseconds, guarded.
function World.every(ms, fn)
    local guarded, at = World.guard("the loop of " .. ms .. " ms", fn), nil
    return function()
        local now = getTimestampMs()
        if at and now >= at and now - at < ms then return end
        at = now
        guarded()
    end
end

-- around(original, self, ...) replaces class[method]. class: name of a global of the game.
function World.wrap(class, method, around)
    local original = _G[class] and _G[class][method]
    if not original then return World.log("ERROR: the game has no " .. class .. "." .. method .. ", what changes it will not work") end
    _G[class][method] = function(self, ...) return around(original, self, ...) end
end

-- In-game days since the world began.
function World.day() return math.floor(getGameTime():getWorldAgeHours() / 24) end

-- 0 <= n < 1
function World.random() return ZombRandFloat(0, 1) end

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

-- Tiles from an object of the game to a place, on the plane.
function World.distance(object, x, y) return math.sqrt((object:getX() - x) ^ 2 + (object:getY() - y) ^ 2) end

-- nil if it is not loaded.
function World.square(x, y, z) return getCell():getGridSquare(x, y, z) end

-- Safehouses go by their corner, "x,y": the game's own getId() changes with every restart.
local function idOf(safehouse) return safehouse:getX() .. "," .. safehouse:getY() end

-- Ids of the safehouses the user belongs to, {} if none. The game keeps the owner out of the member list.
function World.safehousesOf(username)
    local ids, list = {}, SafeHouse.getSafehouseList()
    if not list then return ids end
    for i = 0, list:size() - 1 do
        local safehouse = list:get(i)
        local members = safehouse:getPlayers()
        if safehouse:getOwner() == username or (members and members:contains(username)) then ids[#ids + 1] = idOf(safehouse) end
    end
    return ids
end

-- {id, members = list of usernames, the owner first} of the first safehouse that passes, or nil.
local function findSafehouse(passes)
    local list = SafeHouse.getSafehouseList()
    for i = 0, (list and list:size() or 0) - 1 do
        local safehouse = list:get(i)
        if passes(safehouse) then
            local owner, players = safehouse:getOwner(), safehouse:getPlayers()
            local members = { owner }
            for k = 0, (players and players:size() or 0) - 1 do
                if players:get(k) ~= owner then members[#members + 1] = players:get(k) end
            end
            return { id = idOf(safehouse), members = members }
        end
    end
    return nil
end

function World.safehouseAt(x, y) return findSafehouse(function(safehouse) return safehouse:containsLocation(x, y) end) end
function World.safehouseNamed(id) return findSafehouse(function(safehouse) return idOf(safehouse) == id end) end

return World
