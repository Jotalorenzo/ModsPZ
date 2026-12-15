-- Public API (design §9), version 2. Events and queries are live on the server only.
-- Events: OnPlagueHeartSpawned(heart), OnPlagueHeartTierChanged(heart, oldTier, newTier),
--   OnPlagueHeartDestroyed(heart, participants), OnPlagueZoneEnter(player, heart), OnPlagueZoneExit(player, heart),
--   OnPlagueCureCrafted(player), OnPlagueCureUsed(user, target), OnPlagueZombieKilled(player, zombieTier, ability)
-- Modifiers: contaminationRate, protection, fragmentDrop, heartDamage, filterDrain (zone drain multiplier of filters and
--   oxygen), contaminationFall (multiplier of the natural fall outside zones; washing is never touched).
-- v2 adds the filterDrain and contaminationFall kinds, username and heartId in ctx, getLabStations and isNearLabStation.
local EventBus = require "PlagueHearts/EventBus"

local API = { VERSION = 2, on = EventBus.on, off = EventBus.off }

local modifiers = { contaminationRate = {}, protection = {}, fragmentDrop = {}, heartDamage = {}, filterDrain = {}, contaminationFall = {} }
local provider = {}

-- ctx handed to modifiers: {player, heart, tier, username, heartId}, plus the fields of `extra`. Everything but `extra`
-- may be nil (an anonymous bomb has no player; contaminationFall has no heart).
function API.context(player, heart, extra)
    local ctx = { player = player, heart = heart, tier = heart and heart.tier or nil,
        username = player and player:getUsername() or nil, heartId = heart and heart.id or nil }
    if extra then for k, v in pairs(extra) do ctx[k] = v end end
    return ctx
end

-- fn(value, ctx) -> number. ctx depends on the kind, see API.context.
function API.registerModifier(kind, fn)
    if not modifiers[kind] then error("PlagueHearts: unknown modifier kind " .. tostring(kind)) end
    table.insert(modifiers[kind], fn)
end

function API.applyModifiers(kind, value, ctx)
    local list = modifiers[kind]
    for i = 1, #list do
        local ok, result = pcall(list[i], value, ctx)
        if ok and type(result) == "number" and result == result then value = result
        else print("[PlagueHearts] ignored bad " .. kind .. " modifier: " .. tostring(result)) end
    end
    return value
end

-- Merges, so State and LabStations can each provide their own queries in any order.
function API._setProvider(p) for k, v in pairs(p) do provider[k] = v end end

local function query(name, fallback, ...)
    if not provider[name] then return fallback end
    return provider[name](...)
end

function API.getHearts() return query("getHearts", {}) end
function API.getHeart(id) return query("getHeart", nil, id) end
function API.getHeartsNear(x, y, r) return query("getHeartsNear", {}, x, y, r) end
function API.getContamination(username) return query("getContamination", 0, username) end
-- {[username] = {damage, kills, timeInZone}} so far; timeInZone in in-game minutes.
function API.getParticipation(heartId) return query("getParticipation", {}, heartId) end
-- Plain {x, y, z} copies of every laboratory station, whatever its status.
function API.getLabStations() return query("getLabStations", {}) end
function API.isNearLabStation(player, maxDist) return query("isNearLabStation", false, player, maxDist) end

return API
