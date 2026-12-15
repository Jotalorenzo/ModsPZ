-- Attacks on hearts, screams, destruction and the regeneration loop.
if isClient() then return end

local API = require "PlagueHearts/API"
local Commands = require "PlagueHearts/Commands"
local Config = require "PlagueHearts/Config"
local Drops = require "PlagueHearts/core/Drops"
local EventBus = require "PlagueHearts/EventBus"
local HeartHealth = require "PlagueHearts/core/HeartHealth"
local Materialize = require "PlagueHearts/Materialize"
local Participation = require "PlagueHearts/core/Participation"
local Spawner = require "PlagueHearts/Spawner"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"

local HeartCombat = {}

local GUN_CLUB_DAMAGE = 0.5   -- a firearm used for "attack the heart"
local SCREAM_HEARING = 120    -- tiles

local lastAttack = {}         -- username -> ms

local function inZone(heart, cfg)
    local players, list = World.players(), {}
    for i = 1, #players do
        if not players[i]:isDead() and World.dist(players[i]:getX(), players[i]:getY(), heart.x, heart.y) <= cfg.tiers[heart.tier].radius then
            list[#list + 1] = players[i]
        end
    end
    return list
end

local function weaponDamage(weapon)
    if weapon:isRanged() then return GUN_CLUB_DAMAGE end
    return HeartCombat.rollDamage(weapon)
end

function HeartCombat.rollDamage(weapon)
    local min, max = weapon:getMinDamage(), weapon:getMaxDamage()
    return min + (max - min) * World.rng(0, 100) / 100
end

local function scream(heart, pct, cfg)
    local sq = World.square(heart.x, heart.y, heart.z)
    if sq then playServerSound("PlagueHeartScream", sq) end
    Spawner.spawnWave(heart, cfg.tiers[heart.tier].waveSize)
    -- After the wave, so that it hears it too.
    addSound(nil, heart.x, heart.y, heart.z, SCREAM_HEARING, SCREAM_HEARING)
    Commands.broadcast("scream", { id = heart.id, x = heart.x, y = heart.y, pct = pct })
end

-- player: who landed the last blow, if anybody.
function HeartCombat.destroy(heart, player)
    if heart.status == "destroyed" then return false end
    local cfg = Config.get()
    heart.status, heart.hp = "destroyed", 0
    heart.dissipateFrom = World.nowMin()
    heart.marks = nil
    Commands.broadcast("heartHp", { id = heart.id, hp = 0 })
    local participants = Participation.finalize(heart, World.nowMin(), cfg.participationWindowMin)
    local sq = Materialize.remove(heart)
    if sq then
        playServerSound("PlagueHeartScream", sq)
        local ctx = API.context(player, heart, { participants = participants })
        for _ = 1, Drops.fragmentCount(heart.tier, World.rng, cfg, ctx) do
            sq:AddWorldInventoryItem(Drops.FRAGMENT, World.rng(20, 80) / 100, World.rng(20, 80) / 100, 0)
        end
    end
    EventBus.emit("OnPlagueHeartDestroyed", heart, participants)
    World.log("heart " .. heart.id .. " destroyed")
    return true
end

-- Takes life from a heart on behalf of a player, if known (bombs may belong to nobody). Returns the damage done.
local function hurt(heart, player, base)
    local cfg = Config.get()
    local damage = API.applyModifiers("heartDamage", base, API.context(player, heart))
    damage = damage / (1 + cfg.heartHPPerPlayer * math.max(0, #inZone(heart, cfg) - 1))
    if player then Participation.record(heart, player:getUsername(), "damage", math.min(damage, heart.hp), World.nowMin()) end
    local result = HeartHealth.applyDamage(heart, damage)
    if result.destroyed then HeartCombat.destroy(heart, player) -- tells the clients itself
    else
        Commands.broadcast("heartHp", { id = heart.id, hp = heart.hp / heart.maxHp })
        for i = 1, #result.screams do scream(heart, result.screams[i], cfg) end
    end
    return damage
end

-- One blow. Everything is checked here; the client only says "I am attacking". Returns the damage done or nil.
function HeartCombat.onAttack(player, heartId)
    local heart, now, name = State.heart(heartId), getTimestampMs(), player:getUsername()
    if not heart or heart.status ~= "materialized" or player:isDead() then return nil end
    if now - (lastAttack[name] or -Config.ATTACK_MIN_INTERVAL_MS) < Config.ATTACK_MIN_INTERVAL_MS then return nil end
    if World.dist(player:getX(), player:getY(), heart.x + 0.5, heart.y + 0.5) > Config.ATTACK_RANGE + 0.5
        or math.floor(player:getZ()) ~= heart.z then return nil end
    local weapon = player:getPrimaryHandItem()
    if not weapon or not instanceof(weapon, "HandWeapon") or weapon:isBroken() then return nil end
    lastAttack[name] = now
    return hurt(heart, player, weaponDamage(weapon))
end

-- Glass stops neither bullets nor blasts; walls and closed doors do.
local function reaches(x, y, heart)
    local result = tostring(LosUtil.lineClear(getCell(), math.floor(x), math.floor(y), heart.z, heart.x, heart.y, heart.z, false))
    return result ~= "Blocked" and result ~= "ClearThroughClosedDoor"
end

-- The nearest heart in the line of fire, from inside its zone.
local function heartInSight(player, range)
    local px, py, z = player:getX(), player:getY(), math.floor(player:getZ())
    local dx, dy = player:getForwardDirectionX(), player:getForwardDirectionY()
    local length = math.sqrt(dx * dx + dy * dy)
    if length == 0 then return nil end
    local cfg, alive, best, bestAlong = Config.get(), State.alive(), nil, nil
    for i = 1, #alive do
        local heart = alive[i]
        local hx, hy = heart.x + 0.5 - px, heart.y + 0.5 - py
        local along, off = (hx * dx + hy * dy) / length, math.abs(hx * dy - hy * dx) / length
        if heart.status == "materialized" and heart.z == z and along > 0 and off <= Config.SHOT_WIDTH
            and along <= math.min(range, cfg.tiers[heart.tier].radius) and (not best or along < bestAlong) then
            best, bestAlong = heart, along
        end
    end
    return best and reaches(px, py, best) and best or nil
end

-- The game raises this on the server for every shot of a firearm, whatever it hits, so the client has nothing to say here.
function HeartCombat.onShot(player, weapon)
    if not weapon or not instanceof(player, "IsoPlayer") or player:isDead() or not weapon:isRanged() then return end
    local heart = heartInSight(player, weapon:getMaxRange(player))
    if not heart then return end
    local sq = World.square(heart.x, heart.y, heart.z)
    if sq then playServerSound("PlagueHeartHit", sq) end
    hurt(heart, player, HeartCombat.rollDamage(weapon) * Config.SHOT_DAMAGE_MULT)
end

Events.OnWeaponSwingHitPoint.Add(World.guard("shot", HeartCombat.onShot))

local blasts = {} -- about to land: {heart, player, damage, atMs}

-- Raised on the server by anything that goes off: thrown, timed, remote or sensor.
function HeartCombat.onExplosion(trap, sq)
    if not trap or not sq then return end
    local power, range = trap:getExplosionPower(), trap:getExplosionRange()
    if power <= 0 or range <= 0 then power, range = trap:getFireStartingEnergy(), trap:getFireRange() end
    if power <= 0 or range <= 0 then return end
    local attacker, alive = trap:getAttacker(), State.alive()
    if not instanceof(attacker, "IsoPlayer") then attacker = nil end
    for i = 1, #alive do
        local heart = alive[i]
        local dist = World.dist(sq:getX(), sq:getY(), heart.x, heart.y)
        if heart.status == "materialized" and heart.z == sq:getZ() and dist <= range and reaches(sq:getX(), sq:getY(), heart) then
            blasts[#blasts + 1] = { heart = heart, player = attacker, damage = power * Config.BLAST_DAMAGE_MULT * (1 - 0.5 * dist / range), atMs = getTimestampMs() + Config.BLAST_DELAY_MS }
        end
    end
end

function HeartCombat.resolveBlasts()
    local now, waiting, due = getTimestampMs(), {}, {}
    for i = 1, #blasts do
        local list = now >= blasts[i].atMs and due or waiting
        list[#list + 1] = blasts[i]
    end
    blasts = waiting
    for i = 1, #due do
        if due[i].heart.status == "materialized" then hurt(due[i].heart, due[i].player, due[i].damage) end
    end
end

Events.OnThrowableExplode.Add(World.guard("explosion", HeartCombat.onExplosion))

-- ~10 s loop.
function HeartCombat.tick()
    local cfg, now, alive = Config.get(), World.nowMin(), State.alive()
    for i = 1, #alive do
        local heart = alive[i]
        local hurt = heart.hp < heart.maxHp
        HeartHealth.regen(heart, now, #inZone(heart, cfg), cfg)
        if hurt and heart.hp >= heart.maxHp then heart.participation = {} end -- whole again: the next fight starts from zero
    end
end

return HeartCombat
