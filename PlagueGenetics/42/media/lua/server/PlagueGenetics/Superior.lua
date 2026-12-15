-- What makes a superior zombie: more health, harder hits and what it inherits from the mutations (Legacy.zombieBuffs).
--   toughness, sprint   the game's own health and walk, set before any client hears of the zombie: each client copies them then
--   damage              simulated: what its blow takes from a body part is taken again in part. Never the chance of a bite, the
--                       wound itself or the infection
--   night sense         simulated: in the dark and without a target, it notices somebody it has in sight further away than usual
-- Which zombies they are is up to Legacies.lua.
if isClient() then return end

local Catalog = require "PlagueGenetics/Catalog"
local Config = require "PlagueGenetics/Config"
local Legacy = require "PlagueGenetics/core/Legacy"
local Net = require "PlagueGenetics/Net"
local World = require "PlagueGenetics/World"
local WoundEffects = require "PlagueGenetics/WoundEffects"

local Superior = {}

local MAX_HEALTH = 30 -- the game sends it as a short, in thousandths
local REACH = 3 -- tiles
local FAR = 100 -- tiles: no client beyond can be moving that zombie
local IN_SIGHT = { Clear = true, ClearThroughOpenDoor = true, ClearThroughWindow = true }

local session = nil -- one for each start of the server

-- Right after it appears or is loaded from disk. The game saves neither the health nor the walk, but it does save the ModData:
-- the mark there says in which session they were set, so that nobody is made tougher twice.
-- Returns {damage = multiplier of its blows, nightRange = tiles, 0 without the mutation}.
function Superior.buff(zombie, legacy)
    local cfg, md = Config.get(), zombie:getModData()
    local buffs = Legacy.zombieBuffs(legacy.mutations, Catalog, cfg)
    local result = { damage = cfg.superiorDamageMult * buffs.damageMult, nightRange = buffs.nightSight and cfg.superiorNightRange * buffs.nightSense or 0 }
    session = session or getTimestampMs()
    if md.pg_session == session then return result end
    md.pg_session = session
    zombie:setHealth(math.min(MAX_HEALTH, zombie:getHealth() * cfg.superiorToughnessMult * buffs.toughnessMult))
    if buffs.sprinter and not zombie:isCrawling() then zombie:doSprinter() end
    return result
end

-- Zombies added from Lua get 1.0 health; the game gives its own zombies this, by the Toughness of the zombie lore.
local function baseHealth()
    local lore = SandboxVars and SandboxVars.ZombieLore
    local toughness = lore and lore.Toughness or 2
    local base = toughness == 1 and 3.5 or toughness == 3 and 0.5 or toughness == 4 and 0.5 + 3 * World.random() or 1.5
    return base + 0.3 * World.random()
end

-- A zombie to stand for one the game has lost. It has the sex and the mutations of the player but not his clothes or his things:
-- they were in the lost one, and if it ever came back they would exist twice.
function Superior.create(legacy)
    local created = addZombiesInOutfit(legacy.x, legacy.y, legacy.z, 1, "Generic0" .. (1 + math.floor(World.random() * 5)), legacy.female and 100 or 0)
    if not created or created:size() == 0 then return nil end
    local zombie = created:get(0)
    zombie:setHealth(baseHealth())
    return zombie
end

-- ---- Harder hits ----

local last = {} -- [username] = {player, parts}: the body of who has a superior zombie next to him

local function near(zombie, player)
    return math.floor(zombie:getZ()) == math.floor(player:getZ())
        and math.abs(zombie:getX() - player:getX()) <= REACH and math.abs(zombie:getY() - player:getY()) <= REACH
end

local function snapshot(player)
    local parts, seen = player:getBodyDamage():getBodyParts(), {}
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        seen[i] = { health = part:getHealth(), scratch = part:getScratchTime(), cut = part:getCutTime(), bite = part:getBiteTime() }
    end
    return { player = player, parts = seen }
end

-- The game says who hit last, but PlagueHearts clears it every second: then it is enough that this one is attacking him.
local function hitBy(zombie, player)
    local attacker = player:getAttackedBy()
    return (attacker == nil or attacker == zombie) and WoundEffects.isAttacking(zombie, player)
end

local function harder(player, old, mult)
    local parts, hurt = player:getBodyDamage():getBodyParts(), false
    for i = 0, parts:size() - 1 do
        local part, was = parts:get(i), old.parts[i]
        local fresh = part:getScratchTime() > was.scratch or part:getCutTime() > was.cut or part:getBiteTime() > was.bite
        local taken = was.health - part:getHealth()
        if fresh and taken > 0 then
            part:ReduceHealth(taken * (mult - 1))
            hurt = true
        end
    end
    if hurt then sendDamage(player) end
end

-- A few times per second. list: {zombie, damage} of the loaded superior zombies.
function Superior.hit(list)
    local players, seen = World.players(), {}
    for p = 1, #players do
        local player, beside, mult = players[p], false, 1
        if not player:isDead() and not player:isGodMod() then
            for i = 1, #list do
                if near(list[i].zombie, player) then
                    beside = true
                    if hitBy(list[i].zombie, player) then mult = math.max(mult, list[i].damage) end
                end
            end
        end
        if beside then
            local username = player:getUsername()
            local old = last[username]
            if mult > 1 and old and old.player == player then harder(player, old, mult) end
            seen[username] = snapshot(player)
        end
    end
    last = seen
end

-- ---- Night sense ----

local function inSight(zombie, player)
    local f = math.floor
    return IN_SIGHT[tostring(LosUtil.lineClear(getCell(), f(zombie:getX()), f(zombie:getY()), f(zombie:getZ()),
        f(player:getX()), f(player:getY()), f(player:getZ()), false))] == true
end

-- In the loop of 10 s. The client that moves the zombie is the one that can give it a target (client/PlagueGenetics/NightSense.lua).
function Superior.hunt(zombie, range)
    if range <= 0 or zombie:getTarget() or not getGameTime():isNight() then return end
    local players, prey, best = World.players(), nil, range
    for i = 1, #players do
        local player = players[i]
        local distance = World.distance(zombie, player:getX(), player:getY())
        if not player:isDead() and distance <= best and math.floor(player:getZ()) == math.floor(zombie:getZ()) and inSight(zombie, player) then
            prey, best = player, distance
        end
    end
    if not prey then return end
    if not isServer() then return zombie:spotted(prey, true) end
    for i = 1, #players do
        if World.distance(zombie, players[i]:getX(), players[i]:getY()) <= FAR then
            Net.send(players[i], "hunt", { zombie = zombie:getOnlineID(), player = prey:getOnlineID() })
        end
    end
end

return Superior
