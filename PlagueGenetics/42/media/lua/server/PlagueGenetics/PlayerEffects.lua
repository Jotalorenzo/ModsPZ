-- What the perks, mutations and rejection effects of a character do in the game. The numbers come from core/Effects.lua.
--   here             the cached effects of each player, traits, weight and panic on every change, and the loop of 10 s that corrects
--                    what the game did to hunger, thirst, stamina, temperature, wounds and colds since the last pass
--   TraitEffects     which traits a perk gave or took
--   WoundEffects     cancelled scratches          SkillEffects   experience and weapon wear
--   Bleeding         the health lost by bleeding
--   ActionEffects    crafting, eating, medicine   SensePlague    hearts on the map
--   Sickness         the nausea of a rejection    MutationNoise  coughs and louder steps
-- The client applies the rest (weapon damage against zombies, crafting time, instinct, sight, speed, aim) from playerState.effects.
if isClient() then return end

local Catalog = require "PlagueGenetics/Catalog"
local Config = require "PlagueGenetics/Config"
local Effects = require "PlagueGenetics/core/Effects"
local Init = require "PlagueGenetics/Init"
local State = require "PlagueGenetics/State"
local TraitEffects = require "PlagueGenetics/TraitEffects"
local World = require "PlagueGenetics/World"

local PlayerEffects = {}

local INTERVAL_MS = 10000
local NOBODY = { perks = {} }

-- [username] = effects. Config.get() is not read in every hit or tick: they are worked out again when the record changes, and in
-- each pass of the loop, because an admin can change the sandbox options during the session.
local cache = {}

-- The effects of that player, read only. Never makes a record for a name that has none.
function PlayerEffects.of(username)
    if not cache[username] then
        cache[username] = Effects.forPlayer(State.get().players[username] or NOBODY, Catalog, Config.get())
    end
    return cache[username]
end

-- ---- Weight ----

local carrying = {} -- [username] = {player, original}: whose limit was changed. The game does not save it: a new player object starts clean.

-- The game works out the limit all the time as floor(floor(base * strength) * delta), and only delta is free.
local function applyCarry(player, bonus)
    local username = player:getUsername()
    local mine = carrying[username]
    if mine and mine.player ~= player then mine = nil end
    if bonus == 0 then
        if mine then player:setMaxWeightDelta(mine.original) end
        carrying[username] = nil
        return
    end
    mine = mine or { player = player, original = player:getMaxWeightDelta() }
    carrying[username] = mine
    local normal = math.floor(player:getMaxWeightBase() * player:getWeightMod())
    if normal > 0 then player:setMaxWeightDelta(mine.original * (normal + bonus + 0.01) / normal) end
end

-- ---- Panic ----

local scared = {} -- [username] = {player, original}. Not saved by the game either.

-- What each zombie that comes into sight adds to the panic.
local function applyPanic(player, rate)
    local username = player:getUsername()
    local mine = scared[username]
    if mine and mine.player ~= player then mine = nil end
    if not mine and rate == 1 then scared[username] = nil return end
    local body = player:getBodyDamage()
    mine = mine or { player = player, original = body:getPanicIncreaseValue() }
    body:setPanicIncreaseValue(mine.original * rate)
    scared[username] = rate ~= 1 and mine or nil
end

-- ---- On a change ----

-- After a purchase, when the player appears, after a reset and after an injection. State.changed calls it too.
function PlayerEffects.apply(player, pdata)
    local username = player:getUsername()
    cache[username] = nil
    if player:isDead() then return TraitEffects.forget(pdata) end
    local e = PlayerEffects.of(username)
    TraitEffects.reconcile(player, pdata, e.traits)
    applyCarry(player, e.carryBonus)
    applyPanic(player, e.panicRate)
end

State.onChanged(function(username)
    cache[username] = nil
    local player = World.playerNamed(username)
    if player then PlayerEffects.apply(player, State.player(username)) end
end)

-- The next character must not inherit the account of what was done to this one.
function PlayerEffects.onDeath(character)
    if not instanceof(character, "IsoPlayer") then return end
    local username = character:getUsername()
    local pdata = username and State.get().players[username]
    if pdata then TraitEffects.forget(pdata) end
end

-- ---- The loop ----

-- Net changes of the game corrected in each pass. direction: 1 = its rises, -1 = its drops.
-- Stamina is left alone while asleep: sleeping is ruled by the server options.
local STATS = {
    { stat = "HUNGER", field = "hungerRate", direction = 1 },
    { stat = "THIRST", field = "thirstRate", direction = 1 },
    { stat = "ENDURANCE", field = "staminaRegen", direction = 1, awake = true },
    { stat = "ENDURANCE", field = "staminaDrain", direction = -1, awake = true },
}

