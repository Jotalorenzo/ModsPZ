local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local ItemRules = require("SIO/SIO_ItemRules")
local Keychain = require("SIO/SIO_Keychain")
local Transfers = require("SIO/SIO_Transfers")

local Auto = { ticks = 0, pending = {} }

local function now()
    return getTimestampMs and getTimestampMs() or 0
end

local function cleanPending()
    local current = now()
    local active = false
    for id, record in pairs(Auto.pending) do
        local item = record.item
        if not item or item:getContainer() == record.destination or current >= record.expires then
            Auto.pending[id] = nil
        else
            active = true
        end
    end
    return active
end

local function autoStoreKeys(player)
    if not player or player:isDead() or cleanPending() then return end
    local playerInventory = player:getInventory()
    local carried = Capacity.collectItems(playerInventory)
    local keychains, looseKeys = {}, {}
    for _, item in ipairs(carried) do
        if Keychain.isKeychainItem(item) and item:getInventory() then
            table.insert(keychains, item)
        elseif Keychain.isKey(item) and not ItemRules.isLocked(item) then
            table.insert(looseKeys, item)
        end
    end
    if #keychains == 0 or #looseKeys == 0 then return end

    for _, keychain in ipairs(keychains) do
        if #looseKeys == 0 then break end
        local destination = keychain:getInventory()
        local staged, remaining = {}, {}
        for _, key in ipairs(looseKeys) do
            local trial = {}
            for _, accepted in ipairs(staged) do table.insert(trial, accepted) end
            table.insert(trial, key)
            if Grid.canAcceptItems(destination, trial) then table.insert(staged, key)
            else table.insert(remaining, key) end
        end
        if #staged > 0 then
            local queued = Transfers.queueItems(player, staged, destination)
            local expires = now() + 10000
            for index = 1, math.min(queued, #staged) do
                local item = staged[index]
                Auto.pending[SIO.itemId(item)] = { item = item, destination = destination, expires = expires }
            end
        end
        looseKeys = remaining
    end
end

Events.OnTick.Add(function()
    Auto.ticks = Auto.ticks + 1
    if Auto.ticks < 15 then return end
    Auto.ticks = 0
    for playerNum = 0, getNumActivePlayers() - 1 do
        autoStoreKeys(getSpecificPlayer(playerNum))
    end
end)

return Auto
