-- Making and using the cure. Both run on the server, from complete() of their timed actions.
if isClient() then return end

local Config = require "PlagueHearts/Config"
local CureRecipe = require "PlagueHearts/CureRecipe"
local EventBus = require "PlagueHearts/EventBus"
local LabStations = require "PlagueHearts/LabStations"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"
local Zones = require "PlagueHearts/Zones"

local Cure = {}

local function take(item)
    local container = item:getContainer()
    container:Remove(item)
    sendRemoveItemFromContainer(container, item)
end

function Cure.craft(player)
    if player:isDead() then return false end
    if Config.get().cureNeedsStation and not LabStations.isNear(player) then return false end
    local inventory = player:getInventory()
    local plan = CureRecipe.plan(inventory)
    if not plan then return false end
    for i = 1, #plan do
        for _ = 1, plan[i].count do take(inventory:getFirstTypeRecurse(plan[i].item)) end
    end
    sendAddItemToContainer(inventory, inventory:AddItem(CureRecipe.CURE))
    EventBus.emit("OnPlagueCureCrafted", player)
    return true
end

function Cure.canUse(target)
    if not target or not instanceof(target, "IsoPlayer") then return false, "gone" end
    if target:isDead() then return false, "dead" end
    if target:isZombie() then return false, "zombified" end
    return true
end

local function heal(target)
    local body, stats = target:getBodyDamage(), target:getStats()
    body:setInfected(false)
    body:setIsFakeInfected(false)
    body:setInfectionTime(-1)
    body:setInfectionMortalityDuration(-1)
    local parts = body:getBodyParts()
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        part:SetInfected(false)
        part:setInfectedWound(false)
        part:setWoundInfectionLevel(0)
    end
    for _, stat in ipairs({ CharacterStat.ZOMBIE_INFECTION, CharacterStat.ZOMBIE_FEVER, CharacterStat.FOOD_SICKNESS }) do
        stats:set(stat, 0)
        syncPlayerStats(target, SyncPlayerStatsPacket.getBitMaskForStat(stat))
    end
    sendDamage(target)
end

-- Uses up one cure from the user's inventory.
function Cure.apply(user, target)
    if not Cure.canUse(target) or user:isDead() then return false end
    local item = user:getInventory():getFirstTypeRecurse(CureRecipe.CURE)
    if not item then return false end
    if World.dist(user:getX(), user:getY(), target:getX(), target:getY()) > Config.CURE_RANGE then return false end
    take(item)
    heal(target)
    State.player(target:getUsername()).contam = 0
    Zones.sync(target, Zones.heartAt(target:getX(), target:getY()))
    EventBus.emit("OnPlagueCureUsed", user, target)
    return true
end

return Cure
