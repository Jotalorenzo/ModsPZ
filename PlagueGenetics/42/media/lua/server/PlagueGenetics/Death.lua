-- The end of a character: the sample with part of his points goes into his body and his record starts from zero.
-- What happens to the sample from then on: Legacies.lua.
--   claimLegacy {itemId}   -> notify("legacy_claimed", {points}), or notify("rejected", {reason}) and nothing changes
if isClient() then return end

local Commands = require "PlagueGenetics/Commands"
local Config = require "PlagueGenetics/Config"
local Init = require "PlagueGenetics/Init"
local Items = require "PlagueGenetics/Items"
local Legacies = require "PlagueGenetics/Legacies"
local Legacy = require "PlagueGenetics/core/Legacy"
local Net = require "PlagueGenetics/Net"
local State = require "PlagueGenetics/State"
local Tables = require "PlagueGenetics/core/Tables"
local World = require "PlagueGenetics/World"

local Death = {}

-- Into his inventory, which the game turns into the one of the body and sends with it.
local function leaveSample(player, username, pdata)
    local value = Legacy.value(pdata, Config.get())
    if value <= 0 then return end
    local id, legacy = Legacies.create(username, value, "corpse", player,
        { female = player:isFemale(), mutations = Tables.copy(pdata.mutations) })
    player:getModData().pg_superior = id
    local ok, err = pcall(function() player:getInventory():AddItem(Items.sample(id, legacy)) end)
    if not ok then
        World.log("ERROR, the sample of " .. username .. " goes to the ground: " .. tostring(err))
        Legacies.drop(id)
    end
    World.log(username .. " died and left a genetic sample of " .. value .. " points")
end

-- The game tells it once, before making the body. The mark is for anybody who tells it again.
function Death.onPlayerDeath(player)
    local username, md = player:getUsername(), player:getModData()
    local pdata = username and State.get().players[username]
    if not pdata or md.pg_died then return end
    md.pg_died = true
    World.guard("the sample of " .. username, leaveSample)(player, username, pdata)
    State.wipe(username)
end

local function onDeath(character)
    if instanceof(character, "IsoZombie") then return Legacies.zombieDied(character) end
    if instanceof(character, "IsoPlayer") and not instanceof(character, "IsoAnimal") then Death.onPlayerDeath(character) end
end

-- The points are added to what he has: neither what he spent nor his tiers change.
-- In single player the username is the name of the character, so the next one has another: there every sample is theirs.
function Death.claim(player, itemId)
    local username = player:getUsername()
    local function refuse(reason) Net.notify(player, "rejected", { reason = reason }) return false end
    if player:isDead() then return refuse("sample_dead") end
    local item = type(itemId) == "number" and itemId == itemId and player:getInventory():getItemById(itemId) or nil
    if not item or item:getFullType() ~= Items.SAMPLE then return refuse("no_sample") end
    local md = item:getModData()
    local legacy = md.pg_legacy and State.get().legacies[md.pg_legacy] or {}
    local ok, reason = Legacy.canClaim(legacy.owner, isServer() and username or legacy.owner, legacy.status, legacy.serial, md.pg_serial)
    if not ok then return refuse(reason) end
    Items.take(item) -- if this fails nothing has been paid
    Legacies.claimed(md.pg_legacy)
    local pdata = State.player(username)
    pdata.points = pdata.points + legacy.value
    State.changed(username)
    Net.notify(player, "legacy_claimed", { points = legacy.value })
    World.log(username .. " used a genetic sample: " .. legacy.value .. " points")
    return true
end

-- For /pg give: a sample of nobody's death.
function Death.giveSample(player, value)
    local id, legacy = Legacies.create(player:getUsername(), value, "dropped", player)
    Items.give(player:getInventory(), Items.sample(id, legacy))
end

Commands.register("claimLegacy", function(player, args) Death.claim(player, args.itemId) end)

Init.onReady(function() Events.OnCharacterDeath.Add(World.guard("death", onDeath)) end)

return Death