-- Healing times of a body part: they go down until the wound is healed, except the stitches, which go up to 50.
-- Bites are not here: a part that has one is skipped whole.
local WOUNDS = {
    { "getScratchTime", "setScratchTime" }, { "getCutTime", "setCutTime" }, { "getDeepWoundTime", "setDeepWoundTime" },
    { "getBurnTime", "setBurnTime" }, { "getFractureTime", "setFractureTime" }, { "getBleedingTime", "setBleedingTime" },
    { "getStitchTime", "setStitchTime", up = 50 },
}
local ALMOST = 0.001 -- the game itself finishes the healing, when its own step goes below 0

local function correctStats(player, e, old)
    local stats, asleep, values = player:getStats(), player:isAsleep(), {}
    for _, rule in ipairs(STATS) do
        if e[rule.field] ~= 1 and not (rule.awake and asleep) then
            local stat = CharacterStat[rule.stat]
            local now = stats:get(stat)
            local fixed = Effects.correct(old and old[rule.stat], now, e[rule.field], rule.direction, stat:getMinimumValue(), stat:getMaximumValue())
            if fixed ~= now then stats:set(stat, fixed) end
            values[rule.stat] = fixed
        end
    end
    return values
end

local function correctWounds(player, rate, old)
    if rate == 1 then return nil end
    local parts, values = player:getBodyDamage():getBodyParts(), {}
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        if part:getBiteTime() <= 0 then
            local mine, before = {}, old and old[i]
            for w, wound in ipairs(WOUNDS) do
                local now = part[wound[1]](part)
                if now > 0 then
                    local fixed = Effects.correct(before and before[w], now, rate, wound.up and 1 or -1, ALMOST, wound.up or 1000)
                    if fixed ~= now then part[wound[2]](part, fixed) end
                    mine[w] = fixed
                end
            end
            values[i] = mine
        end
    end
    return values
end

-- The game moves the core half way to the temperature stat when they differ, so twice the correction is asked for.
local function correctTemperature(player, tolerance, old)
    local regulator = tolerance ~= 1 and player:getBodyDamage():getThermoregulator()
    if not regulator then return nil end
    local now = regulator:getCoreTemperature()
    local fixed = Effects.temperature(old, now, tolerance, regulator:getSetPoint())
    if fixed ~= now then player:getStats():set(CharacterStat.TEMPERATURE, now + 2 * (fixed - now)) end
    return fixed
end

-- A cold that has just begun is cancelled with that chance. One roll per cold.
local function resistCold(player, chance, old)
    if chance == 0 then return nil end
    local body = player:getBodyDamage()
    local has = body:isHasACold()
    if has and old == false and World.random() < chance then
        body:setHasACold(false)
        body:setColdStrength(0)
        body:setCatchACold(0)
        has = false
    end
    return has
end

local healers = {}
-- fn(player) -> how many times faster the wounds of that player heal where he is. It multiplies what his perks give.
function PlayerEffects.healsFaster(fn) healers[#healers + 1] = fn end

local function healRate(player, e)
    local rate = e.healRate
    for i = 1, #healers do rate = rate * healers[i](player) end
    return rate
end

local last = {} -- [username] = what the previous pass left

local function pass(player)
    local username = player:getUsername()
    if player:isDead() then last[username] = nil return end
    local e, lifeId, old = PlayerEffects.of(username), State.player(username).lifeId, last[username]
    -- Another character, or the same one just reconnected: nothing to compare with.
    if old and (old.player ~= player or old.lifeId ~= lifeId) then old = nil end
    applyCarry(player, e.carryBonus) -- the strength may have changed
    applyPanic(player, e.panicRate) -- and the options
    last[username] = { player = player, lifeId = lifeId,
        stats = correctStats(player, e, old and old.stats),
        wounds = correctWounds(player, healRate(player, e), old and old.wounds),
        temperature = correctTemperature(player, e.tempTolerance, old and old.temperature),
        cold = resistCold(player, e.coldResist, old and old.cold) }
end

local watchers = {} -- fn(player) run in each pass for everybody alive, see SensePlague
function PlayerEffects.onPass(name, fn) watchers[#watchers + 1] = World.guard(name, fn) end

local finishers = {} -- fn(here) run after each pass, here = {[username] = true} for everybody connected, dead or alive
function PlayerEffects.afterPass(name, fn) finishers[#finishers + 1] = World.guard(name, fn) end

-- Works on what changed since the last pass, so a late one corrects a longer stretch and never jumps.
function PlayerEffects.tick()
    local here, players = {}, World.players()
    cache = {}
    for i = 1, #players do
        local username = players[i]:getUsername()
        here[username] = true
        World.guard("effects of " .. username, pass)(players[i])
        if not players[i]:isDead() then
            for w = 1, #watchers do watchers[w](players[i]) end
        end
    end
    local gone = {}
    for username in pairs(last) do if not here[username] then gone[#gone + 1] = username end end
    for i = 1, #gone do last[gone[i]], carrying[gone[i]], scared[gone[i]] = nil, nil, nil end
    for f = 1, #finishers do finishers[f](here) end
end

Init.onReady(function()
    Events.OnTick.Add(World.every(INTERVAL_MS, PlayerEffects.tick))
    Events.OnCharacterDeath.Add(World.guard("death", PlayerEffects.onDeath))
end)

return PlayerEffects
