-- The noises of the mutations: the cough of "Pulmones de colmena" and the louder steps of "Piel endurecida".
-- A world sound made by the server reaches the zombies of every client. What players hear of the cough is played by each client
-- (client/PlagueGenetics/CoughFX.lua), told with the message cough {id = online id of who coughs}.
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local Net = require "PlagueGenetics/Net"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local World = require "PlagueGenetics/World"

local MutationNoise = {}

local HEARD = 50 -- tiles: further away nobody could hear the voice

local function cough(player, radius)
    player:addWorldSoundUnlessInvisible(radius, radius, false)
    local players = World.players()
    for i = 1, #players do
        local dx, dy = players[i]:getX() - player:getX(), players[i]:getY() - player:getY()
        if dx * dx + dy * dy <= HEARD * HEARD then Net.send(players[i], "cough", { id = player:getOnlineID() }) end
    end
end

-- Every in-game minute, with one chance in as many as the average of minutes between coughs. Nobody coughs asleep.
function MutationNoise.minute()
    local players = World.players()
    for i = 1, #players do
        local player = players[i]
        local e = not player:isDead() and PlayerEffects.of(player:getUsername())
        if e and e.cough > 0 and not player:isAsleep() and World.random() < 1 / e.cough then
            World.guard("cough", cough)(player, math.ceil(e.coughRadius))
        end
    end
end

-- The game makes the noise of each step by itself, in every client, and its size cannot be changed. So while somebody with this
-- effect walks, another sound like the one of his steps is made about once per second, but larger.
local STEPS_MS = 1000
local MIN_MOVE, MAX_MOVE = 0.3, 20 -- tiles in one interval: less is standing still, more is a teleport
local REACH = 14 -- tiles of a step at full strength (IsoGameCharacter.DoFootstepSound: 10 x 1.4)
local STRENGTH = { sneak = 0.25, walk = 0.5, run = 0.75, sprint = 1 } -- IsoPlayer.DoFootstepSound
local BAREFOOT, INDOORS, GRACEFUL, CLUMSY = 0.5, 0.5, 0.6, 1.2

local last = {} -- [username] = {player, x, y}

local function hasTrait(player, id) return player:hasTrait(CharacterTrait.get(ResourceLocation.of(id))) end

-- The same sum as the game, times the effect.
local function radiusOf(player, noise)
    local sneaking = player:isSneaking()
    local how = sneaking and "sneak" or player:isSprinting() and "sprint" or player:isRunning() and "run" or "walk"
    local r = STRENGTH[how] * REACH * player:getLightfootMod() * (2 - player:getNimbleMod())
    if sneaking then r = r * player:getSneakSpotMod() end
    if not player:getWornItem(ItemBodyLocation.SHOES) then r = r * BAREFOOT end
    if player:isInARoom() then r = r * INDOORS end
    if hasTrait(player, "base:graceful") then r = r * GRACEFUL end
    if hasTrait(player, "base:clumsy") then r = r * CLUMSY end
    return math.ceil(r * noise)
end

local function step(player)
    local username = player:getUsername()
    local noise, old = PlayerEffects.of(username).noise, last[username]
    last[username] = nil
    if noise <= 1 or player:isDead() or player:getVehicle() then return end
    local x, y = player:getX(), player:getY()
    last[username] = { player = player, x = x, y = y }
    if not old or old.player ~= player then return end
    local moved = math.sqrt((x - old.x) * (x - old.x) + (y - old.y) * (y - old.y))
    if moved < MIN_MOVE or moved > MAX_MOVE then return end
    local radius = radiusOf(player, noise)
    player:addWorldSoundUnlessInvisible(radius, radius, false)
end
local safeStep = World.guard("louder steps", step)

function MutationNoise.steps()
    local players = World.players()
    for i = 1, #players do safeStep(players[i]) end
end

Init.onReady(function()
    Events.EveryOneMinute.Add(World.guard("coughs", MutationNoise.minute))
    Events.OnTick.Add(World.every(STEPS_MS, MutationNoise.steps))
end)

return MutationNoise
