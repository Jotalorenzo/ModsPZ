-- The heart as a prop of the world. The server places a "PlagueHeart" object on its tile (server/Materialize.lua);
-- here each client gives that object the heart's own sprite, anchored on the tile, so the game draws it with the
-- world: lit by the square, behind walls and characters in front of it.
-- Nothing of this is sent or saved: setSprite does not touch the spriteName that the chunk saves, and offsets
-- and the animating flag are not saved either.
if isServer() then return end

local ClientState = require "PlagueHearts/ClientState"

local HeartProp = {}

HeartProp.FRAMES = 12                -- media/textures/PlagueHeart_T<tier>_00..11.png, one heartbeat
HeartProp.SIZE = { 292, 344, 396 }   -- texture size per tier, pixels (square)
HeartProp.ANCHOR_Y = 0.75            -- the tile centre sits this far down the texture
local RANGE = 60                     -- tiles: farther hearts keep their last frame
local RETRY_MS = 1000                -- looking for an object that is not loaded yet
local TILE_TOP = 32                  -- pixels from a tile's top corner to its centre (the anchor the game uses)

local props = {}                     -- heart id -> { obj, sprite, tier, frame }
local retryAt = {}                   -- heart id -> ms

function HeartProp.framePath(tier, frame)
    return "media/textures/PlagueHeart_T" .. tier .. "_" .. (frame < 10 and "0" or "") .. frame .. ".png"
end

-- Heartbeat frame (0-based); the beat quickens as the heart dies.
function HeartProp.frameAt(hp, now)
    local beatMs = 700 + 900 * hp
    return math.min(HeartProp.FRAMES - 1, math.floor((now % beatMs) / beatMs * HeartProp.FRAMES))
end

local function findObject(heart)
    local sq = getCell():getGridSquare(heart.x, heart.y, heart.z)
    local objects = sq and sq:getObjects()
    if not objects then return nil end
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if o:getName() == "PlagueHeart" and o:getModData().ph_id == heart.id then return o end
    end
    return nil
end

local function attach(heart, obj)
    local size = HeartProp.SIZE[heart.tier] or HeartProp.SIZE[1]
    -- Every heart gets its own sprite, so each one beats at its own pace.
    local sprite = getSpriteManager("PlagueHearts"):AddSprite(HeartProp.framePath(heart.tier, 0))
    obj:setSprite(sprite)
    obj:setOffsetX(size / 2)
    obj:setOffsetY(size * HeartProp.ANCHOR_Y - TILE_TOP)
    -- Drawn every frame instead of from the chunk's cached image, like fire: changing its texture costs nothing.
    obj:setAnimating(true)
    return { obj = obj, sprite = sprite, tier = heart.tier, frame = 0 }
end

local function valid(prop, heart)
    return prop and prop.tier == heart.tier and prop.obj:getSquare() ~= nil
end

function HeartProp.update()
    local player, now = ClientState.player(), getTimestampMs()
    if not player then return end
    local seen = {}
    for i = 1, #ClientState.hearts do
        local heart = ClientState.hearts[i]
        if heart.alive and ClientState.dist(heart, player:getX(), player:getY()) <= RANGE then
            seen[heart.id] = true
            local prop = props[heart.id]
            if not valid(prop, heart) then
                prop = nil
                if now >= (retryAt[heart.id] or 0) then
                    local obj = findObject(heart)
                    if obj then prop = attach(heart, obj) else retryAt[heart.id] = now + RETRY_MS end
                end
                props[heart.id] = prop
            end
            if prop then
                local frame = HeartProp.frameAt(heart.hp, now)
                if frame ~= prop.frame then
                    prop.sprite:LoadSingleTexture(HeartProp.framePath(prop.tier, frame))
                    prop.frame = frame
                end
            end
        end
    end
    local gone = {}
    for id in pairs(props) do if not seen[id] then gone[#gone + 1] = id end end
    for i = 1, #gone do props[gone[i]], retryAt[gone[i]] = nil, nil end
end

-- The prop this client made of a heart, if any.
function HeartProp.get(id) return props[id] end

Events.OnTick.Add(HeartProp.update)

return HeartProp
