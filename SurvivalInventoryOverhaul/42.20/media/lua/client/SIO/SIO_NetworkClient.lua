local SIO = require("SIO/SIO_Core")
local Network = require("SIO/SIO_Network")

if not isClient or not isClient() then return Network end

local pending = {}
local lastFingerprints = {}
local applying = false
local flushAt = 0

local function getLocalPlayer()
    return getPlayer and getPlayer() or nil
end

local function sameDescriptor(a, b)
    return Network.descriptorKey(a) == Network.descriptorKey(b)
end

local function findVisibleContainer(descriptor)
    for _, panel in ipairs(SIO.panels or {}) do
        if panel and panel.container and sameDescriptor(Network.describe(panel.container, getLocalPlayer()), descriptor) then
            return panel.container
        end
    end
    return nil
end

local function resolveWorldItem(descriptor)
    local square = getCell() and getCell():getGridSquare(descriptor.x, descriptor.y, descriptor.z) or nil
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
    local square = getCell() and getCell():getGridSquare(descriptor.x, descriptor.y, descriptor.z) or nil
    local objects = square and square:getObjects() or nil
    if not objects then return nil end
    local object = nil
    local index = tonumber(descriptor.objectIndex) or -1
    if index >= 0 and index < objects:size() then object = objects:get(index) end
    if not object and descriptor.spriteName and descriptor.spriteName ~= "" then
        for candidateIndex = 0, objects:size() - 1 do
            local candidate = objects:get(candidateIndex)
            local sprite = candidate and candidate:getSprite() or nil
            if sprite and tostring(sprite:getName()) == tostring(descriptor.spriteName) then object = candidate break end
        end
    end
    if not object then return nil end
    local containerIndex = tonumber(descriptor.containerIndex) or -1
    if containerIndex >= 0 and object.getContainerByIndex then
        local container = object:getContainerByIndex(containerIndex)
        if container then return container end
    end
    return object:getContainer()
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

local function resolveContainer(descriptor)
    local visible = findVisibleContainer(descriptor)
    if visible then return visible end
    local player = getLocalPlayer()
    if not player then return nil end
    if descriptor.kind == "player" then
        if descriptor.owner == "" or tostring(player:getUsername()) == tostring(descriptor.owner) then return player:getInventory() end
    elseif descriptor.kind == "item" then
        if descriptor.owner == "" or tostring(player:getUsername()) == tostring(descriptor.owner) then
            local item = Network.findPlayerItem(player, descriptor.itemId)
            return item and item:getInventory() or nil
        end
    elseif descriptor.kind == "worldItem" then
        return resolveWorldItem(descriptor)
    elseif descriptor.kind == "object" then
        return resolveObject(descriptor)
    elseif descriptor.kind == "vehicle" then
        return resolveVehicle(descriptor)
    end
    return nil
end

local function markPanelsDirty(descriptor)
    for _, panel in ipairs(SIO.panels or {}) do
        if panel and panel.container and sameDescriptor(Network.describe(panel.container, getLocalPlayer()), descriptor) then panel.dirty = true end
    end
end

local function queue(container)
    if applying or not container then return end
    local player = getLocalPlayer()
    if not player then return end
    local descriptor = Network.describe(container, player)
    local payload = descriptor and Network.makePayload(container) or nil
    if not descriptor or not payload then return end
    local key = Network.descriptorKey(descriptor)
    local fingerprint = Network.fingerprint(payload)
    if fingerprint == lastFingerprints[key] then return end
    if pending[key] and pending[key].fingerprint == fingerprint then return end
    pending[key] = { descriptor = descriptor, payload = payload, fingerprint = fingerprint }
    flushAt = getTimestampMs() + 150
end

SIO.onInvalidated(queue)

Events.OnTick.Add(function()
    if flushAt == 0 or getTimestampMs() < flushAt then return end
    local player = getLocalPlayer()
    if not player then return end
    flushAt = 0
    for key, update in pairs(pending) do
        sendClientCommand(player, Network.MODULE, Network.COMMAND, {
            descriptor = update.descriptor,
            payload = update.payload,
            sender = tostring(player:getUsername()),
        })
        lastFingerprints[key] = update.fingerprint
        pending[key] = nil
    end
end)

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Network.MODULE or command ~= Network.COMMAND or type(args) ~= "table" then return end
    local descriptor, payload = args.descriptor, args.payload
    if type(descriptor) ~= "table" or type(payload) ~= "table" then return end
    local container = resolveContainer(descriptor)
    if not container then return end
    applying = true
    Network.applyPayload(container, payload)
    local key = Network.descriptorKey(descriptor)
    lastFingerprints[key] = Network.fingerprint(Network.makePayload(container))
    pending[key] = nil
    applying = false
    markPanelsDirty(descriptor)
end)

Events.OnLoad.Add(function()
    if ModData and ModData.request then ModData.request("SurvivalInventoryOverhaul_Floor") end
end)

return Network
