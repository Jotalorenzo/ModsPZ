-- ~10 s loop: who is inside a spore zone, how well protected, and what that does to them.
if isClient() then return end

local API = require "PlagueHearts/API"
local Commands = require "PlagueHearts/Commands"
local Config = require "PlagueHearts/Config"
local Contamination = require "PlagueHearts/core/Contamination"
local EventBus = require "PlagueHearts/EventBus"
local GearAdapter = require "PlagueHearts/GearAdapter"
local Participation = require "PlagueHearts/core/Participation"
local Protection = require "PlagueHearts/core/Protection"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"

local Zones = {}

Zones.PERIOD_MS = 10000
local MAX_DT_MIN = 0.5       -- a server hiccup is not exposure
local MAX_GAME_MIN = 15      -- credited per cycle, whatever the day length or fast forward
local DECON_MS = 30000       -- how long one wash keeps cleaning
-- Per cycle while at each level. foodSickness is a floor (the vanilla sick moodle), the others add up.
local EFFECTS = {
    { foodSickness = 30 },
    { foodSickness = 55, endurance = 0.05, fatigue = 0.005 },
    { foodSickness = 80, endurance = 0.1, fatigue = 0.01 },
}

local lastTick, lastGameMin = nil, nil
local inside = {}    -- username -> heart id, for enter/exit events
local deconUntil = {} -- username -> ms
local synced = {}    -- username -> true while the client has something to clear

-- Living heart whose zone covers the point (highest tier if several).
function Zones.heartAt(x, y)
    local tiers, best = Config.get().tiers, nil
    for _, heart in pairs(State.get().hearts) do
        if heart.status ~= "destroyed" and World.dist(x, y, heart.x, heart.y) <= tiers[heart.tier].radius
            and (not best or heart.tier > best.tier) then
            best = heart
        end
    end
    return best
end

-- 1 for a living heart, falling to 0 while a destroyed one clears up.
function Zones.sporeFactor(heart, cfg)
    if heart.status ~= "destroyed" then return 1 end
    local elapsed = World.nowMin() - (heart.dissipateFrom or 0)
    if cfg.dissipateMin <= 0 then return 0 end
    return math.max(0, 1 - elapsed / cfg.dissipateMin)
end

-- heart, density of the spores at a point, or nil. Includes zones still clearing up.
function Zones.sporesAt(x, y)
    local cfg = Config.get()
    local best = Zones.heartAt(x, y)
    if best then return best, cfg.tiers[best.tier].sporeDensity end
    local density = 0
    for _, heart in pairs(State.get().hearts) do
        if World.dist(x, y, heart.x, heart.y) <= cfg.tiers[heart.tier].radius then
            local d = cfg.tiers[heart.tier].sporeDensity * Zones.sporeFactor(heart, cfg)
            if d > density then best, density = heart, d end
        end
    end
    if best then return best, density end
    return nil
end

local function infect(player)
    local body = player:getBodyDamage()
    if body:isInfected() then return end
    body:setInfected(true) -- the game picks onset and mortality from the sandbox settings, as after a bite
    sendDamage(player)
end

local function applyEffects(player, level, cfg)
    if level == 0 then return end
    if level == 4 then
        if cfg.infectAt100 then infect(player) end
        level = 3
    end
    local effect, stats = EFFECTS[level], player:getStats()
    local function sync(stat) syncPlayerStats(player, SyncPlayerStatsPacket.getBitMaskForStat(stat)) end
    if stats:get(CharacterStat.FOOD_SICKNESS) < effect.foodSickness then
        stats:set(CharacterStat.FOOD_SICKNESS, effect.foodSickness)
        sync(CharacterStat.FOOD_SICKNESS)
    end
    if effect.endurance then
        stats:remove(CharacterStat.ENDURANCE, effect.endurance); sync(CharacterStat.ENDURANCE)
        stats:add(CharacterStat.FATIGUE, effect.fatigue); sync(CharacterStat.FATIGUE)
    end
end

local function crossing(player, name, heart)
    local before = inside[name]
    local now = heart and heart.id or nil
    if before == now then return end
    inside[name] = now
    local left = before and State.heart(before)
    if left then EventBus.emit("OnPlagueZoneExit", player, left) end
    if heart then EventBus.emit("OnPlagueZoneEnter", player, heart) end
