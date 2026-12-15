-- What a dead character leaves behind. Pure: no game calls.
--   legacy = {owner, value, x, y, z, status, serial, female, mutations = {[id] = true}, copy}
--     status  "corpse"   its sample is inside the body of the player
--             "zombie"   the body rose and the zombie stands for the sample: no item exists
--             "dropped"  the sample is, or is about to be, loose in the world or in somebody's hands
--             "claimed"  its points were paid
--     serial  of the only good sample: each new one voids the one before, see server/PlagueGenetics/Death.lua
--     copy    outfit id of the zombie the mod created because the game had lost the first one, or nil
local Legacy = {}

-- Everything the mod knows of a character.
function Legacy.newPlayer()
    return {
        points = 0, spentPoints = 0, perks = {}, combatCategory = nil, maxTierParticipated = 0,
        mutations = {}, rejectionEffects = {}, -- [id] = true. Also sickness, only while it lasts, and nausea: see Sickness
        traitsGranted = {}, traitsRemoved = {}, -- [id] = true, game traits changed by perks and rejections, see TraitEffects
        sensed = {}, -- [heartId] = {x, y}, the error of its mark on the map, kept by wipe; lastSenseDay, the game day of the last ones
        lifeId = 1, -- goes up when the character dies, to reject late requests of the previous one
    }
end

-- Everything that is lost with the character. Returns the same table, clean.
-- The errors of the sensed hearts stay: with new ones after each death, the average of the marks would give the place away.
-- The traits changed by perks are kept here until PlayerEffects undoes them in the living character (State.changed calls it),
-- and so is the nausea of a sickness, in p.nausea, until Sickness takes it away.
function Legacy.wipe(p)
    local lifeId, granted, removed, sensed = p.lifeId, p.traitsGranted, p.traitsRemoved, p.sensed
    p.nausea = p.sickness and p.sickness.left and { base = p.sickness.base, left = p.sickness.left } or p.nausea
    p.combatCategory, p.lastSenseDay, p.sickness = nil, nil, nil
    for field, value in pairs(Legacy.newPlayer()) do p[field] = value end
    p.lifeId, p.traitsGranted, p.traitsRemoved = lifeId + 1, granted or {}, removed or {}
    p.sensed = sensed or {}
    return p
end

-- Points kept by the sample of that character, rounded down.
function Legacy.value(pdata, cfg)
    local mutations = 0
    for _ in pairs(pdata.mutations or {}) do mutations = mutations + 1 end
    local all = (pdata.spentPoints or 0) + (pdata.points or 0) + cfg.mutationPointValue * mutations
    return math.max(0, math.floor(cfg.legacyFraction * all))
end

-- A sample is used by username. owner, status and serial: of its legacy, all nil if there is none. sampleSerial: of the sample.
-- Returns true, or false and "sample_unknown" | "sample_used" | "sample_void" | "not_owner".
function Legacy.canClaim(owner, username, status, serial, sampleSerial)
    if not owner then return false, "sample_unknown" end
    if status == "claimed" then return false, "sample_used" end
    if serial ~= sampleSerial then return false, "sample_void" end
    if owner ~= username then return false, "not_owner" end
    return true
end

-- What the zombie inherits from the mutations (a set or a list of ids), by the `zombie` effects of the catalog.
-- nightSense multiplies how far it finds people in the dark; nightSight says whether it does at all.
function Legacy.zombieBuffs(mutations, catalog, cfg)
    local has, buffs = {}, { toughnessMult = 1, damageMult = 1, sprinter = false, nightSight = false, nightSense = 1 }
    for key, value in pairs(mutations or {}) do has[key], has[value] = true, true end
    local mults = { zombieToughness = "toughnessMult", zombieDamage = "damageMult", zombieNightSense = "nightSense" }
    for _, mutation in ipairs(catalog.mutations) do
        for _, effect in ipairs(has[mutation.id] and mutation.zombie or {}) do
            local field = mults[effect.target]
            if field then buffs[field] = buffs[field] * (1 + cfg.values[effect.value] / 100) end
            if effect.target == "zombieSprint" then buffs.sprinter = true end
            if effect.target == "zombieNightSense" then buffs.nightSight = true end
        end
    end
    return buffs
end

-- The legacies whose sample is not in anybody's hands yet: the server has to follow the body or the zombie.
function Legacy.isOpen(legacy) return legacy.status == "corpse" or legacy.status == "zombie" end

return Legacy
