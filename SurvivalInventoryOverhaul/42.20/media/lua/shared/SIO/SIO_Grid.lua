local SIO = require("SIO/SIO_Core")
local ItemRules = require("SIO/SIO_ItemRules")
local Capacity = require("SIO/SIO_Capacity")

local Grid = {}
local overflowRecoverySignatures = setmetatable({}, { __mode = "k" })

local function cellIndex(width, x, y)
    return y * width + x
end

local function rowsFor(spec)
    return math.ceil(spec.slots / spec.width)
end

local function rectangleFits(spec, occupied, x, y, width, height, ignoredGroup)
    if x < 0 or y < 0 or width < 1 or height < 1 then return false end
    if x + width > spec.width or y + height > rowsFor(spec) then return false end
    for yy = y, y + height - 1 do
        for xx = x, x + width - 1 do
            local index = cellIndex(spec.width, xx, yy)
            if index >= spec.slots then return false end
            local occupant = occupied[index]
            if occupant and occupant ~= ignoredGroup then return false end
        end
    end
    return true
end

local function markRectangle(spec, occupied, entry, value)
    for yy = entry.y, entry.y + entry.height - 1 do
        for xx = entry.x, entry.x + entry.width - 1 do
            local index = cellIndex(spec.width, xx, yy)
            if index < spec.slots then occupied[index] = value end
        end
    end
end

local function occupiedBounds(spec, occupied)
    local maxX, maxY = -1, -1
    for index, value in pairs(occupied) do
        if value then
            local x = index % spec.width
            local y = math.floor(index / spec.width)
            if x > maxX then maxX = x end
            if y > maxY then maxY = y end
        end
    end
    return maxX, maxY
end

local function contactScore(spec, occupied, x, y, width, height)
    local contacts = 0
    for yy = y, y + height - 1 do
        for xx = x, x + width - 1 do
            local neighbours = { {xx - 1, yy}, {xx + 1, yy}, {xx, yy - 1}, {xx, yy + 1} }
            for _, point in ipairs(neighbours) do
                local nx, ny = point[1], point[2]
                if nx < 0 or nx >= spec.width or ny < 0 or cellIndex(spec.width, nx, ny) >= spec.slots then
                    contacts = contacts + 1
                elseif occupied[cellIndex(spec.width, nx, ny)] then
                    contacts = contacts + 1
                end
            end
        end
    end
    return contacts
end

local function bestPlacement(spec, occupied, width, height, allowRotate)
    local oldMaxX, oldMaxY = occupiedBounds(spec, occupied)
    local best = nil
    local orientations = { { width = width, height = height, rotated = false } }
    if allowRotate and width ~= height then
        table.insert(orientations, { width = height, height = width, rotated = true })
    end
    for _, orientation in ipairs(orientations) do
        for y = 0, rowsFor(spec) - orientation.height do
            for x = 0, spec.width - orientation.width do
                if rectangleFits(spec, occupied, x, y, orientation.width, orientation.height) then
                    local newMaxX = math.max(oldMaxX, x + orientation.width - 1)
                    local newMaxY = math.max(oldMaxY, y + orientation.height - 1)
                    local oldArea = math.max(0, oldMaxX + 1) * math.max(0, oldMaxY + 1)
                    local newArea = math.max(0, newMaxX + 1) * math.max(0, newMaxY + 1)
                    local expansion = newArea - oldArea
                    local contacts = contactScore(spec, occupied, x, y, orientation.width, orientation.height)
                    local score = expansion * 1000 - contacts * 10 + y * spec.width + x
                    if not best or score < best.score then
                        best = {
                            x = x, y = y,
                            width = orientation.width, height = orientation.height,
                            rotated = orientation.rotated,
                            score = score,
                        }
                    end
                end
            end
        end
    end
    return best
end

local function orientationFitsEmptySpec(spec, width, height)
    if not spec or width < 1 or height < 1 then return false end
    for y = 0, rowsFor(spec) - height do
        for x = 0, spec.width - width do
            if rectangleFits(spec, {}, x, y, width, height) then return true end
        end
    end
    return false
end

