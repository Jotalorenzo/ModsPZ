-- Spitters and exploders: who gets hit, and what acid does.
if isClient() then return end

local Abilities = require "PlagueHearts/core/Abilities"
local Commands = require "PlagueHearts/Commands"
local Config = require "PlagueHearts/Config"
local GearAdapter = require "PlagueHearts/GearAdapter"
local Spawner = require "PlagueHearts/Spawner"
local World = require "PlagueHearts/World"

local AbilitiesServer = {}

local SPIT_PARTS = { "Torso_Upper", "Torso_Lower", "UpperArm_L", "UpperArm_R", "ForeArm_L", "ForeArm_R", "Hand_L", "Hand_R" }
local POOL_PARTS = { "Foot_L", "Foot_R", "LowerLeg_L", "LowerLeg_R" }

local spits = {} -- in flight: {player, from, atMs}
local pools = {} -- {x, y, z, expiresS}

local function nowS() return getTimestampMs() / 1000 end
local function position(character) return { x = character:getX(), y = character:getY(), z = math.floor(character:getZ()) } end
local function exposed(player) return not player:isDead() and not player:isGodMod() and not player:getVehicle() end

-- Windows and closed doors stop acid.
function AbilitiesServer.lineOfSight(a, b)
    local f = math.floor
    local result = tostring(LosUtil.lineClear(getCell(), f(a.x), f(a.y), a.z, f(b.x), f(b.y), b.z, false))
    return result == "Clear" or result == "ClearThroughOpenDoor"
end

local function burn(player, damage, parts, cfg)
    local part = player:getBodyDamage():getBodyPart(BodyPartType[parts[World.rng(1, #parts)]])
    part:AddDamage(damage)
    if part:getBurnTime() <= 0 then part:setBurned() end
    sendDamage(player)
    local breached = Abilities.rollBreach(World.rng, cfg) and GearAdapter.breachOutermost(player) or nil
    Commands.reply(player, "acidHit", { breached = breached })
end

local function spitAtNearest(zombie, players, cfg)
    local from, md = position(zombie), zombie:getModData()
    local target, best
    for i = 1, #players do
        local d = World.dist(from.x, from.y, players[i]:getX(), players[i]:getY())
        if exposed(players[i]) and math.floor(players[i]:getZ()) == from.z and d <= cfg.spitRangeMax and (not best or d < best) then
            target, best = players[i], d
        end
    end
    -- The cheap checks go first: line of sight is only computed for spitters ready to fire.
    if not target or not Abilities.canSpit(best, true, nowS(), md.ph_spitS, cfg) then return end
    local at = position(target)
    if not AbilitiesServer.lineOfSight(from, at) then return end
    md.ph_spitS = nowS()
    spits[#spits + 1] = { player = target, at = at, resolveMs = getTimestampMs() + Config.SPIT_RESOLVE_MS }
    local sq = World.square(from.x, from.y, from.z)
    if sq then playServerSound("PlagueSpit", sq) end
    Commands.broadcast("spit", { from = from, to = at, ms = Config.SPIT_RESOLVE_MS })
end

-- Fast loop (~200 ms): lands the spits in flight.
function AbilitiesServer.resolve()
    if #spits == 0 then return end
    local cfg, flying, now = Config.get(), {}, getTimestampMs()
    for i = 1, #spits do
        local spit = spits[i]
        if now < spit.resolveMs then flying[#flying + 1] = spit
        elseif exposed(spit.player) and Abilities.spitHits(spit.at, position(spit.player)) then burn(spit.player, cfg.spitDamage, SPIT_PARTS, cfg) end
    end
    spits = flying
end

local function burnInPools(players, cfg)
    local alive, now = {}, nowS()
    for i = 1, #pools do if now <= pools[i].expiresS then alive[#alive + 1] = pools[i] end end
    pools = alive
    for i = 1, #players do
        for k = 1, #pools do
            if exposed(players[i]) and Abilities.inPool(position(players[i]), pools[k], now, cfg) then
                burn(players[i], cfg.acidPoolDamage, POOL_PARTS, cfg)
                break -- overlapping pools do not add up
            end
        end
    end
end

-- ~1 s loop.
function AbilitiesServer.tick()
    local cfg, players = Config.get(), World.players()
    if #pools > 0 then burnInPools(players, cfg) end
    if #Spawner.activeHearts(players, cfg) == 0 then return end
    local zombies = Spawner.scan(cfg).list
    for i = 1, #zombies do
        if zombies[i]:getModData().ph_ability == "spitter" and not zombies[i]:isOnFloor() then spitAtNearest(zombies[i], players, cfg) end
    end
end

Events.OnZombieDead.Add(World.guard("exploder", function(zombie)
    if zombie:getModData().ph_ability ~= "exploder" then return end
    local cfg, pool = Config.get(), position(zombie)
    pool.expiresS = nowS() + cfg.acidPoolSeconds
    pools[#pools + 1] = pool
    local sq = World.square(pool.x, pool.y, pool.z)
    if sq then playServerSound("PlagueBurst", sq) end
    Commands.broadcast("acidPool", { x = pool.x, y = pool.y, z = pool.z, radius = cfg.acidPoolRadius, seconds = cfg.acidPoolSeconds })
end))

return AbilitiesServer