end

-- What a client needs to draw: the hearts around the player.
local function nearbyHearts(player, cfg)
    local list = {}
    for _, heart in pairs(State.get().hearts) do
        local factor = Zones.sporeFactor(heart, cfg)
        if factor > 0 and World.dist(player:getX(), player:getY(), heart.x, heart.y) <= cfg.tiers[heart.tier].radius + Config.PLUME_RANGE then
            list[#list + 1] = { id = heart.id, x = heart.x, y = heart.y, z = heart.z, tier = heart.tier, radius = cfg.tiers[heart.tier].radius,
                hp = heart.hp / heart.maxHp, alive = heart.status ~= "destroyed", factor = factor }
        end
    end
    return list
end

function Zones.sync(player, heart, protection, missing)
    local cfg, name = Config.get(), player:getUsername()
    local contam = State.player(name).contam
    local hearts = nearbyHearts(player, cfg)
    if #hearts > 0 or contam > 0 or synced[name] then
        Commands.reply(player, "heartState", { hearts = hearts })
        Commands.reply(player, "contamination", { value = contam, level = Contamination.level(contam, cfg), protection = protection,
            tier = heart and heart.tier or nil, missing = missing or {} })
    end
    synced[name] = #hearts > 0 or contam > 0 or nil
end

local function update(player, dtMin, gameMin, cfg)
    local name = player:getUsername()
    local record = State.player(name)
    if player:isDead() then
        record.died = true
        inside[name] = nil
        return
    end
    if record.died then record.died, record.contam = nil, 0 end -- a new character

    local heart, density = Zones.sporesAt(player:getX(), player:getY())
    crossing(player, name, heart and heart.status ~= "destroyed" and heart or nil)
    local protection, missing
    if inside[name] then Participation.record(heart, name, "time", gameMin, World.nowMin()) end
    if heart then
        local ctx = API.context(player, heart)
        GearAdapter.drain(player, math.max(0, API.applyModifiers("filterDrain", cfg.tiers[heart.tier].filterDrainMult, ctx)), dtMin)
        local gear = GearAdapter.read(player)
        protection, missing = Protection.compute(gear, heart.tier, ctx), Protection.missing(gear, heart.tier)
        density = math.max(0, API.applyModifiers("contaminationRate", density, ctx))
        if player:isGodMod() then density = 0 end
    end
    if heart or record.contam > 0 then
        local decon = (deconUntil[name] or 0) > getTimestampMs()
        local fallFactor = 1
        if not heart and not decon then fallFactor = math.max(0, API.applyModifiers("contaminationFall", 1, API.context(player))) end
        record.contam = Contamination.step(record.contam, dtMin, { inZone = heart ~= nil, density = density,
            protection = protection, decon = decon, fallFactor = fallFactor, cfg = cfg })
        applyEffects(player, Contamination.level(record.contam, cfg), cfg)
    end
    Zones.sync(player, heart, protection, missing)
end

function Zones.tick()
    local now, cfg = getTimestampMs(), Config.get()
    local dtMin = math.min(MAX_DT_MIN, (now - (lastTick or now - Zones.PERIOD_MS)) / 60000)
    lastTick = now
    local gameNow = World.nowMin()
    local gameMin = math.min(MAX_GAME_MIN, gameNow - (lastGameMin or gameNow))
    lastGameMin = gameNow
    local players = World.players()
    for i = 1, #players do World.guard("zones", update)(players[i], dtMin, gameMin, cfg) end
end

function Zones.startDecon(player) deconUntil[player:getUsername()] = getTimestampMs() + DECON_MS end

-- Washing yourself or your clothes decontaminates. complete() runs on the server in multiplayer.
local function hookWash(class)
    if not class or not class.complete then return end
    local original = class.complete
    function class:complete()
        World.guard("decontamination", Zones.startDecon)(self.character)
        return original(self)
    end
end
hookWash(ISWashYourself)
hookWash(ISWashClothing)
hookWash(ISPlagueDecontaminate)

Commands.register("requestSync", function(player)
    synced[player:getUsername()] = true
    Zones.sync(player, Zones.heartAt(player:getX(), player:getY()))
end)

return Zones
