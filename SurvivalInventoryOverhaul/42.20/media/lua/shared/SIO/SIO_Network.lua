local SIO = require("SIO/SIO_Core")
local Grid = require("SIO/SIO_Grid")
local Capacity = require("SIO/SIO_Capacity")

local Network = {}
Network.MODULE = "SurvivalInventoryOverhaul"
Network.COMMAND = "syncLayout"
Network.MAX_ENTRIES = 500

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function itemIdMatches(item, wanted)
    return item and tostring(SIO.itemId(item)) == tostring(wanted)
end

function Network.findItem(container, wanted, visited)
    if not container or wanted == nil then return nil end
    visited = visited or {}
    if visited[container] then return nil end
    visited[container] = true

    local direct = safeCall(container, "getItemWithID", nil, tonumber(wanted) or wanted)
    if direct then return direct end
    local items = safeCall(container, "getItems", nil)
    if not items then return nil end
    for index = 0, items:size() - 1 do
        local item = items:get(index)
        if itemIdMatches(item, wanted) then return item end
        local inner = safeCall(item, "getInventory", nil)
        local found = inner and Network.findItem(inner, wanted, visited) or nil
        if found then return found end
    end
    return nil
end

function Network.findPlayerItem(player, wanted)
    return player and Network.findItem(player:getInventory(), wanted) or nil
end

local function objectIndex(object, square)
    local objects = square and square:getObjects() or nil
    if not objects then return -1 end
    local index = objects:indexOf(object)
    if index and index >= 0 then return index end
    for candidateIndex = 0, objects:size() - 1 do
        if objects:get(candidateIndex) == object then return candidateIndex end
    end
    return -1
end

local function containerIndex(parent, container)
    local count = safeCall(parent, "getContainerCount", 0)
    for index = 0, count - 1 do
        if safeCall(parent, "getContainerByIndex", nil, index) == container then return index end
    end
    return safeCall(parent, "getContainer", nil) == container and 0 or -1
end

local function vehicleDescriptor(parent, container)
    local part, vehicle = nil, nil
    if instanceof and instanceof(parent, "VehiclePart") then
        part, vehicle = parent, safeCall(parent, "getVehicle", nil)
    elseif instanceof and instanceof(parent, "BaseVehicle") then
        vehicle = parent
        local count = safeCall(vehicle, "getPartCount", 0)
        for index = 0, count - 1 do
            local candidate = safeCall(vehicle, "getPartByIndex", nil, index)
            if candidate and safeCall(candidate, "getItemContainer", nil) == container then part = candidate break end
        end
    end
    if not vehicle then return nil end
    return {
        kind = "vehicle",
        vehicleId = safeCall(vehicle, "getId", safeCall(vehicle, "getKeyId", -1)),
        partId = tostring(safeCall(part, "getId", "")),
    }
end

function Network.describe(container, localPlayer)
    if not container then return nil end
    local player = Capacity.getPlayerForContainer(container)
    if player then
        return { kind = "player", owner = tostring(safeCall(player, "getUsername", "")) }
    end

    local containingItem = safeCall(container, "getContainingItem", nil)
    if containingItem then
        local worldObject = safeCall(containingItem, "getWorldItem", nil)
        local square = worldObject and safeCall(worldObject, "getSquare", nil) or nil
        if square then
            return {
                kind = "worldItem", itemId = SIO.itemId(containingItem),
                x = square:getX(), y = square:getY(), z = square:getZ(),
            }
        end
        localPlayer = localPlayer or (getPlayer and getPlayer() or nil)
        return {
            kind = "item", itemId = SIO.itemId(containingItem),
            owner = tostring(safeCall(localPlayer, "getUsername", "")),
        }
    end

    local parent = safeCall(container, "getParent", nil)
    local vehicle = vehicleDescriptor(parent, container)
    if vehicle then return vehicle end

    local square = safeCall(container, "getSourceGrid", nil)
    local containerType = tostring(safeCall(container, "getType", ""))
    if containerType == "floor" and square then
        return { kind = "floor", x = square:getX(), y = square:getY(), z = square:getZ() }
    end

    square = square or safeCall(parent, "getSquare", nil)
    if parent and square and parent.getModData then
        local sprite = safeCall(parent, "getSprite", nil)
        return {
            kind = "object", x = square:getX(), y = square:getY(), z = square:getZ(),
            objectIndex = objectIndex(parent, square),
            spriteName = tostring(safeCall(sprite, "getName", "")),
            containerIndex = containerIndex(parent, container),
            containerType = containerType,
        }
    end
    return nil
end

function Network.descriptorKey(descriptor)
    if not descriptor then return nil end
    return table.concat({
        tostring(descriptor.kind or ""), tostring(descriptor.owner or ""),
        tostring(descriptor.itemId or ""), tostring(descriptor.vehicleId or ""),
        tostring(descriptor.partId or ""), tostring(descriptor.x or ""),
        tostring(descriptor.y or ""), tostring(descriptor.z or ""),
        tostring(descriptor.objectIndex or ""), tostring(descriptor.containerIndex or ""),
        tostring(descriptor.containerType or ""),
    }, "|")
