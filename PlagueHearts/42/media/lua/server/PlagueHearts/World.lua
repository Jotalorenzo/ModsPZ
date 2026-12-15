-- Small helpers over the game API shared by the server modules.
local World = {}

-- Both ends inclusive, as the core modules expect.
function World.rng(min, max) return ZombRand(min, max + 1) end

function World.nowMin() return GameTime.getInstance():getWorldAgeHours() * 60 end
function World.day() return math.floor(GameTime.getInstance():getWorldAgeHours() / 24) end

function World.log(text) print("[PlagueHearts] " .. tostring(text)) end

-- Living players: everybody online on a server, the local player in single player.
function World.players()
    local list, online = {}, isServer() and getOnlinePlayers()
    if online then
        for i = 0, online:size() - 1 do list[#list + 1] = online:get(i) end
    elseif not isServer() and getPlayer() then
        list[1] = getPlayer()
    end
    return list
end

function World.dist(ax, ay, bx, by) local dx, dy = ax - bx, ay - by; return math.sqrt(dx * dx + dy * dy) end

function World.square(x, y, z) return getCell():getGridSquare(x, y, z) end

-- Walkable square nearest to (x, y), inside the same room (or outdoors) as that point. excludeCentre skips the point itself.
function World.freeSquareNear(x, y, z, maxRadius, excludeCentre)
    local centre = World.square(x, y, z)
    if not centre then return nil end
    local room = centre:getRoom()
    for r = excludeCentre and 1 or 0, maxRadius do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local sq = World.square(x + dx, y + dy, z)
                    if sq and sq:getRoom() == room and sq:getFloor() and not sq:isWaterSquare() and sq:isFree(false) then
                        return sq
                    end
                end
            end
        end
    end
    return nil
end

-- Event payloads and prints must never break a game loop.
function World.guard(name, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then World.log("ERROR in " .. name .. ": " .. tostring(err)) end
    end
end

return World
