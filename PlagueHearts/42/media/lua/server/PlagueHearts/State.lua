-- Server state. Lives in the global ModData "PlagueHearts", which the game saves with the world.
local API = require "PlagueHearts/API"
local Config = require "PlagueHearts/Config"
local EventBus = require "PlagueHearts/EventBus"
local Participation = require "PlagueHearts/core/Participation"
local World = require "PlagueHearts/World"

local State = {}

function State.get()
    local s = ModData.getOrCreate("PlagueHearts")
    if not s.schema then
        s.schema = 1
        s.initialized = false
        s.nextId = 1
        s.hearts, s.labStations, s.players = {}, {}, {}
        s.built = {} -- "cx,cy" -> {x, y}: places where players built, one per 10x10 block
    end
    return s
end

local function takeId(s)
    local id = s.nextId
    s.nextId = id + 1
    return id
end

-- Remembers where players build, for the exclusion rule (one point per 10x10 block).
function State.rememberBuild(x, y)
    State.get().built[math.floor(x / 10) .. "," .. math.floor(y / 10)] = { x = x, y = y }
end

-- site = {x, y, z, tier, forced}. forced: placed by an admin, exempt from the exclusion rule.
function State.newHeart(site)
    local s, now = State.get(), World.nowMin()
    local hp = Config.get().tiers[site.tier].heartHP
    local heart = {
        id = takeId(s), x = site.x, y = site.y, z = site.z or 0, tier = site.tier, hp = hp, maxHp = hp,
        status = "latent", screamsFired = {}, bornDay = World.day(), lastEvolveDay = World.day(),
        lastPlayerSeen = now, cacheSpawned = false, participation = {}, forced = site.forced,
    }
    s.hearts[heart.id] = heart
    EventBus.emit("OnPlagueHeartSpawned", heart)
    return heart
end

function State.newLab(site)
    local s = State.get()
    local lab = { id = takeId(s), x = site.x, y = site.y, z = site.z or 0, status = "latent" }
    s.labStations[lab.id] = lab
    return lab
end

function State.heart(id) return id and State.get().hearts[id] end

function State.alive()
    local list = {}
    for _, heart in pairs(State.get().hearts) do
        if heart.status ~= "destroyed" then list[#list + 1] = heart end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function State.countAlive() return #State.alive() end

-- Per-player record, keyed by username so it survives disconnects and respawns.
function State.player(username)
    local players = State.get().players
    if not players[username] then players[username] = { contam = 0 } end
    return players[username]
end

API._setProvider({
    getHearts = State.alive,
    getHeart = State.heart,
    getHeartsNear = function(x, y, r)
        local near, alive = {}, State.alive()
        for i = 1, #alive do
            if World.dist(x, y, alive[i].x, alive[i].y) <= r then near[#near + 1] = alive[i] end
        end
        return near
    end,
    getContamination = function(username)
        local p = State.get().players[username]
        return p and p.contam or 0
    end,
    getParticipation = function(id)
        local heart = State.heart(id)
        return heart and Participation.finalize(heart, World.nowMin(), Config.get().participationWindowMin) or {}
    end,
})

return State
