-- The game traits that perks and rejection effects give. What they changed is written in the record of the player, so that it
-- can be undone and is never done twice: traitsGranted[id] = it was added, traitsRemoved[id] = one the character had was taken away.
-- A trait the player chose for himself is in neither, so it is never touched.
-- A perk never goes against a rejection: core/Effects.lua leaves that one out of what is asked for here.
if isClient() then return end

local World = require "PlagueGenetics/World"

local TraitEffects = {}

local SYNC_TRAITS = 2 -- SyncPlayerFieldsPacket: the bit of the traits

local function traitOf(id) return CharacterTrait.get(ResourceLocation.of(id)) end

-- The opposites of `entry` that the character has.
local function opposites(player, entry)
    local list = {}
    for _, id in ipairs(entry.opposites) do
        if player:hasTrait(traitOf(id)) then list[#list + 1] = id end
    end
    return list
end

-- Whether the character has that trait, or had it until a perk took it away.
function TraitEffects.had(player, pdata, id)
    return player:hasTrait(traitOf(id)) or (pdata.traitsRemoved or {})[id] == true
end

-- Forgets everything without touching anybody: the character that had the changes is dead.
function TraitEffects.forget(pdata) pdata.traitsGranted, pdata.traitsRemoved = {}, {} end

-- Leaves the character with what `wanted` (Effects.forPlayer(...).traits) asks for, and undoes what is no longer asked for.
function TraitEffects.reconcile(player, pdata, wanted)
    pdata.traitsGranted, pdata.traitsRemoved = pdata.traitsGranted or {}, pdata.traitsRemoved or {}
    local granted, removed, changed = pdata.traitsGranted, pdata.traitsRemoved, false
    local function set(id, on)
        local trait = traitOf(id)
        if player:hasTrait(trait) == on then return end
        if on then player:getCharacterTraits():add(trait) else player:getCharacterTraits():remove(trait) end
        changed = true
    end

    local keep, keepRemoved, undo, restore = {}, {}, {}, {}
    for _, entry in ipairs(wanted) do
        keep[entry.id] = true
        for _, id in ipairs(entry.opposites) do keepRemoved[id] = true end
    end
    for id in pairs(granted) do if not keep[id] then undo[#undo + 1] = id end end
    for id in pairs(removed) do if not keepRemoved[id] then restore[#restore + 1] = id end end
    for _, id in ipairs(undo) do set(id, false); granted[id] = nil end
    for _, id in ipairs(restore) do set(id, true); removed[id] = nil end

    for _, entry in ipairs(wanted) do
        local cured = false -- an opposite was taken away: that was the whole effect
        for _, id in ipairs(entry.opposites) do cured = cured or removed[id] == true end
        for _, id in ipairs(opposites(player, entry)) do
            set(id, false)
            removed[id], cured = true, true
        end
        if not cured and not player:hasTrait(traitOf(entry.id)) then
            set(entry.id, true)
            granted[entry.id] = true
        end
    end
    if changed and isServer() then sendSyncPlayerFields(player, SYNC_TRAITS) end
    if changed then World.log("traits of " .. player:getUsername() .. " updated") end
    return changed
end

return TraitEffects
