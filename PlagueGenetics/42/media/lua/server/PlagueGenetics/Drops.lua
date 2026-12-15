-- Deliveries that the server leaves on the ground, written down first and placed when their square is loaded.
--   State.get().pendingDrops = list of {x, y, z, tier, core, tissue}: the core and the tissue of a destroyed heart
--                                   or {x, y, z, legacy}: the genetic sample of that legacy
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local Items = require "PlagueGenetics/Items"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local Drops = {}

-- Where a delivery lands: its square or, if that floor no longer exists, the next one below.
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
    if drop.legacy then
        local legacy = State.get().legacies[drop.legacy]
        if legacy and legacy.status == "dropped" then place(sq, Items.sample(drop.legacy, legacy)) end
        return
    end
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
function Drops.placePending()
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
                World.log("ERROR placing " .. (drop.legacy and "genetic sample " .. drop.legacy or "the core and tissue of a T" .. drop.tier .. " heart")
                    .. " at " .. drop.x .. "," .. drop.y .. "," .. drop.z .. ", will keep trying: " .. tostring(err))
            end
        end
    end
end

-- Written down, and placed at once if the square is loaded.
function Drops.add(drop)
    local drops = State.get().pendingDrops
    drops[#drops + 1] = drop
    Drops.placePending()
end

Init.onReady(function() Events.EveryOneMinute.Add(World.guard("pending drops", Drops.placePending)) end)

return Drops
