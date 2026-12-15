-- Keeps the zones of visited hearts populated.
if isClient() then return end

local Config = require "PlagueHearts/Config"
local EventBus = require "PlagueHearts/EventBus"
local Participation = require "PlagueHearts/core/Participation"
local Spawning = require "PlagueHearts/core/Spawning"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"

local Spawner = {}

local TRIES = 25          -- random squares tried per zombie
local EDGE_FROM = 0.75    -- waves appear between this share of the radius and the edge

local nextRefill = {}     -- heart id -> ms. Absent: the zone has not been filled since the server started.

-- Hearts a player is close enough to see working.
function Spawner.activeHearts(players, cfg)
    local list, alive = {}, State.alive()
    for i = 1, #alive do
        local heart = alive[i]
        for p = 1, #players do
            if heart.status == "materialized"
                and World.dist(heart.x, heart.y, players[p]:getX(), players[p]:getY()) <= cfg.tiers[heart.tier].radius + Config.ACTIVE_MARGIN then
                list[#list + 1] = heart
                break
            end
        end
    end
    return list
end

local function mark(zombie, heart, ability)
    local md = zombie:getModData()
    md.ph_heart, md.ph_tier, md.ph_ability = heart.id, heart.tier, ability
end

-- The game drops a zombie's ModData when its area unloads but keeps its outfit id, so marks are
-- remembered by that id and put back on the zombies found inside the zone.
local function remark(zombie, cfg)
    local id, hearts = tostring(zombie:getPersistentOutfitID()), State.get().hearts
    for _, heart in pairs(hearts) do
        local ability = heart.marks and heart.marks[id]
        if ability and World.dist(zombie:getX(), zombie:getY(), heart.x, heart.y) <= cfg.tiers[heart.tier].radius + Config.ACTIVE_MARGIN then
            mark(zombie, heart, ability)
            return
        end
    end
end

-- One pass over the loaded zombies: {list = marked zombies, count = heart id -> alive, total = alive}
function Spawner.scan(cfg)
    local result, zombies = { list = {}, count = {}, total = 0 }, getCell():getZombieList()
    for i = 0, zombies:size() - 1 do
        local zombie = zombies:get(i)
        if not zombie:isDead() then
            local md = zombie:getModData()
            if md.ph_heart == nil then
                md.ph_heart = false -- looked at
                remark(zombie, cfg)
            end
            if md.ph_heart then
                result.list[#result.list + 1] = zombie
                result.count[md.ph_heart] = (result.count[md.ph_heart] or 0) + 1
                result.total = result.total + 1
            end
        end
    end
    return result
end

local function hidden(x, y, players)
    for i = 1, #players do
        if World.dist(x, y, players[i]:getX(), players[i]:getY()) < Config.SPAWN_MIN_DIST then return false end
    end
    return true
end

-- Free loaded square between minRadius and maxRadius of the heart, away from every player.
local function pickSquare(heart, minRadius, maxRadius, players)
    for _ = 1, TRIES do
        local angle = World.rng(0, 359) * math.pi / 180
        -- sqrt: even density over the area
        local r = math.sqrt(minRadius * minRadius + (maxRadius * maxRadius - minRadius * minRadius) * World.rng(0, 1000) / 1000)
        local x, y = math.floor(heart.x + r * math.cos(angle)), math.floor(heart.y + r * math.sin(angle))
        local sq = World.dist(x, y, heart.x, heart.y) <= maxRadius and hidden(x, y, players) and World.square(x, y, 0)
        if sq and sq:getFloor() and not sq:isWaterSquare() and sq:isFree(false) then return sq end
    end
    return nil
end

-- Zombies added from Lua get 1.0 health; the game gives its own zombies this, by the Toughness of the zombie lore.
local function baseHealth()
    local lore = SandboxVars and SandboxVars.ZombieLore
    local toughness = lore and lore.Toughness or 2
    local base = toughness == 1 and 3.5 or toughness == 3 and 0.5 or toughness == 4 and World.rng(50, 350) / 100 or 1.5
    return base + World.rng(0, 30) / 100
end

local function spawnOne(heart, sq, cfg)
    local tier = cfg.tiers[heart.tier]
    local variant = Spawning.pickVariant(heart.tier, World.rng, cfg)
    local created = addZombiesInOutfit(sq:getX(), sq:getY(), 0, 1, variant.outfit, 50)
    if not created or created:size() == 0 then return false end
    local zombie = created:get(0)
    -- Set before the first network update: clients copy health and walk type when they receive a new zombie.
    zombie:setHealth(baseHealth() * tier.toughnessMult)
    if variant.sprinter then zombie:doSprinter() end
    mark(zombie, heart, variant.ability)
    heart.marks = heart.marks or {}
    heart.marks[tostring(zombie:getPersistentOutfitID())] = variant.ability
    return true
end

local function spawn(heart, n, minRadius, players, cfg)
    local done = 0
    for _ = 1, n do
        local sq = pickSquare(heart, minRadius, cfg.tiers[heart.tier].radius, players)
        if sq and spawnOne(heart, sq, cfg) then done = done + 1 end
    end
    return done
end

-- Up to n zombies at the edge of the zone. Returns how many appeared.
function Spawner.spawnWave(heart, n)
    local cfg = Config.get()
    local alive = Spawner.scan(cfg)
    n = math.min(n, Spawning.room(alive.count[heart.id] or 0, alive.total, cfg))
    return spawn(heart, n, cfg.tiers[heart.tier].radius * EDGE_FROM, World.players(), cfg)
end

-- Each vanilla hit leaves its author in getAttackedBy(); higher tiers add some damage to it.
local function extraDamage(players, cfg)
    for i = 1, #players do
        local player = players[i]
        local attacker = player:getAttackedBy()
        if attacker and instanceof(attacker, "IsoZombie") then
            player:setAttackedBy(nil)
            local tier = attacker:getModData().ph_tier
            local damage = tier and cfg.tiers[tier].extraDamage or 0
            if damage > 0 and not player:isDead() and not player:isGodMod() then
                player:getBodyDamage():ReduceGeneralHealth(damage)
                sendDamage(player)
            end
        end
    end
end

-- ~1 s loop.
function Spawner.tick()
    local cfg, players, now = Config.get(), World.players(), getTimestampMs()
    extraDamage(players, cfg)
    local hearts = Spawner.activeHearts(players, cfg)
    if #hearts == 0 then return end
    local alive = Spawner.scan(cfg)
    for i = 1, #hearts do
        local heart = hearts[i]
        if now >= (nextRefill[heart.id] or 0) then
            local missing = Spawning.deficit(heart, alive.count[heart.id] or 0, alive.total, cfg)
            if nextRefill[heart.id] then missing = math.min(missing, Config.REFILL_BATCH) end
            nextRefill[heart.id] = now + cfg.tiers[heart.tier].refillSeconds * 1000
            alive.total = alive.total + spawn(heart, missing, 0, players, cfg)
        end
    end
end

Events.OnZombieDead.Add(World.guard("zombie death", function(zombie)
    local md = zombie:getModData()
    if not md.ph_tier then return end
    local heart, killer = State.heart(md.ph_heart), zombie:getAttackedBy()
    if heart and heart.marks then heart.marks[tostring(zombie:getPersistentOutfitID())] = nil end
    if not killer or not instanceof(killer, "IsoPlayer") then return end
    if heart and heart.status ~= "destroyed" then Participation.record(heart, killer:getUsername(), "kill", 1, World.nowMin()) end
    EventBus.emit("OnPlagueZombieKilled", killer, md.ph_tier, md.ph_ability)
end))

return Spawner
