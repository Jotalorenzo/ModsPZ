-- Server state. Lives in the global ModData "PlagueGenetics", which the game saves with the world. Only numbers, strings,
-- booleans and tables of them survive a restart; keys keep their type (a heart id is a number, a username a string).
--   players[username]       see newPlayer
--   bases[communityId]      communities and their upgrades
--   legacies[id]            genetic samples of dead characters
--   processedHearts[id]     true once a destroyed heart has paid
--   pendingAwards[username] {points, maxTier} earned by taking part while disconnected, paid by State.claim
--   pendingDrops            list of {tier, x, y, z, core, tissue}: cores and tissue still to be placed, see HeartListener
--   nextId                  for communities and legacies
if isClient() then return end

local World = require "PlagueGenetics/World"

local State = {}

function State.get()
    local s = ModData.getOrCreate("PlagueGenetics")
    if not s.schema then
        s.schema, s.nextId = 1, 1
        s.players, s.bases, s.legacies = {}, {}, {}
        s.processedHearts, s.pendingAwards, s.pendingDrops = {}, {}, {}
    end
    return s
end

local function newPlayer()
    return {
        points = 0, spentPoints = 0, perks = {}, combatCategory = nil, maxTierParticipated = 0,
        mutations = {}, rejectionEffects = {},
        lifeId = 1, -- goes up when the character dies, to reject late requests of the previous one
    }
end

-- The record of the current character. Kept by username, so it survives disconnections.
function State.player(username)
    local players = State.get().players
    if not players[username] then players[username] = newPlayer() end
    return players[username]
end

-- Everything that is lost with the character. Returns the clean record.
function State.wipe(username)
    local p = State.player(username)
    local lifeId = p.lifeId
    p.combatCategory = nil
    for field, value in pairs(newPlayer()) do p[field] = value end
    p.lifeId = lifeId + 1
    State.get().pendingAwards[username] = nil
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
        return "paid"
    end
    if not participated then return nil end
    local awards = State.get().pendingAwards
    local award = awards[username] or { points = 0, maxTier = 0 }
    awards[username] = { points = award.points + points, maxTier = math.max(award.maxTier, tier) }
    return "pending"
end

-- Pays what the player earned while disconnected. Returns {points, maxTier}, or nil if there was nothing.
function State.claim(username)
    local awards = State.get().pendingAwards
    local award = awards[username]
    if not award then return nil end
    pay(username, award.points, award.maxTier)
    awards[username] = nil
    return award
end

return State
