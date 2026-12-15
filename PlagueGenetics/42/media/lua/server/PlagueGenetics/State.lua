-- Server state. Lives in the global ModData "PlagueGenetics", which the game saves with the world. Only numbers, strings,
-- booleans and tables of them survive a restart; keys keep their type (a heart id is a number, a username a string).
--   players[username]       see Legacy.newPlayer
--   bases[communityId]      communities and their upgrades, see BaseTable, Fixtures (station, reserve) and Production
--   areas["x,y"]            {x, y, radius}: places whose objects may still keep the effect of a base, see AreaScan
--   legacies[id]            genetic samples of dead characters, see core/Legacy.lua
--   processedHearts[id]     true once a destroyed heart has paid
--   pendingAwards[username] {points, maxTier} earned by taking part while disconnected, paid by State.claim
--   pendingDrops            list of what is still to be placed on the ground: cores, tissue and samples, see Drops
--   nextId                  for communities and legacies
-- State.onChanged(fn) / State.changed(username): whoever changes the record of a player says so, and the listeners (the
-- personal tree window of PlayerTreeServer) send it to that player if he is connected. State.grant and State.wipe say it
-- themselves; State.claim does not (its only caller, requestSync, sends the state right after); Admin says it for /pg points and tier.
if isClient() then return end

local Legacy = require "PlagueGenetics/core/Legacy"
local World = require "PlagueGenetics/World"

local State = {}

local listeners = {}

-- fn(username) runs after the record of that player changed. A failing listener is logged and never stops the others.
function State.onChanged(fn) listeners[#listeners + 1] = fn end

function State.changed(username)
    for i = 1, #listeners do World.guard("listener of State.changed", listeners[i])(username) end
end

function State.get()
    local s = ModData.getOrCreate("PlagueGenetics")
    if not s.schema then
        s.schema, s.nextId = 1, 1
        s.players, s.bases, s.legacies = {}, {}, {}
        s.processedHearts, s.pendingAwards, s.pendingDrops = {}, {}, {}
    end
    return s
end

-- The record of the current character. Kept by username, so it survives disconnections.
function State.player(username)
    local players = State.get().players
    if not players[username] then players[username] = Legacy.newPlayer() end
    return players[username]
end

-- A clean record for the next character (Legacy.wipe), without what he had still to be paid. Returns it.
function State.wipe(username)
    local p = Legacy.wipe(State.player(username))
    State.get().pendingAwards[username] = nil
    State.changed(username)
    return p
end

-- tier: raises maxTierParticipated; nil leaves it alone. Both are worked out before writing: all or nothing.
local function pay(username, points, tier)
    local p = State.player(username)
    local total, best = p.points + points, math.max(p.maxTierParticipated, tier or 0)
    p.points, p.maxTierParticipated = total, best
end

-- Returns "paid", "pending" (took part but is disconnected) or nil (a half share for somebody who has left: not paid).
function State.grant(username, points, tier, participated)
    if World.playerNamed(username) then
        pay(username, points, participated and tier or nil)
        State.changed(username)
        return "paid"
    end
    if not participated then return nil end
    local awards = State.get().pendingAwards
    local award = awards[username] or { points = 0, maxTier = 0 }
    awards[username] = { points = award.points + points, maxTier = math.max(award.maxTier, tier) }
    return "pending"
end

-- Pays what the player earned while disconnected. Does not call State.changed: the caller sends the state. Returns {points, maxTier}, or nil if there was nothing.
function State.claim(username)
    local awards = State.get().pendingAwards
    local award = awards[username]
    if not award then return nil end
    pay(username, award.points, award.maxTier)
    awards[username] = nil
    return award
end

return State
