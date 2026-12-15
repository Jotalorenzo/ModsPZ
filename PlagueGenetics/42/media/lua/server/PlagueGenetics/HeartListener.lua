-- A heart was destroyed: pays the points and leaves the core and the mutated tissue where it was.
if isClient() then return end

local Config = require "PlagueGenetics/Config"
local Drops = require "PlagueGenetics/Drops"
local Init = require "PlagueGenetics/Init"
local Net = require "PlagueGenetics/Net"
local Points = require "PlagueGenetics/core/Points"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local HeartListener = {}

local function safehousesOf(username)
    local ok, ids = pcall(World.safehousesOf, username)
    if ok then return ids end
    World.log("ERROR reading the safehouses of " .. username .. ": " .. tostring(ids))
    return {}
end

local function workOut(heart, participants, cfg)
    local online, players = {}, World.players()
    for i = 1, #players do online[i] = players[i]:getUsername() end
    return Points.award(heart, participants, online, safehousesOf, cfg)
end

local function namesOf(participants)
    local names = {}
    for username in pairs(participants or {}) do names[#names + 1] = username end
    table.sort(names)
    return #names > 0 and table.concat(names, ", ") or "nobody"
end

local function payEverybody(heart, participants, cfg)
    local worked, awards = pcall(workOut, heart, participants, cfg)
    if not worked then
        World.log("ERROR, nobody was paid for heart " .. heart.id .. " (T" .. heart.tier .. "), use /pg points. Took part: "
            .. namesOf(participants) .. ". Reason: " .. tostring(awards))
        return
    end
    local summary = {}
    for username, award in pairs(awards) do
        local who = username .. " " .. award.points
        local ok, result = pcall(State.grant, username, award.points, heart.tier, award.participated)
        if not ok then
            World.log("ERROR, not paid: " .. who .. " points for heart " .. heart.id .. " (T" .. heart.tier .. "): " .. tostring(result))
        else
            summary[#summary + 1] = who .. (award.participated and "" or " (half)") .. (result == "pending" and " (pending)" or "")
            if result == "paid" and award.points > 0 then
                World.guard("notice to " .. username, Net.notify)(World.playerNamed(username), "points",
                    { points = award.points, tier = heart.tier, participated = award.participated })
            end
        end
    end
    World.log("heart " .. heart.id .. " (T" .. heart.tier .. ") paid: " .. (#summary > 0 and table.concat(summary, ", ") or "nobody"))
end

-- `heart` is the record of PlagueHearts: read only.
function HeartListener.onDestroyed(heart, participants)
    local s, cfg = State.get(), Config.get()
    if s.processedHearts[heart.id] then
        World.log("heart " .. heart.id .. " was already paid, ignored")
        return
    end
    s.processedHearts[heart.id] = true
    s.pendingDrops[#s.pendingDrops + 1] = { tier = heart.tier, x = heart.x, y = heart.y, z = heart.z or 0,
        core = true, tissue = cfg.tissuePerTier[heart.tier] }
    World.guard("the points of heart " .. heart.id, payEverybody)(heart, participants, cfg)
    Drops.placePending()
end

Init.onReady(function(api) api.on("OnPlagueHeartDestroyed", HeartListener.onDestroyed) end)

return HeartListener
