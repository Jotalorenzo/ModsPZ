-- Applies the daily growth of the plague and forgets old destroyed hearts.
if isClient() then return end

local Candidates = require "PlagueHearts/Candidates"
local Config = require "PlagueHearts/Config"
local EventBus = require "PlagueHearts/EventBus"
local Lifecycle = require "PlagueHearts/core/Lifecycle"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"

local LifecycleServer = {}

local FORGET_MIN = 2 * 24 * 60 -- in-game minutes a destroyed heart stays in the save after its spores clear

local function tier1Sites() return Candidates.all("heart", 1) end

function LifecycleServer.evolve(heart)
    local old, new = heart.tier, heart.tier + 1
    local maxHp = Config.get().tiers[new].heartHP
    heart.hp = maxHp * heart.hp / heart.maxHp
    heart.tier, heart.maxHp, heart.lastEvolveDay = new, maxHp, World.day()
    heart.renewCache = true -- Materialize checks it once its square is loaded
    World.log("heart " .. heart.id .. " is now tier " .. new)
    EventBus.emit("OnPlagueHeartTierChanged", heart, old, new)
end

function LifecycleServer.spread(parent, site)
    parent.lastEvolveDay = World.day()
    local child = State.newHeart { x = site.x, y = site.y, z = site.z, tier = 1 }
    World.log("heart " .. parent.id .. " spread to " .. child.x .. "," .. child.y)
    return child
end

-- What its day would bring, right now (for /ph evolve). Returns a description.
function LifecycleServer.force(heart)
    if heart.status == "destroyed" then return "already destroyed" end
    if heart.tier == 1 then LifecycleServer.evolve(heart); return "heart " .. heart.id .. " is now tier 2" end
    local site = Lifecycle.childSite(heart, Candidates.context(), tier1Sites, World.rng)
    if not site then return "no valid place to spread near heart " .. heart.id end
    local child = LifecycleServer.spread(heart, site)
    return "heart " .. heart.id .. " spread: new heart " .. child.id
end

local function forgetDestroyed(cfg)
    local hearts, old = State.get().hearts, {}
    for id, heart in pairs(hearts) do
        if heart.status == "destroyed" and heart.objectGone and World.nowMin() - heart.dissipateFrom > cfg.dissipateMin + FORGET_MIN then old[#old + 1] = id end
    end
    for i = 1, #old do hearts[old[i]] = nil end
end

-- Cheap to call often: works once per in-game day.
function LifecycleServer.tick()
    local s, day = State.get(), World.day()
    if s.lastDay == day then return end
    s.lastDay = day
    local cfg = Config.get()
    forgetDestroyed(cfg)
    local actions = Lifecycle.daily(s.hearts, day, Candidates.context(), tier1Sites, World.rng, cfg)
    for i = 1, #actions do
        local a = actions[i]
        if a.type == "evolve" then LifecycleServer.evolve(s.hearts[a.id]) else LifecycleServer.spread(s.hearts[a.parent], a.site) end
    end
end

return LifecycleServer
