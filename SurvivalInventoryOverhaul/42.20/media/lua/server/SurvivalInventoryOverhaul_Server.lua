local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")
local Network = require("SIO/SIO_Network")
local Compatibility = require("SIO/SIO_Compatibility")
local Keychain = require("SIO/SIO_Keychain")

local hardConflicts = Compatibility.getConflicts()
if #hardConflicts > 0 then
    SIO.warn("Incompatible inventory overhaul detected on the server; Survival Inventory Overhaul server hooks are disabled.")
    return
end

require("SIO/SIO_CarryWeightIntegration")
Compatibility.activateAdapters()
Events.OnGameStart.Add(Compatibility.activateAdapters)

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function containerSquare(container)
    if not container then return nil end
    local square = safeCall(container, "getSourceGrid", nil)
    if square then return square end
    local parent = safeCall(container, "getParent", nil)
    return safeCall(parent, "getSquare", nil)
end

local function moveOverflowToFloor(item, square)
    if not item or not square then return end
    local source = safeCall(item, "getContainer", nil)
    if not source then return end
    source:DoRemoveItem(item)
    local x = ZombRandFloat(0.20, 0.80)
    local y = ZombRandFloat(0.20, 0.80)
    local z = square:getApparentZ(x, y) - square:getZ()
    square:AddWorldInventoryItem(item, x, y, z)
end

local function moveToContainer(item, destination)
    local source = safeCall(item, "getContainer", nil)
    if not source or not destination or source == destination then return false end
    source:DoRemoveItem(item)
    destination:AddItem(item)
    return true
end

local function reconcileAndRecover(container, fallbackSquare, player)
    if not container then return end
    local _, overflow, spec = Grid.reconcileExternalAddition(container, player)
    -- Keep legacy or externally-added excess contents in their real container.
    -- Clients render these items in red recovery rows until the player removes
    -- them. The floor remains the last-resort fallback for a shape wider than
    -- the grid can safely represent.
    if #overflow > 0 and Grid.makeOverflowEntries(container, overflow, spec) then return end
    local square = fallbackSquare or containerSquare(container)
    for _, item in ipairs(overflow) do
        local returned = false
        if player and Keychain.isKeychainContainer(container) and Keychain.isKey(item) then
            local playerInventory = player:getInventory()
            if Grid.canAccept(playerInventory, item) then returned = moveToContainer(item, playerInventory) end
        end
        if not returned then moveOverflowToFloor(item, square) end
    end
    if #overflow > 0 then Grid.reconcile(container) end
end

local function recoverCarriedKeychains(player)
    for _, keychain in ipairs(Keychain.carriedKeychains(player, Capacity)) do
        reconcileAndRecover(keychain:getInventory(), player:getCurrentSquare(), player)
    end
end

local function onFillContainer(_, _, container)
    reconcileAndRecover(container)
end

Events.OnFillContainer.Add(onFillContainer)

local function near(player, x, y)
    x, y = tonumber(x), tonumber(y)
    if not player or not x or not y then return false end
    local dx, dy = player:getX() - x, player:getY() - y
    return dx * dx + dy * dy <= 225
end

local function squareAt(descriptor)
    return getCell() and getCell():getGridSquare(
        tonumber(descriptor.x) or -1, tonumber(descriptor.y) or -1, tonumber(descriptor.z) or -1
    ) or nil
end

local function resolveWorldItem(descriptor)
    local square = squareAt(descriptor)
    local objects = square and square:getWorldObjects() or nil
    if not objects then return nil end
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        local item = object and object:getItem() or nil
        if item and tostring(SIO.itemId(item)) == tostring(descriptor.itemId) then return item:getInventory() end
    end
    return nil
end

local function resolveObject(descriptor)
    local square = squareAt(descriptor)
    local objects = square and square:getObjects() or nil
    if not objects then return nil end
    local object = nil
    local index = tonumber(descriptor.objectIndex) or -1
    if index >= 0 and index < objects:size() then object = objects:get(index) end
    if (not object) and descriptor.spriteName and descriptor.spriteName ~= "" then
        for candidateIndex = 0, objects:size() - 1 do
            local candidate = objects:get(candidateIndex)
            local sprite = safeCall(candidate, "getSprite", nil)
            if sprite and tostring(sprite:getName()) == tostring(descriptor.spriteName) then object = candidate break end
        end
    end
    if not object then return nil end
    local containerIndex = tonumber(descriptor.containerIndex) or -1
    if containerIndex >= 0 and object.getContainerByIndex then
        local container = object:getContainerByIndex(containerIndex)
        if container then return container end
    end
    return safeCall(object, "getContainer", nil)
end

local function resolveVehicle(descriptor)
    local vehicle = getVehicleById and getVehicleById(tonumber(descriptor.vehicleId) or -1) or nil
    if not vehicle then return nil end
    for index = 0, vehicle:getPartCount() - 1 do
        local part = vehicle:getPartByIndex(index)
        if part and tostring(part:getId()) == tostring(descriptor.partId) then return part:getItemContainer() end
    end
    return nil
