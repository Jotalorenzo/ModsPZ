-- The genetic samples of the dead: State.get().legacies is the truth (its fields, in core/Legacy.lua) and this module makes the
-- world agree with it. A sample is always in one place: the body, the zombie (as a promise, without an item) or loose.
--   corpse -> zombie    the body rose: the sample is taken out of it
--   zombie -> dropped   the zombie died: a new sample on the ground
--   corpse -> dropped   somebody took the sample, or the body is gone (burnt, buried, butchered...): a new one where it was
--   ...    -> claimed   Death.lua
-- The zombie of a player is the game's own. It is not replaced: the game keeps it, with his clothes, his things and its ModData,
-- when the area unloads (ReanimatedPlayers) and when the server stops (reanimated.bin), and never removes it to save resources.
-- The mod creates one only if the game loses it. See docs/API_NOTES.md.
-- The body and the zombie are recognised by getModData().pg_superior, which the game passes from the player to both.
if isClient() then return end

local Config = require "PlagueGenetics/Config"
local Drops = require "PlagueGenetics/Drops"
local Init = require "PlagueGenetics/Init"
local Items = require "PlagueGenetics/Items"
local Legacy = require "PlagueGenetics/core/Legacy"
local State = require "PlagueGenetics/State"
local Superior = require "PlagueGenetics/Superior"
local World = require "PlagueGenetics/World"

local Legacies = {}

local FOLLOW_MS, PASS_MS, HIT_MS = 1000, 10000, 250
local PASSES = 2 -- in a row without finding it, with the place loaded, before believing that it is gone
local BODY_RADIUS = 12 -- tiles a body can have been dragged since it was last seen
local ZOMBIE_MARGIN = 16 -- tiles a zombie can have walked since it was last seen: all that has to be loaded

local open = nil     -- [id] = true: those of Legacy.isOpen
local here = {}      -- [id] = {zombie, damage, nightRange}: zombies this server has already seen and made superior
local missing = {}   -- [id] = passes in a row without finding its body or zombie
local kept = {}      -- [id] = {item, container}: the sample last seen in a body

