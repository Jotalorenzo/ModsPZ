local activatedMods = getActivatedMods and getActivatedMods() or nil
if activatedMods and activatedMods:contains("INVENTORY_TETRIS") then return end

local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local Keychain = require("SIO/SIO_Keychain")

local lastReconcileTick = 0
local ticks = 0

local function moveToPlayerFloor(player, item)
    local source = item and item:getContainer() or nil
    local square = player and player:getCurrentSquare() or nil
    if not source or not square or not source:contains(item) then return false end
    source:DoRemoveItem(item)
    local x = ZombRandFloat(0.20, 0.80)
    local y = ZombRandFloat(0.20, 0.80)
    local z = square:getApparentZ(x, y) - square:getZ()
    square:AddWorldInventoryItem(item, x, y, z)
    return true
end

local function moveToContainer(item, destination)
    local source = item and item:getContainer() or nil
    if not source or not destination or source == destination or not source:contains(item) then return false end
    source:DoRemoveItem(item)
    destination:AddItem(item)
    return true
end

local function recoverKeychainOverflow(player)
    local movedToFloor = 0
    for _, keychain in ipairs(Keychain.carriedKeychains(player, Capacity)) do
        local keychainInventory = keychain:getInventory()
        local _, overflow, spec = Grid.reconcileExternalAddition(keychainInventory)
        if #overflow > 0 and not Grid.makeOverflowEntries(keychainInventory, overflow, spec) then
            for _, item in ipairs(overflow) do
                if moveToPlayerFloor(player, item) then movedToFloor = movedToFloor + 1 end
            end
            Grid.reconcile(keychainInventory)
        end
    end
    return movedToFloor
end

local function recoverPlayerOverflow()
    ticks = ticks + 1
    if ticks < 60 then return end
    ticks = 0
    if isClient and isClient() then return end
    local currentTime = getTimestampMs and getTimestampMs() or 0
    if currentTime < lastReconcileTick + 2000 then return end
    lastReconcileTick = currentTime
    for playerNum = 0, getNumActivePlayers() - 1 do
        local player = getSpecificPlayer(playerNum)
        if player and not player:isDead() then
            local keychainFloor = recoverKeychainOverflow(player)
            local inventory = player:getInventory()
            local _, overflow, spec = Grid.reconcileExternalAddition(inventory, player)
            local moved = 0
            if #overflow > 0 and not Grid.makeOverflowEntries(inventory, overflow, spec) then
                for _, item in ipairs(overflow) do
                    if moveToPlayerFloor(player, item) then moved = moved + 1 end
                end
            end
            if moved > 0 or keychainFloor > 0 then
                Grid.reconcile(inventory)
                SIO.notify(player, SIO.getText("UI_SIO_OverflowFloor", "No inventory space. The item was placed on the floor."))
                ISInventoryPage.renderDirty = true
            end
        end
    end
end

Events.OnTick.Add(recoverPlayerOverflow)
