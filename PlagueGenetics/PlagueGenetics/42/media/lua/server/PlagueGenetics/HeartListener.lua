-- A heart was destroyed: pays the points and leaves the core and the mutated tissue where it was.
if isClient() then return end

local Config = require "PlagueGenetics/Config"
local Init = require "PlagueGenetics/Init"
local Items = require "PlagueGenetics/Items"
local Net = require "PlagueGenetics/Net"
local Points = require "PlagueGenetics/core/Points"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local HeartListener = {}

-- Where a delivery lands: the square of the heart or, if that floor no longer exists, the next one below.
-- nil while it is not loaded.
local function landing(drop)
    for z = drop.z, math.min(drop.z, 0), -1 do
        local sq = World.square(drop.x, drop.y, z)
        if sq then return sq end
    end
    return nil
end

-- Same steps as the game when a player drops something: without the mark, the server's clean-up of world items
-- (WorldItemRemovalList) could delete it. It is sent last, complete.
local function place(sq, item)
    local ok, err = pcall(function()
        sq:AddWorldInventoryItem(item, ZombRand(20, 81) / 100, ZombRand(20, 81) / 100, 0, false)
        item:getWorldItem():setIgnoreRemoveSandbox(true)
        item:getWorldItem():transmitCompleteItemToClients()
    end)
    if ok then return end
    if not item:getWorldItem() then error(err, 0) end
    World.log("ERROR, " .. item:getFullType() .. " is on the ground but was not finished: " .. tostring(err)) -- not placed again
end

-- What is already on the ground is crossed out one by one, so a failure halfway never places anything twice.
local function deliver(drop, sq)
    if drop.core then
        place(sq, Items.core(drop.tier))
        drop.core = false
    end
    while drop.tissue > 0 do
        place(sq, Items.tissue())
        drop.tissue = drop.tissue - 1
    end
end

local complained = {} -- deliveries whose failure is already in the log

-- Runs every in-game minute and places the deliveries whose square is loaded. Nothing to do if there are none.
function HeartListener.placePending()
    local drops = State.get().pendingDrops
    for i = #drops, 1, -1 do
        local drop = drops[i]
        local sq = landing(drop)
        if sq then
            local ok, err = pcall(deliver, drop, sq)
            if ok then
                table.remove(drops, i)
                complained[drop] = nil
            elseif not complained[drop] then
                complained[drop] = true
                World.log("ERROR placing the core and tissue of a T" .. drop.tier .. " heart at " .. drop.x .. "," .. drop.y
                    .. "," .. drop.z .. ", will keep trying: " .. tostring(err))
            end
        end
    end
end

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
    -- Written down first, and placed at once if the square is loaded.
    s.pendingDrops[#s.pendingDrops + 1] = { tier = heart.tier, x = heart.x, y = heart.y, z = heart.z or 0,
        core = true, tissue = cfg.tissuePerTier[heart.tier] }
    World.guard("the points of heart " .. heart.id, payEverybody)(heart, participants, cfg)
    HeartListener.placePending()
end

Init.onReady(function(api)
    api.on("OnPlagueHeartDestroyed", HeartListener.onDestroyed)
    Events.EveryOneMinute.Add(World.guard("pending drops", HeartListener.placePending))
end)

return HeartListener