-- A list, so that it can be changed while going over it.
local function openIds()
    if not open then
        open = {}
        for id, legacy in pairs(State.get().legacies) do if Legacy.isOpen(legacy) then open[id] = true end end
    end
    local ids = {}
    for id in pairs(open) do ids[#ids + 1] = id end
    return ids
end

local function moved(legacy, object)
    legacy.x, legacy.y, legacy.z = math.floor(object:getX()), math.floor(object:getY()), math.floor(object:getZ())
end

local function close(id, status)
    local legacy = State.get().legacies[id]
    legacy.status, legacy.copy = status, nil
    openIds()
    open[id], here[id], missing[id], kept[id] = nil, nil, nil, nil
end

-- object: whose place it is. more: other fields. Returns the id and the legacy.
function Legacies.create(owner, value, status, object, more)
    local s = State.get()
    local id, legacy = s.nextId, { owner = owner, value = value, status = status, serial = 1 }
    for field, data in pairs(more or {}) do legacy[field] = data end
    moved(legacy, object)
    s.nextId, s.legacies[id] = id + 1, legacy
    openIds()
    if Legacy.isOpen(legacy) then open[id] = true end
    return id, legacy
end

-- A new sample on the ground, the only good one from now on.
function Legacies.drop(id)
    local legacy = State.get().legacies[id]
    legacy.serial = legacy.serial + 1
    close(id, "dropped")
    Drops.add({ legacy = id, x = legacy.x, y = legacy.y, z = legacy.z })
end

function Legacies.claimed(id)
    State.get().legacies[id].mutations = nil
    close(id, "claimed")
end

-- The samples of that legacy in the container, in its bags too.
local function samplesIn(container, id)
    local found, all = {}, container and container:getAllTypeRecurse(Items.SAMPLE)
    for i = 0, (all and all:size() or 0) - 1 do
        if all:get(i):getModData().pg_legacy == id then found[#found + 1] = all:get(i) end
    end
    return found
end

-- ---- Zombies ----

-- The body of a player got up. Without the sample, because somebody took it, he is a zombie like any other.
local function rise(id, legacy, zombie)
    local samples = samplesIn(zombie:getInventory(), id)
    if #samples == 0 then
        zombie:getModData().pg_superior = nil
        return close(id, "dropped")
    end
    for i = 1, #samples do samples[i]:getContainer():Remove(samples[i]) end
    legacy.status = "zombie"
    World.log("the body of " .. legacy.owner .. " rose as a superior zombie")
end

-- A loaded zombie with the mark of that legacy.
local function seen(id, zombie)
    local legacy, mine = State.get().legacies[id], here[id]
    if zombie:isDead() then return end
    if legacy and legacy.status == "corpse" then
        if zombie:isReanimatedForGrappleOnly() then -- not risen: the game does this to a body that is being dragged
            moved(legacy, zombie)
            return
        end
        rise(id, legacy, zombie)
    end
    if not legacy or legacy.status ~= "zombie" then zombie:getModData().pg_superior = nil return end
    if mine and mine.zombie == zombie then return end
    if zombie:isReanimatedPlayer() and legacy.copy then -- the one that was lost is back, and has his things
        if mine then mine.zombie:getModData().pg_superior = nil end
        legacy.copy = nil
    elseif mine and not mine.zombie:isDead() and mine.zombie:getModData().pg_superior == id then
        zombie:getModData().pg_superior = nil -- there is one already
        return
    end
    zombie:getModData().pg_superior = id
    local buffs = Superior.buff(zombie, legacy)
    here[id] = { zombie = zombie, damage = buffs.damage, nightRange = buffs.nightRange }
    moved(legacy, zombie)
end

-- The zombies the mod created are not kept by the game as those of the players: they lose the ModData with the area, but not the
-- outfit id.
local function copies()
    local list, any = {}, false
    for _, id in ipairs(openIds()) do
        local copy = State.get().legacies[id].copy
        if copy then list[copy], any = id, true end
    end
    return any and list or nil
end

-- Returns {[id] = true} of those found alive.
local function scan()
    local found, zombies, created = {}, getCell():getZombieList(), copies()
    for i = zombies:size() - 1, 0, -1 do
        local zombie = zombies:get(i)
        local id = zombie:hasModData() and zombie:getModData().pg_superior
            or created and created[tostring(zombie:getPersistentOutfitID())]
        if id and not zombie:isDead() then
            found[id] = true
            World.guard("superior zombie", seen)(id, zombie)
        end
    end
    return found
end

local function idOf(zombie)
    local id = zombie:hasModData() and zombie:getModData().pg_superior
    if id then return id end
    local created = copies()
    return created and created[tostring(zombie:getPersistentOutfitID())]
end

-- The game may tell it twice (OnCharacterDeath and OnZombieDead): only the first one finds it as a zombie.
function Legacies.zombieDied(zombie)
    if #openIds() == 0 then return end
    local id = idOf(zombie)
    local legacy = id and State.get().legacies[id]
    if not legacy or legacy.status ~= "zombie" then return end
    moved(legacy, zombie)
    Legacies.drop(id)
    World.log("the superior zombie of " .. legacy.owner .. " died: its sample is at " .. legacy.x .. "," .. legacy.y .. "," .. legacy.z)
end

-- Every second, only over the ones this server knows. One that unloads keeps the place where it was.
local function follow()
    local ids = {}
    for id in pairs(here) do ids[#ids + 1] = id end
    for i = 1, #ids do
        local id = ids[i]
        local legacy, zombie = State.get().legacies[id], here[id].zombie
        if zombie:getModData().pg_superior ~= id then here[id] = nil -- the game uses the same object for another zombie
        elseif zombie:isDead() then Legacies.zombieDied(zombie)
        else
            moved(legacy, zombie)
            -- The client that moves it can take this mark away, and with it the game would remove the zombie and what it carries.
            if not legacy.copy and not zombie:isReanimatedPlayer() then zombie:setReanimatedPlayer(true) end
        end
    end
end

local function hit()
    local list = {}
    for _, mine in pairs(here) do if not mine.zombie:isDead() then list[#list + 1] = mine end end
    if #list > 0 then Superior.hit(list) end
end

-- ---- What cannot be found ----

local function count(id)
    missing[id] = (missing[id] or 0) + 1
    return missing[id] >= PASSES
end

local function somebodyNear(legacy, radius)
    local players = World.players()
    for i = 1, #players do
        if not players[i]:isDead() and World.distance(players[i], legacy.x, legacy.y) <= radius then return true end
    end
    return false
end

local function loadedAround(legacy)
    for _, dx in ipairs { -ZOMBIE_MARGIN, 0, ZOMBIE_MARGIN } do
        for _, dy in ipairs { -ZOMBIE_MARGIN, 0, ZOMBIE_MARGIN } do
            if not World.square(legacy.x + dx, legacy.y + dy, 0) then return false end
        end
    end
    return true
end

-- A zombie that is not among the loaded ones. If the place where it was is loaded with everything around it, it does not exist.
local function lookForZombie(id, legacy)
    if not loadedAround(legacy) or not somebodyNear(legacy, Config.get().legacyRespawnRadius) then missing[id] = nil return end
    if not count(id) then return end
    local zombie = Superior.create(legacy)
    if not zombie then return end
    missing[id], here[id] = nil, nil
    legacy.copy = tostring(zombie:getPersistentOutfitID())
    seen(id, zombie)
    World.log("the superior zombie of " .. legacy.owner .. " was gone, another one is at " .. legacy.x .. "," .. legacy.y .. "," .. legacy.z)
end

local function bodyOn(square, id)
    local objects = square:getStaticMovingObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        if instanceof(object, "IsoDeadBody") and object:getModData().pg_superior == id then return object end
    end
    return nil
end

-- Nearly always where it was left; around it, only if it is not there.
local function findBody(id, legacy, square)
    local body = bodyOn(square, id)
    if body then return body end
    for x = legacy.x - BODY_RADIUS, legacy.x + BODY_RADIUS do
        for y = legacy.y - BODY_RADIUS, legacy.y + BODY_RADIUS do
            local other = World.square(x, y, legacy.z)
            body = other and bodyOn(other, id)
            if body then return body end
        end
    end
    return nil
end

-- The player is still falling: there is no body yet, he has everything.
local function dying(id)
    local players = World.players()
    for i = 1, #players do
        local player = players[i]
        if player:isDead() and player:getModData().pg_superior == id and #samplesIn(player:getInventory(), id) > 0 then return player end
    end
    return nil
end

-- It left the body before the body disappeared.
local function wasTaken(id)
    local last = kept[id]
    if not last then return false end
    local container = last.item:getOutermostContainer()
    return last.item:getWorldItem() ~= nil or (container ~= nil and container ~= last.container)
end

local function lookForBody(id, legacy)
    local square = World.square(legacy.x, legacy.y, legacy.z)
    if not square then missing[id] = nil return end
    local body = dying(id)
    local container = body and body:getInventory()
    if not body then
        body = findBody(id, legacy, square)
        container = body and body:getContainer()
    end
    if body then
        missing[id] = nil
        moved(legacy, body)
        local sample = samplesIn(container, id)[1]
        if not sample then return close(id, "dropped") end -- somebody has it
        kept[id] = { item = sample, container = sample:getOutermostContainer() }
    elseif count(id) then
        if wasTaken(id) then return close(id, "dropped") end
        World.log("the body of " .. legacy.owner .. " is gone: another sample is at " .. legacy.x .. "," .. legacy.y .. "," .. legacy.z)
        Legacies.drop(id)
    end
end

local function pass()
    local ids = openIds()
    if #ids == 0 then return end
    local found = scan()
    for i = 1, #ids do
        local id = ids[i]
        local legacy = State.get().legacies[id]
        if found[id] then missing[id] = nil
        elseif legacy.status == "corpse" then World.guard("body " .. id, lookForBody)(id, legacy)
        elseif legacy.status == "zombie" then World.guard("superior zombie " .. id, lookForZombie)(id, legacy) end
        if here[id] then World.guard("night sense", Superior.hunt)(here[id].zombie, here[id].nightRange) end
    end
end

-- ---- When to look at once ----
-- A zombie has to be superior before the clients hear of it, so the moment it appears counts: the scan is done in that same tick.

local look = false

-- The game says it while a body rises, with the zombie already complete and the last of the list, but also for many other things.
local function maybeRose()
    if look or #openIds() == 0 then return end
    local zombies = getCell():getZombieList()
    look = zombies:size() > 0 and zombies:get(zombies:size() - 1):isReanimatedPlayer()
end

-- After a restart, its zombie arrives with the area.
local function areaLoaded()
    if look then return end
    local ids = openIds()
    for i = 1, #ids do
        if State.get().legacies[ids[i]].status == "zombie" and not here[ids[i]] then look = true return end
    end
end

Init.onReady(function()
    Events.OnContainerUpdate.Add(World.guard("a body rising", maybeRose))
    Events.LoadChunk.Add(World.guard("an area loading", areaLoaded))
    Events.OnTick.Add(function()
        if not look then return end
        look = false
        World.guard("superior zombies", scan)()
    end)
    Events.OnTick.Add(World.every(HIT_MS, hit))
    Events.OnTick.Add(World.every(FOLLOW_MS, follow))
    Events.OnTick.Add(World.every(PASS_MS, pass))
    Events.OnZombieDead.Add(World.guard("superior zombie death", Legacies.zombieDied))
end)

return Legacies