-- AutoRotatePickup controls preference-based rotation. It must not make an
-- otherwise valid rotatable item impossible to carry merely because its
-- authored orientation cannot exist anywhere in this grid (for example a
-- 2x4 log in the 15-tile, seven-column player grid). In that one case the
-- perpendicular orientation is a required fit, not automatic organization.
function Grid.requiresRotation(spec, width, height)
    return width ~= height
        and not orientationFitsEmptySpec(spec, width, height)
        and orientationFitsEmptySpec(spec, height, width)
end

-- Aggregate containers may contain hundreds or thousands of items. Re-running
-- the general top-left search for every group becomes quadratic, so virtual
-- views use a compact eight-column skyline packer instead. It remains
-- deterministic and shape-aware while evaluating only a handful of columns.
local function skylinePlacement(spec, heights, width, height, allowRotate)
    local best = nil
    local orientations = { { width = width, height = height, rotated = false } }
    if allowRotate and width ~= height then
        table.insert(orientations, { width = height, height = width, rotated = true })
    end
    for _, orientation in ipairs(orientations) do
        if orientation.width <= spec.width then
            for x = 0, spec.width - orientation.width do
                local y, holes = 0, 0
                for xx = x, x + orientation.width - 1 do y = math.max(y, heights[xx] or 0) end
                for xx = x, x + orientation.width - 1 do holes = holes + y - (heights[xx] or 0) end
                local bottom = y + orientation.height
                local score = bottom * 1000 + holes * 10 + y * spec.width + x
                if not best or score < best.score then
                    best = {
                        x = x, y = y,
                        width = orientation.width, height = orientation.height,
                        rotated = orientation.rotated,
                        score = score,
                    }
                end
            end
        end
    end
    if best then
        for xx = best.x, best.x + best.width - 1 do heights[xx] = best.y + best.height end
    end
    return best
end

local function getState(container)
    local holder = Capacity.getStateTable(container)
    holder.version = SIO.VERSION
    holder.positions = holder.positions or {}
    holder.forcedSingles = holder.forcedSingles or {}
    return holder
end

local function itemSort(a, b)
    return SIO.itemId(a) < SIO.itemId(b)
end