end

local function collectLocked(container)
    local result = {}
    for _, item in ipairs(Capacity.collectItems(container)) do
        local data = item.getModData and item:getModData() or nil
        if data and data.SIOLocked == true then table.insert(result, SIO.itemId(item)) end
    end
    table.sort(result)
    return result
end

function Network.payloadFromState(state, locks)
    state = state or {}
    local positions = {}
    for id, saved in pairs(state.positions or {}) do
        table.insert(positions, {
            id = tostring(id), x = math.floor(saved.x or 0), y = math.floor(saved.y or 0),
            turns = math.floor(saved.turns or (saved.rotated and 1 or 0)) % 4,
            group = tostring(saved.group or id),
        })
    end
    table.sort(positions, function(a, b) return a.id < b.id end)
    local singles = {}
    for id, enabled in pairs(state.forcedSingles or {}) do
        if enabled then table.insert(singles, tostring(id)) end
    end
    table.sort(singles)
    return {
        version = SIO.VERSION,
        positions = positions,
        forcedSingles = singles,
        locks = locks or {},
        lastServerTime = tonumber(state.lastServerTime) or 0,
    }
end

function Network.makePayload(container)
    if not container then return nil end
    local state = Capacity.getStateTable(container)
    return Network.payloadFromState(state, collectLocked(container))
end

function Network.sanitizePayload(payload)
    if type(payload) ~= "table" then return nil end
    local clean = { version = SIO.VERSION, positions = {}, forcedSingles = {}, locks = {} }
    local seen = {}
    for _, saved in ipairs(type(payload.positions) == "table" and payload.positions or {}) do
        if #clean.positions >= Network.MAX_ENTRIES then break end
        local id = saved and tostring(saved.id or "") or ""
        local x, y = tonumber(saved and saved.x), tonumber(saved and saved.y)
        local turns = tonumber(saved and saved.turns)
        if id ~= "" and #id <= 80 and x and y and turns and x >= 0 and x <= 255 and y >= 0 and y <= 255 then
            if not seen[id] then
                table.insert(clean.positions, {
                    id = id, x = math.floor(x), y = math.floor(y), turns = math.floor(turns) % 4,
                    group = string.sub(tostring(saved.group or id), 1, 80),
                })
                seen[id] = true
            end
        end
    end
    local function sanitizeIds(source, destination)
        local localSeen = {}
        for _, raw in ipairs(type(source) == "table" and source or {}) do
            if #destination >= Network.MAX_ENTRIES then break end
            local id = tostring(raw or "")
            if id ~= "" and #id <= 80 and not localSeen[id] then
                localSeen[id] = true
                table.insert(destination, id)
            end
        end
        table.sort(destination)
    end
    sanitizeIds(payload.forcedSingles, clean.forcedSingles)
    sanitizeIds(payload.locks, clean.locks)
    clean.lastServerTime = math.max(0, tonumber(payload.lastServerTime) or 0)
    clean.serverTime = math.max(0, tonumber(payload.serverTime) or 0)
    return clean
end

function Network.applyState(state, payload)
    local clean = Network.sanitizePayload(payload)
    if not state or not clean then return false, nil end
    state.version, state.positions, state.forcedSingles = SIO.VERSION, {}, {}
    for _, saved in ipairs(clean.positions) do
        state.positions[saved.id] = {
            x = saved.x, y = saved.y, turns = saved.turns,
            rotated = saved.turns % 2 == 1, group = saved.group,
        }
    end
    for _, id in ipairs(clean.forcedSingles) do state.forcedSingles[id] = true end
    state.lastServerTime = clean.serverTime > 0 and clean.serverTime or clean.lastServerTime
    return true, clean
end

function Network.applyPayload(container, payload, capacityPlayer)
    if not container then return false end
    local state = Capacity.getStateTable(container)
    local applied, clean = Network.applyState(state, payload)
    if not applied then return false end

    local locked = {}
    for _, id in ipairs(clean.locks) do locked[id] = true end
    for _, item in ipairs(Capacity.collectItems(container)) do
        if item.getModData then item:getModData().SIOLocked = locked[SIO.itemId(item)] or nil end
    end
    Grid.reconcile(container, capacityPlayer)
    return true
end

function Network.fingerprint(payload)
    local clean = Network.sanitizePayload(payload)
    if not clean then return "" end
    local parts = {}
    for _, saved in ipairs(clean.positions) do
        table.insert(parts, table.concat({ saved.id, saved.x, saved.y, saved.turns, saved.group }, ":"))
    end
    table.insert(parts, "S=" .. table.concat(clean.forcedSingles, ","))
    table.insert(parts, "L=" .. table.concat(clean.locks, ","))
    return table.concat(parts, ";")
end

return Network
