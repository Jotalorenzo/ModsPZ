-- The rules of the mutations. Pure: no game calls. Texts of the reasons: IGUI_PG_reason_*.
-- pdata.mutations and pdata.rejectionEffects are sets, {[id] = true}.
local Mutations = {}

function Mutations.count(mutations)
    local n = 0
    for _ in pairs(mutations or {}) do n = n + 1 end
    return n
end

local function has(mutations, mutId)
    for key, value in pairs(mutations or {}) do if key == mutId or value == mutId then return true end end
    return false
end

-- target = {alive, mutations, distance (tiles), lifeIdMatch}. Returns true, or false and
-- "stale" (a character of the request is no longer the same) | "dead" | "range" | "has_it" | "max".
function Mutations.canInject(target, mutId, cfg)
    if not target.lifeIdMatch then return false, "stale" end
    if not target.alive then return false, "dead" end
    if target.distance > cfg.injectRange then return false, "range" end
    if has(target.mutations, mutId) then return false, "has_it" end
    if Mutations.count(target.mutations) >= cfg.maxMutations then return false, "max" end
    return true
end

-- Adds the mutation, and perhaps a rejection. rng() -> [0,1): is there one, is it permanent, which one.
-- skip: optional set of rejection effects that would change nothing in this character.
-- Returns {rejected, outcome = "none" | "permanent" | "sickness", effectId}. The sickness is up to the caller.
function Mutations.inject(pdata, mutId, rng, cfg, catalog, skip)
    pdata.mutations, pdata.rejectionEffects = pdata.mutations or {}, pdata.rejectionEffects or {}
    pdata.mutations[mutId] = true
    if rng() >= cfg.rejectionChance then return { rejected = false, outcome = "none" } end
    local left = {}
    for _, effect in ipairs(catalog.rejectionEffects) do
        if not pdata.rejectionEffects[effect.id] and not (skip and skip[effect.id]) then left[#left + 1] = effect.id end
    end
    if rng() < cfg.rejectionPermanentShare and #left > 0 then
        local id = left[math.min(#left, 1 + math.floor(rng() * #left))]
        pdata.rejectionEffects[id] = true
        return { rejected = true, outcome = "permanent", effectId = id }
    end
    return { rejected = true, outcome = "sickness" }
end

-- carried = {fragments, tissue, syringe}: how many of each the player has. What he lacks first, by the same names, or nil.
function Mutations.missing(carried, cfg)
    if carried.fragments < cfg.mutationFragments then return "fragments" end
    if carried.tissue < cfg.mutationTissue then return "tissue" end
    if carried.syringe < 1 then return "syringe" end
    return nil
end

return Mutations