local function groupItems(items, state, container)
    local buckets, order = {}, {}
    for _, item in ipairs(items) do
        local id = SIO.itemId(item)
        local stackKey = ItemRules.stackKey(item, container)
        local key
        if ItemRules.isLocked(item) then
            local saved = state.positions[id]
            local savedGroup = saved and saved.group or id
            key = "@locked:" .. tostring(savedGroup) .. ":" .. tostring(stackKey or id)
        else
            key = state.forcedSingles[id] and ("@" .. id) or stackKey or ("@" .. id)
        end
        if not buckets[key] then
            buckets[key] = {}
            table.insert(order, key)
        end
        table.insert(buckets[key], item)
    end

    table.sort(order)
    local groups = {}
    for _, key in ipairs(order) do
        local bucket = buckets[key]
        table.sort(bucket, itemSort)
        local definition = ItemRules.getDefinition(bucket[1])
        local limit = math.max(1, ItemRules.getStackLimit(bucket[1], container))
        local offset = 1
        while offset <= #bucket do
            local members = {}
            for index = offset, math.min(#bucket, offset + limit - 1) do
                table.insert(members, bucket[index])
            end
            local preferred = nil
            for _, member in ipairs(members) do
                local saved = state.positions[SIO.itemId(member)]
                if saved then preferred = saved break end
            end
            table.insert(groups, {
                id = SIO.itemId(members[1]),
                items = members,
                item = members[1],
                definition = definition,
                category = definition.category or ItemRules.getCategory(members[1]),
                preferred = preferred,
                locked = ItemRules.isLocked(members[1]),
            })
            offset = offset + limit
        end
    end
    return groups
end

local function placementFromSaved(spec, occupied, group)
    local saved = group.preferred
    if not saved then return nil end
    local width = group.definition.width
    local height = group.definition.height
    local turns = saved.turns or (saved.rotated and 1 or 0)
    if turns % 2 == 1 and group.definition.rotatable then width, height = height, width end
    if rectangleFits(spec, occupied, saved.x or -1, saved.y or -1, width, height) then
        return {
            x = saved.x, y = saved.y,
            width = width, height = height,
            rotated = turns % 2 == 1,
            turns = turns % 4,
        }
    end
    return nil
end

local function sameSavedPosition(a, b)
    if not a or not b then return false end
    return tonumber(a.x) == tonumber(b.x)
        and tonumber(a.y) == tonumber(b.y)
        and tonumber(a.turns or (a.rotated and 1 or 0)) % 4 == tonumber(b.turns or (b.rotated and 1 or 0)) % 4
        and tostring(a.group or "") == tostring(b.group or "")
end

local function saveEntry(state, entry)
    local changed = false
    for _, item in ipairs(entry.items) do
        local saved = {
            x = entry.x, y = entry.y,
            rotated = entry.rotated == true,
            turns = (entry.turns or (entry.rotated and 1 or 0)) % 4,
            group = entry.id,
        }
        local id = SIO.itemId(item)
        if not sameSavedPosition(state.positions[id], saved) then
            state.positions[id] = saved
            changed = true
        end
    end
    return changed
end

local function pruneState(state, items)
    local changed = false
    local valid = {}
    for _, item in ipairs(items) do valid[SIO.itemId(item)] = true end
    for id, _ in pairs(state.positions) do
        if not valid[id] then state.positions[id] = nil; changed = true end
    end
    for id, _ in pairs(state.forcedSingles) do
        if not valid[id] then state.forcedSingles[id] = nil; changed = true end
    end
    return changed
end

local function build(container, items, persist, orderedGroups, specOverride, capacityPlayer, preserveLocked)
    local spec = specOverride or Capacity.getGridSpec(container, capacityPlayer)
    local virtual = spec.kind == "virtual"
    local state = getState(container)
    local occupied, entries, overflow = {}, {}, {}
    local stateChanged = false
    local acceptedItems = items
    if spec.acceptItem then
        acceptedItems = {}
        for _, item in ipairs(items or {}) do
            local ok, accepted = pcall(spec.acceptItem, container, item)
            if ok and accepted then table.insert(acceptedItems, item)
            else table.insert(overflow, item) end
        end
    end
    local groups = orderedGroups or groupItems(acceptedItems, state, container)

    if virtual then
        local requiredArea = 0
        for _, group in ipairs(groups) do
            requiredArea = requiredArea + group.definition.width * group.definition.height
        end
        local requested = math.max(0, tonumber(spec.virtualMinimumSlots) or 0)
        local minimum = math.max(spec.width * 5, requiredArea, requested)
        spec.slots = math.ceil(minimum / spec.width) * spec.width
    end
    local virtualHeights = virtual and {} or nil

    if not orderedGroups and not virtual then
        for _, group in ipairs(groups) do
            local placement = placementFromSaved(spec, occupied, group)
            if placement then
                group.placement = placement
                markRectangle(spec, occupied, {
                    x = placement.x, y = placement.y,
                    width = placement.width, height = placement.height,
                }, group.id)
            end
        end
    end

    for _, group in ipairs(groups) do
        local placement = group.placement
        if virtual then
            placement = skylinePlacement(
                spec,
                virtualHeights,
                group.definition.width,
                group.definition.height,
                SIO.Settings.autoRotateLoot() and group.definition.rotatable
            )
            if placement then
                spec.slots = math.max(spec.slots, (placement.y + placement.height) * spec.width)
            end
        elseif not placement and not (preserveLocked and group.locked and group.preferred) then
            local allowRotation = SIO.Settings.autoRotateLoot() and group.definition.rotatable
            placement = bestPlacement(
                spec,
                occupied,
                group.definition.width,
                group.definition.height,
                allowRotation
            )
            -- Keep the normal orientation whenever it fits, but do not reject
            -- a pickup when rotating is the only way to use the free cells.
            if not placement and not allowRotation and group.definition.rotatable then
                placement = bestPlacement(
                    spec,
                    occupied,
                    group.definition.width,
                    group.definition.height,
                    true
                )
            end
        end
        if placement then
            local entry = {
                id = group.id,
                item = group.item,
                items = group.items,
                category = group.category,
                x = placement.x, y = placement.y,
                width = placement.width, height = placement.height,
                rotated = placement.rotated == true,
                turns = placement.turns or (placement.rotated and 1 or 0),
                locked = group.locked == true,
            }
            table.insert(entries, entry)
            markRectangle(spec, occupied, entry, entry.id)
            if persist and not virtual and saveEntry(state, entry) then stateChanged = true end
        else
            for _, item in ipairs(group.items) do table.insert(overflow, item) end
        end
    end

    if persist and not virtual then
        if state.width ~= spec.width or state.slots ~= spec.slots then stateChanged = true end
        state.width = spec.width
        state.slots = spec.slots
        if pruneState(state, acceptedItems) then stateChanged = true end
    elseif virtual then
        local usedRows = 0
        for _, entry in ipairs(entries) do
            usedRows = math.max(usedRows, entry.y + entry.height)
        end
        local requestedRows = math.ceil(math.max(0, tonumber(spec.virtualMinimumSlots) or 0) / spec.width)
        spec.slots = math.max(5, usedRows, requestedRows) * spec.width
    end
    return entries, overflow, spec, occupied, stateChanged
end

function Grid.simulate(container, items, specOverride, preserveLocked)
    if not container then return false, {}, {} end
    local entries, overflow = build(container, items or {}, false, nil, specOverride, nil, preserveLocked == true)
    return #overflow == 0, entries, overflow
end

local function layoutSignature(entries, overflow, spec)
    local used = 0
    for _, entry in ipairs(entries or {}) do used = used + (entry.width or 1) * (entry.height or 1) end
    return table.concat({
        tostring((spec and spec.slots) or 0),
        tostring((spec and spec.width) or 0),
        tostring(#(entries or {})),
        tostring(#(overflow or {})),
        tostring(used),
    }, "|")
end

function Grid.reconcile(container, capacityPlayer)
    if not container then return {}, {}, { slots = 0, width = 1 }, {} end
    local items = Capacity.collectItems(container)
    local entries, overflow, spec, occupied, changed = build(container, items, true, nil, nil, capacityPlayer)
    local state = Capacity.getStateTable(container)
    local signature = layoutSignature(entries, overflow, spec)
    if state then
        local previousSignature = state.layoutSignature
        state.layoutSignature = signature
        if previousSignature ~= signature or changed or #(overflow or {}) > 0 or #(entries or {}) > 0 then
            SIO.fireInvalidated(container)
        end
    end
    return entries, overflow, spec, occupied
end

function Grid.getEntries(container, capacityPlayer)
    return Grid.reconcile(container, capacityPlayer)
end

function Grid.usedTiles(entries)
    local used = 0
    for _, entry in ipairs(entries or {}) do
        if not entry.temporaryOverflow then used = used + entry.width * entry.height end
    end
    return used
end

-- Overflow is retained in its real PZ container and rendered in temporary
-- recovery rows below the legal grid. These entries are intentionally never
-- persisted: removing or using an overflow item makes its red cells disappear
-- on the next refresh. Returning nil tells the safety hooks that even a
-- temporary representation is impossible, so they may use the floor fallback.
function Grid.makeOverflowEntries(container, overflow, spec)
    if not container or not spec or not overflow or #overflow == 0 then
        return {}, spec and spec.slots or 0
    end
    if spec.kind == "virtual" or (tonumber(spec.width) or 0) < 1 then return nil, spec.slots or 0 end

    local state = getState(container)
    local groups = groupItems(overflow, state, container)
    local baseRows = math.ceil(spec.slots / spec.width)
    local heights = {}
    for x = 0, spec.width - 1 do heights[x] = baseRows end

    local entries, maximumRow = {}, baseRows
    for _, group in ipairs(groups) do
        local placement = skylinePlacement(
            spec,
            heights,
            group.definition.width,
            group.definition.height,
            group.definition.rotatable == true
        )
        if not placement then return nil, spec.slots end
        local entry = {
            id = group.id,
            item = group.item,
            items = group.items,
            category = group.category,
            x = placement.x,
            y = placement.y,
            width = placement.width,
            height = placement.height,
            rotated = placement.rotated == true,
            turns = placement.rotated and 1 or 0,
            locked = group.locked == true,
            temporaryOverflow = true,
        }
        maximumRow = math.max(maximumRow, entry.y + entry.height)
        table.insert(entries, entry)
    end
    return entries, math.max(spec.slots, maximumRow * spec.width)
end

local function appendUnique(items, additions)
    local result, seen = {}, {}
    for _, item in ipairs(items or {}) do
        seen[SIO.itemId(item)] = true
        table.insert(result, item)
    end
    for _, item in ipairs(additions or {}) do
        if not seen[SIO.itemId(item)] then
            seen[SIO.itemId(item)] = true
            table.insert(result, item)
        end
    end
    return result
end

function Grid.canAcceptItems(container, additions, capacityPlayer)
    if not container then return false end
    local spec = Capacity.getGridSpec(container, capacityPlayer)
    if spec.kind == "virtual" then return false, "virtual" end
    local admitted = {}
    local playerDestination = Capacity.isPlayerContainer(container)
    for _, item in ipairs(additions or {}) do
        if not (playerDestination and SIO.isPendingEquip(item)) then table.insert(admitted, item) end
    end
    for _, item in ipairs(admitted) do
        if spec.acceptItem then
            local ok, accepted = pcall(spec.acceptItem, container, item)
            if not ok or not accepted then return false, "invalid" end
        end
        if not Capacity.canNestItem(container, item) then return false, "nesting" end
    end
    local current = Capacity.collectItems(container)
    -- Moving an item from an equipped carrier into the top-level player
    -- inventory does not add anything to the unified grid. Permit that
    -- internal move even while legacy contents occupy recovery rows, so item
    -- use/equip actions can still stage the item normally.
    local currentIds, netAdditions = {}, {}
    for _, item in ipairs(current) do currentIds[SIO.itemId(item)] = true end
    for _, item in ipairs(admitted) do
        if not (playerDestination and currentIds[SIO.itemId(item)]) then table.insert(netAdditions, item) end
    end
    if #netAdditions == 0 then return true end
    local all = appendUnique(current, netAdditions)
    local _, overflow = build(container, all, false, nil, spec, capacityPlayer)
    return #overflow == 0, (#overflow > 0 and "bulk" or nil)
end

function Grid.canAccept(container, item, capacityPlayer)
    return Grid.canAcceptItems(container, { item }, capacityPlayer)
end

local function findEntry(entries, id)
    for _, entry in ipairs(entries) do
        if entry.id == id then return entry end
        for _, item in ipairs(entry.items) do
            if SIO.itemId(item) == id then return entry end
        end
    end
    return nil
end

function Grid.move(container, entryId, x, y, rotate, allowLocked)
    local entries, _, spec, occupied = Grid.reconcile(container)
    local entry = findEntry(entries, entryId)
    if not entry or (entry.locked and not allowLocked) then return false end
    markRectangle(spec, occupied, entry, nil)
    local width, height = entry.width, entry.height
    local rotated = entry.rotated
    local turns = entry.turns or (rotated and 1 or 0)
    local rotateCount = type(rotate) == "number" and rotate or (rotate and 1 or 0)
    if entry.locked and rotateCount ~= 0 then return false end
    if rotateCount ~= 0 then
        if not ItemRules.getDefinition(entry.item).rotatable then return false end
        turns = (turns + rotateCount) % 4
        if rotateCount % 2 == 1 and width ~= height then width, height = height, width; rotated = not rotated end
    end
    if not rectangleFits(spec, occupied, x, y, width, height) then return false end
    entry.x, entry.y, entry.width, entry.height, entry.rotated, entry.turns = x, y, width, height, rotated, turns
    local state = getState(container)
    saveEntry(state, entry)
    SIO.fireInvalidated(container)
    return true
end

function Grid.swap(container, firstId, secondId, rotateFirst)
    local entries, _, spec, occupied = Grid.reconcile(container)
    local first = findEntry(entries, firstId)
    local second = findEntry(entries, secondId)
    if not first or not second or first == second or first.locked or second.locked then return false end

    markRectangle(spec, occupied, first, nil)
    markRectangle(spec, occupied, second, nil)

    local firstWidth, firstHeight = first.width, first.height
    local firstRotated = first.rotated
    local firstTurns = first.turns or (firstRotated and 1 or 0)
    local rotateCount = type(rotateFirst) == "number" and rotateFirst or (rotateFirst and 1 or 0)
    if rotateCount ~= 0 then
        if not ItemRules.getDefinition(first.item).rotatable then return false end
        firstTurns = (firstTurns + rotateCount) % 4
        if rotateCount % 2 == 1 and firstWidth ~= firstHeight then firstWidth, firstHeight = firstHeight, firstWidth; firstRotated = not firstRotated end
    end

    if not rectangleFits(spec, occupied, second.x, second.y, firstWidth, firstHeight) then return false end
    local firstAtSecond = {
        x = second.x, y = second.y,
        width = firstWidth, height = firstHeight,
    }
    markRectangle(spec, occupied, firstAtSecond, first.id)
    if not rectangleFits(spec, occupied, first.x, first.y, second.width, second.height) then return false end

    local firstX, firstY = first.x, first.y
    first.x, first.y = second.x, second.y
    first.width, first.height, first.rotated, first.turns = firstWidth, firstHeight, firstRotated, firstTurns
    second.x, second.y = firstX, firstY
    local state = getState(container)
    saveEntry(state, first)
    saveEntry(state, second)
    SIO.fireInvalidated(container)
    return true
end

function Grid.moveGroup(container, entryIds, deltaX, deltaY)
    local entries, _, spec, occupied = Grid.reconcile(container)
    local wanted, moving = {}, {}
    for _, id in ipairs(entryIds or {}) do wanted[id] = true end
    for _, entry in ipairs(entries) do
        if wanted[entry.id] then
            if entry.locked then return false end
            table.insert(moving, entry)
            markRectangle(spec, occupied, entry, nil)
        end
    end
    if #moving == 0 then return false end

    local trial = {}
    for _, entry in ipairs(moving) do
        local placed = {
            id = entry.id,
            x = entry.x + deltaX,
            y = entry.y + deltaY,
            width = entry.width,
            height = entry.height,
        }
        if not rectangleFits(spec, occupied, placed.x, placed.y, placed.width, placed.height) then return false end
        markRectangle(spec, occupied, placed, placed.id)
        trial[entry.id] = placed
    end

    local state = getState(container)
    for _, entry in ipairs(moving) do
        entry.x = trial[entry.id].x
        entry.y = trial[entry.id].y
        saveEntry(state, entry)
    end
    SIO.fireInvalidated(container)
    return true
end

function Grid.rotate(container, entryId)
    local entries = Grid.reconcile(container)
    local entry = findEntry(entries, entryId)
    if not entry or entry.locked then return false end
    return Grid.move(container, entryId, entry.x, entry.y, true)
end

function Grid.splitStack(container, entryId)
    local entries = Grid.reconcile(container)
    local entry = findEntry(entries, entryId)
    if not entry or entry.locked or #entry.items <= 1 then return false end
    local item = entry.items[#entry.items]
    local state = getState(container)
    state.forcedSingles[SIO.itemId(item)] = true
    state.positions[SIO.itemId(item)] = nil
    local _, overflow = Grid.reconcile(container)
    if #overflow > 0 then
        state.forcedSingles[SIO.itemId(item)] = nil
        Grid.reconcile(container)
        return false
    end
    return true
end

function Grid.splitOneAt(container, entryId, x, y, turns)
    local entries = Grid.reconcile(container)
    local entry = findEntry(entries, entryId)
    if not entry or entry.locked or #entry.items <= 1 then return false end
    local item = entry.items[#entry.items]
    local definition = ItemRules.getDefinition(item)
    local turnCount = (turns or 0) % 4
    if not definition.rotatable then turnCount = 0 end
    local width, height = definition.width, definition.height
    if turnCount % 2 == 1 then width, height = height, width end
    local state = getState(container)
    local id = SIO.itemId(item)
    local oldForced, oldPosition = state.forcedSingles[id], state.positions[id]
    state.forcedSingles[id] = true
    state.positions[id] = { x = x, y = y, rotated = turnCount % 2 == 1, turns = turnCount, group = id }
    local _, overflow = Grid.reconcile(container)
    if #overflow > 0 then
        state.forcedSingles[id], state.positions[id] = oldForced, oldPosition
        Grid.reconcile(container)
        return false
    end
    return true
end

function Grid.setLocked(container, entryId, locked)
    local entries = Grid.reconcile(container)
    local entry = findEntry(entries, entryId)
    if not entry then return false end
    for _, item in ipairs(entry.items or {}) do ItemRules.setLocked(item, locked) end
    Grid.reconcile(container)
    SIO.fireInvalidated(container)
    return true
end

function Grid.gatherSameItems(container, entryId)
    local entries = Grid.reconcile(container)
    local entry = findEntry(entries, entryId)
    if not entry or entry.locked then return false end
    local key = ItemRules.stackKey(entry.item, container)
    if not key then return false end
    local state = getState(container)
    local changed = false
    for _, candidate in ipairs(Capacity.collectItems(container)) do
        if not ItemRules.isLocked(candidate) and ItemRules.stackKey(candidate, container) == key then
            local id = SIO.itemId(candidate)
            if state.forcedSingles[id] then
                state.forcedSingles[id] = nil
                changed = true
            end
        end
    end
    if not changed then return false end
    Grid.reconcile(container)
    return true
end

local function groupComparator(mode)
    return function(a, b)
        local areaA = a.definition.width * a.definition.height
        local areaB = b.definition.width * b.definition.height
        if mode == "category" and a.category ~= b.category then return a.category < b.category end
        if mode == "weight" then
            local weightA = a.item:getActualWeight()
            local weightB = b.item:getActualWeight()
            if weightA ~= weightB then return weightA > weightB end
        elseif mode == "name" then
            local nameA = tostring(a.item:getDisplayName())
            local nameB = tostring(b.item:getDisplayName())
            if nameA ~= nameB then return nameA < nameB end
        end
        if areaA ~= areaB then return areaA > areaB end
        local longestA = math.max(a.definition.width, a.definition.height)
        local longestB = math.max(b.definition.width, b.definition.height)
        if longestA ~= longestB then return longestA > longestB end
        return a.id < b.id
    end
end

local function placementCandidates(spec, occupied, group)
    local result = {}
    local width, height = group.definition.width, group.definition.height
    local orientations = { { width = width, height = height, rotated = false } }
    if group.definition.rotatable and width ~= height then
        table.insert(orientations, { width = height, height = width, rotated = true })
    end
    local oldMaxX, oldMaxY = occupiedBounds(spec, occupied)
    local oldArea = math.max(0, oldMaxX + 1) * math.max(0, oldMaxY + 1)
    for _, orientation in ipairs(orientations) do
        for y = 0, rowsFor(spec) - orientation.height do
            for x = 0, spec.width - orientation.width do
                if rectangleFits(spec, occupied, x, y, orientation.width, orientation.height) then
                    local newMaxX = math.max(oldMaxX, x + orientation.width - 1)
                    local newMaxY = math.max(oldMaxY, y + orientation.height - 1)
                    local expansion = math.max(0, newMaxX + 1) * math.max(0, newMaxY + 1) - oldArea
                    table.insert(result, {
                        x = x, y = y,
                        width = orientation.width, height = orientation.height,
                        rotated = orientation.rotated,
                        score = expansion * 1000 - contactScore(spec, occupied, x, y, orientation.width, orientation.height) * 10 + y * spec.width + x,
                    })
                end
            end
        end
    end
    table.sort(result, function(a, b) return a.score < b.score end)
    return result
end

local function backtrackingPack(spec, groups, maximumNodes, anchoredEntries)
    local occupied, entries = {}, {}
    for _, anchored in ipairs(anchoredEntries or {}) do
        if not rectangleFits(spec, occupied, anchored.x, anchored.y, anchored.width, anchored.height) then return nil end
        table.insert(entries, anchored)
        markRectangle(spec, occupied, anchored, anchored.id)
    end
    local anchorCount = #entries
    local nodes = 0
    local function place(index)
        if index > #groups then return true end
        if nodes >= maximumNodes then return false end
        local group = groups[index]
        for _, candidate in ipairs(placementCandidates(spec, occupied, group)) do
            nodes = nodes + 1
            local entry = {
                id = group.id,
                item = group.item,
                items = group.items,
                category = group.category,
                x = candidate.x, y = candidate.y,
                width = candidate.width, height = candidate.height,
                rotated = candidate.rotated,
                turns = candidate.rotated and 1 or 0,
                locked = group.locked == true,
            }
            entries[anchorCount + index] = entry
            markRectangle(spec, occupied, entry, entry.id)
            if place(index + 1) then return true end
            markRectangle(spec, occupied, entry, nil)
            entries[anchorCount + index] = nil
            if nodes >= maximumNodes then break end
        end
        return false
    end
    if place(1) then return entries end
    return nil
end

local function splitLockedGroups(spec, groups)
    local lockedEntries, unlocked, occupied = {}, {}, {}
    for _, group in ipairs(groups) do
        if group.locked then
            local placement = placementFromSaved(spec, occupied, group)
            if not placement then return nil, nil end
            local entry = {
                id = group.id, item = group.item, items = group.items, category = group.category,
                x = placement.x, y = placement.y, width = placement.width, height = placement.height,
                rotated = placement.rotated, turns = placement.turns or 0, locked = true,
            }
            table.insert(lockedEntries, entry)
            markRectangle(spec, occupied, entry, entry.id)
        else
            group.preferred = nil
            table.insert(unlocked, group)
        end
    end
    return lockedEntries, unlocked
end

function Grid.canPackItems(container, items, specOverride)
    if not container then return false, nil end
    local groups = groupItems(items or {}, getState(container), container)
    local spec = specOverride or Capacity.getGridSpec(container)
    local lockedEntries, unlocked = splitLockedGroups(spec, groups)
    if not lockedEntries then return false, nil end
    table.sort(unlocked, groupComparator("compact"))
    local entries = backtrackingPack(spec, unlocked, 8000, lockedEntries)
    return entries ~= nil, entries
end

function Grid.applyPackedLayout(container, entries, specOverride)
    if not container or not entries then return false end
    local spec = specOverride or Capacity.getGridSpec(container)
    local state = getState(container)
    state.positions = {}
    for _, entry in ipairs(entries) do saveEntry(state, entry) end
    state.width = spec.width
    state.slots = spec.slots
    pruneState(state, Capacity.collectItems(container))
    SIO.fireInvalidated(container)
    return true
end

-- Content mods commonly grant rewards with container:AddItem(), bypassing
-- SIO's transfer admission hook. A saved manual layout can be fragmented even
-- when its total free bulk is sufficient, which previously made the newly
-- granted item look like overflow and sent it to the floor. Repack unlocked
-- entries first while preserving locked positions and explicit split stacks.
function Grid.reconcileExternalAddition(container, capacityPlayer)
    local entries, overflow, spec, occupied = Grid.reconcile(container, capacityPlayer)
    if #overflow == 0 then
        overflowRecoverySignatures[container] = nil
        return entries, overflow, spec, occupied
    end

    local items = Capacity.collectItems(container)
    local ids = {}
    for _, item in ipairs(items) do table.insert(ids, SIO.itemId(item)) end
    table.sort(ids)
    local signature = table.concat({ tostring(spec.width), tostring(spec.slots), table.concat(ids, ",") }, ":")
    if overflowRecoverySignatures[container] == signature then
        return entries, overflow, spec, occupied
    end
    overflowRecoverySignatures[container] = signature

    local canPack, packed = Grid.canPackItems(container, items, spec)
    if not canPack or not Grid.applyPackedLayout(container, packed, spec) then
        return entries, overflow, spec, occupied
    end
    overflowRecoverySignatures[container] = nil
    return Grid.reconcile(container, capacityPlayer)
end

function Grid.organize(container, mode)
    local items = Capacity.collectItems(container)
    local state = getState(container)
    local oldForcedSingles = state.forcedSingles
    if (mode or "compact") == "compact" then
        state.forcedSingles = {}
        for id, forced in pairs(oldForcedSingles) do
            if forced then
                for _, item in ipairs(items) do
                    if SIO.itemId(item) == id and ItemRules.isLocked(item) then
                        state.forcedSingles[id] = true
                        break
                    end
                end
            end
        end
    end
    local groups = groupItems(items, state, container)
    local spec = Capacity.getGridSpec(container)
    local lockedEntries, unlocked = splitLockedGroups(spec, groups)
    if not lockedEntries then state.forcedSingles = oldForcedSingles; return false end
    table.sort(unlocked, groupComparator(mode or "compact"))
    local entries = backtrackingPack(spec, unlocked, 8000, lockedEntries)
    if not entries then
        state.forcedSingles = oldForcedSingles
        return false
    end
    state.positions = {}
    for _, entry in ipairs(entries) do saveEntry(state, entry) end
    state.width = Capacity.getGridSpec(container).width
    state.slots = Capacity.getGridSpec(container).slots
    SIO.fireInvalidated(container)
    return true
end

function SIO.invalidateContainer(container)
    if container then Grid.reconcile(container) end
end

Grid._rectangleFits = rectangleFits
Grid._bestPlacement = bestPlacement

return Grid