end

local function resolveContainer(player, descriptor)
    if type(descriptor) ~= "table" then return nil end
    if descriptor.kind == "player" then
        descriptor.owner = tostring(player:getUsername())
        return player:getInventory()
    elseif descriptor.kind == "item" then
        descriptor.owner = tostring(player:getUsername())
        local item = Network.findPlayerItem(player, descriptor.itemId)
        return item and item:getInventory() or nil
    elseif descriptor.kind == "worldItem" and near(player, descriptor.x, descriptor.y) then
        return resolveWorldItem(descriptor)
    elseif descriptor.kind == "object" and near(player, descriptor.x, descriptor.y) then
        return resolveObject(descriptor)
    elseif descriptor.kind == "vehicle" then
        local container = resolveVehicle(descriptor)
        local square = containerSquare(container)
        if container and square and near(player, square:getX(), square:getY()) then return container end
    end
    return nil
end

local function floorState(descriptor)
    if not ModData or not ModData.getOrCreate then return nil end
    local key = table.concat({ tonumber(descriptor.x) or -1, tonumber(descriptor.y) or -1, tonumber(descriptor.z) or -1 }, ":")
    local all = ModData.getOrCreate("SurvivalInventoryOverhaul_Floor")
    all[key] = all[key] or {}
    return all[key], all
end

local function stale(existingTime, incomingTime)
    existingTime, incomingTime = tonumber(existingTime) or 0, tonumber(incomingTime) or 0
    return existingTime > 0 and existingTime ~= incomingTime
end

local function sendUpdate(player, descriptor, payload, correction, shared)
    local args = {
        descriptor = descriptor, payload = payload,
        correction = correction == true,
        sender = tostring(player:getUsername()),
    }
    if shared then sendServerCommand(Network.MODULE, Network.COMMAND, args)
    else sendServerCommand(player, Network.MODULE, Network.COMMAND, args) end
end

local function handleFloor(player, descriptor, incoming)
    if not near(player, descriptor.x, descriptor.y) then return end
    local state, all = floorState(descriptor)
    if not state then return end
    if stale(state.lastServerTime, incoming.lastServerTime) then
        local correction = Network.payloadFromState(state, {})
        correction.serverTime = tonumber(state.lastServerTime) or 0
        sendUpdate(player, descriptor, correction, true, false)
        return
    end
    Network.applyState(state, incoming)
    state.lastServerTime = getTimestampMs()
    ModData.add("SurvivalInventoryOverhaul_Floor", all)
    local outgoing = Network.payloadFromState(state, incoming.locks or {})
    outgoing.serverTime, outgoing.lastServerTime = state.lastServerTime, state.lastServerTime
    sendUpdate(player, descriptor, outgoing, false, true)
end

local function onClientCommand(module, command, player, args)
    if not isServer() or module ~= Network.MODULE or command ~= Network.COMMAND then return end
    if type(args) ~= "table" or type(args.descriptor) ~= "table" then return end
    local incoming = Network.sanitizePayload(args.payload)
    if not incoming then return end
    local descriptor = args.descriptor

    if descriptor.kind == "floor" then
        handleFloor(player, descriptor, incoming)
        return
    end

    local container = resolveContainer(player, descriptor)
    if not container then return end
    local state = Capacity.getStateTable(container)
    if stale(state.lastServerTime, incoming.lastServerTime) then
        local correction = Network.makePayload(container)
        correction.serverTime = tonumber(state.lastServerTime) or 0
        sendUpdate(player, descriptor, correction, true, false)
        return
    end

    Network.applyPayload(container, incoming, player)
    reconcileAndRecover(container, player:getCurrentSquare(), player)
    state = Capacity.getStateTable(container)
    state.lastServerTime = getTimestampMs()
    local outgoing = Network.makePayload(container)
    outgoing.serverTime, outgoing.lastServerTime = state.lastServerTime, state.lastServerTime
    local shared = descriptor.kind == "worldItem" or descriptor.kind == "object" or descriptor.kind == "vehicle"
    sendUpdate(player, descriptor, outgoing, false, shared)
end

Events.OnClientCommand.Add(onClientCommand)

local enforcementTick = 0
Events.OnTick.Add(function()
    if not isServer() then return end
    enforcementTick = enforcementTick + 1
    if enforcementTick < 60 then return end
    enforcementTick = 0
    local players = getOnlinePlayers and getOnlinePlayers() or nil
    if not players then return end
    for index = 0, players:size() - 1 do
        local player = players:get(index)
        if player and not player:isDead() then
            recoverCarriedKeychains(player)
            reconcileAndRecover(player:getInventory(), player:getCurrentSquare(), player)
        end
    end
end)
