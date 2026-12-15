-- "Instinto": a mark on the screen over each zombie that is near and the player cannot see. Only what this client already knows.
if isServer() then return end

local ClientState = require "PlagueGenetics/ClientState"

local Instinct = {}

local SCAN_MS = 300
local MAX_MARKS = 40
local TEXTURE = "media/textures/PlagueInstinctRing.png"
local SIZE = 1 / 30 -- of the height of the screen: about 1 cm on a desktop monitor

local marks, scannedAt = {}, nil -- list of {zombie, strength}

-- The game fades out what the player does not see: that is "out of sight", walls, back and darkness included.
local function isHidden(zombie, index) return zombie:getTargetAlpha(index) < 0.1 end

-- zombies: ArrayList. Returns the marks, at most MAX_MARKS. strength goes from 1 (here) to 0 (at the edge).
function Instinct.scan(player, zombies, radius)
    local found, index = {}, player:getPlayerNum()
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    for i = 0, zombies:size() - 1 do
        local zombie = zombies:get(i)
        local dx, dy = zombie:getX() - px, zombie:getY() - py
        local d2 = dx * dx + dy * dy
        if d2 <= radius * radius and math.abs(math.floor(zombie:getZ()) - pz) <= 1 and not zombie:isDead() and isHidden(zombie, index) then
            found[#found + 1] = { zombie = zombie, strength = 1 - math.sqrt(d2) / radius }
            if #found == MAX_MARKS then break end
        end
    end
    return found
end

-- The whole list is read a few times per second; in between only the marks are moved.
function Instinct.update()
    local now = getTimestampMs()
    if scannedAt and now >= scannedAt and now - scannedAt < SCAN_MS then return end
    scannedAt = now
    local client, player = ClientState.effects().client, getPlayer()
    if client and client.instinct and player and not player:isDead() and not player:isAsleep() then
        marks = Instinct.scan(player, getCell():getZombieList(), client.instinctRadius)
    elseif #marks > 0 then
        marks = {}
    end
end

function Instinct.draw()
    if #marks == 0 then return end
    local renderer, texture = getRenderer(), getTexture(TEXTURE)
    local size = math.floor(getCore():getScreenHeight() * SIZE)
    for i = 1, #marks do
        local zombie = marks[i].zombie
        local x = isoToScreenX(0, zombie:getX(), zombie:getY(), zombie:getZ() + 0.5) - size / 2
        local y = isoToScreenY(0, zombie:getX(), zombie:getY(), zombie:getZ() + 0.5) - size / 2
        renderer:render(texture, x, y, size, size, 1, 1, 1, 0.55 + 0.45 * marks[i].strength, nil)
    end
end

Events.OnTick.Add(Instinct.update)
Events.OnPreUIDraw.Add(Instinct.draw)

return Instinct
