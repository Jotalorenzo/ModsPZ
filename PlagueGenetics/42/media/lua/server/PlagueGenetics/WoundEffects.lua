-- "Piel dura" and "Piel endurecida" (A12): a scratch or laceration just made by a zombie may be cancelled, together with the
-- infection that same wound brought. Never a bite, an older wound or an older infection.
-- The game has no Lua event for it on the server, so the body of whoever has the effect is compared a few times per second.
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local World = require "PlagueGenetics/World"

local WoundEffects = {}

local INTERVAL_MS = 250
local REACH = 3 -- tiles: a zombie further away did not make this wound

local last = {} -- [username] = {player, infected, parts}

-- The states of a zombie that is hitting somebody, as its owner's client names them to the server.
local ATTACKING = { ["attack"] = true, ["attack-network"] = true, ["fakedead-attack"] = true, ["fakedead-attack-network"] = true }

local function snapshot(player)
    local body = player:getBodyDamage()
    local parts, seen = body:getBodyParts(), {}
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        local bandage = nil
        if part:bandaged() then bandage = { life = part:getBandageLife(), kind = part:getBandageType() } end
        seen[i] = { scratch = part:getScratchTime(), cut = part:getCutTime(), bleeding = part:getBleedingTime(),
            bite = part:getBiteTime(), infected = part:IsInfected(), dirty = part:isInfectedWound(),
            stitches = part:getStitchTime(), bandage = bandage }
    end
    return { player = player, infected = body:isInfected(), parts = seen }
end

function WoundEffects.isAttacking(zombie, player)
    return zombie:getTarget() == player and (ATTACKING[zombie:getRealState()] == true or zombie:isZombieAttacking(player))
end

-- The scratch of a window or a tree is not a blow. The game does not say who made a wound, only who hit last, for ever: that
-- zombie has to be attacking this player right now. One killed since its blow does not count (the wound stays).
local function hitByZombie(player)
    local attacker = player:getAttackedBy()
    if not attacker or not instanceof(attacker, "IsoZombie") or attacker:isDead() or not WoundEffects.isAttacking(attacker, player) then return false end
    if math.floor(attacker:getZ()) ~= math.floor(player:getZ()) then return false end
    return math.abs(attacker:getX() - player:getX()) <= REACH and math.abs(attacker:getY() - player:getY()) <= REACH
end

local function cancel(part, was)
    if was.stitches > 0 and part:getStitchTime() <= 0 then -- the blow opened them
        part:setStitched(true)
        part:setStitchTime(was.stitches)
    end
    part:setScratched(false, true)
    part:setCut(false)
    part:setScratchTime(was.scratch)
    part:setCutTime(was.cut)
    part:setBleedingTime(was.bleeding)
    if was.bleeding > 0 then part:setBleeding(true) end
    if not was.infected then part:SetInfected(false) end
    if not was.dirty then part:setInfectedWound(false) end
    if was.bandage then part:setBandaged(true, was.bandage.life, false, was.bandage.kind) -- the blow tore it off
    elseif was.scratch > 0 or was.cut > 0 then part:setBandaged(false, 0) end -- shows the older wound again
end

-- PlagueHearts infects the body, and no part, at full contamination. What the server cannot tell apart stays infected.
local function mayBeSpores(username)
    local api, vars = Init.getApi(), SandboxVars and SandboxVars.PlagueHearts
    return api ~= nil and api.getContamination(username) >= (vars and vars.Threshold4 or 100)
end

-- Only for a cancelled wound that was infected itself, in a body that was not: if no other part is, it was the wound.
local function cureBody(body)
    local parts = body:getBodyParts()
    for i = 0, parts:size() - 1 do if parts:get(i):IsInfected() then return end end
    body:setInfected(false)
    body:setInfectionTime(-1)
    body:setInfectionMortalityDuration(-1)
end

function WoundEffects.check(player)
    local username = player:getUsername()
    local chance = PlayerEffects.of(username).scratchCancel
    if chance == 0 or player:isDead() then last[username] = nil return end
    local old = last[username]
    if old and old.player == player then
        local body, zombie, cancelled = player:getBodyDamage(), nil, false -- cancelled: some wound that brought the infection
        local parts = body:getBodyParts()
        for i = 0, parts:size() - 1 do
            local part, was = parts:get(i), old.parts[i]
            local fresh = part:getScratchTime() > was.scratch or part:getCutTime() > was.cut
            if fresh and part:getBiteTime() <= was.bite then
                if zombie == nil then zombie = hitByZombie(player) end
                if zombie and World.random() < chance then
                    cancelled = cancelled or (part:IsInfected() and not was.infected)
                    cancel(part, was)
                end
            end
        end
        if cancelled and not old.infected and not mayBeSpores(username) then cureBody(body) end
    end
    last[username] = snapshot(player)
end

function WoundEffects.tick()
    local players = World.players()
    for i = 1, #players do World.guard("wounds of " .. players[i]:getUsername(), WoundEffects.check)(players[i]) end
end

Init.onReady(function() Events.OnTick.Add(World.every(INTERVAL_MS, WoundEffects.tick)) end)

return WoundEffects
