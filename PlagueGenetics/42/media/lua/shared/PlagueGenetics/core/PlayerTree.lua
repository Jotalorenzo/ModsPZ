-- Rules of the personal perk tree (design §5.2, §6.1). Pure: no game calls, no state of its own.
-- Everything is given as a parameter: pdata (the record of State.player), cfg (Config.get(), plus cfg.apiVersion set by the
-- server) and catalog (Catalog). Ids and categories may come straight from a client: anything is accepted and refused.
--
-- Reasons (strings; the client translates IGUI_PG_reason_<reason>). When several apply, the FIRST of this list is
-- returned, by both canBuy and view:
--   1 "unknown"         the id is not a perk of the personal tree
--   2 "owned"           already bought
--   3 "api_version"     the perk needs a PlagueHearts API newer than cfg.apiVersion (perk.minApi; nil counts as 1)
--   4 "chain"           the previous level of its branch is missing
--   5 "tier"            maxTierParticipated is below cfg.levelTierReq[level]
--   6 "needs_category"  the first level of the combat branch, with no valid weapon category chosen or given
--   7 "no_points"       fewer points than cfg.levelCosts[level]
local PlayerTree = {}

local function validCategory(category, catalog)
    if type(category) ~= "string" then return false end
    for _, entry in ipairs(catalog.weaponCategories) do
        if entry.id == category then return true end
    end
    return false
end

-- The perk that chooses the weapon category: level 1 of the combat branch.
function PlayerTree.choosesCategory(perk, catalog)
    return perk.level == 1 and catalog.branchOf(perk.id).id == "combat"
end

-- category: what the player picked, only read for the perk that chooses it.
-- Returns true, or false and the reason. Never changes anything.
function PlayerTree.canBuy(pdata, perkId, cfg, catalog, category)
    if type(perkId) ~= "string" then return false, "unknown" end
    local perk = catalog.perk(perkId)
    if not perk then return false, "unknown" end
    if pdata.perks[perkId] then return false, "owned" end
    if (perk.minApi or 1) > (cfg.apiVersion or 1) then return false, "api_version" end
    if perk.level > 1 then
        local before = catalog.branchOf(perkId).perks[perk.level - 1]
        if not pdata.perks[before.id] then return false, "chain" end
    end
    if pdata.maxTierParticipated < cfg.levelTierReq[perk.level] then return false, "tier" end
    if PlayerTree.choosesCategory(perk, catalog) and not (validCategory(pdata.combatCategory, catalog) or validCategory(category, catalog)) then
        return false, "needs_category"
    end
    if pdata.points < cfg.levelCosts[perk.level] then return false, "no_points" end
    return true
end

-- Buys the perk: takes the points and marks it. The category is only used by the perk that chooses it, and only if the
-- character has none yet. All or nothing: when it returns false, pdata is as it was.
function PlayerTree.buy(pdata, perkId, category, cfg, catalog)
    local ok, reason = PlayerTree.canBuy(pdata, perkId, cfg, catalog, category)
    if not ok then return false, reason end
    local perk = catalog.perk(perkId)
    local cost = cfg.levelCosts[perk.level]
    if PlayerTree.choosesCategory(perk, catalog) and not validCategory(pdata.combatCategory, catalog) then pdata.combatCategory = category end
    pdata.points = pdata.points - cost
    pdata.spentPoints = pdata.spentPoints + cost
    pdata.perks[perkId] = true
    return true
end

-- {[perkId] = {state = "owned" | "available" | "locked", reason}} for every perk. available is exactly what canBuy accepts;
-- locked carries the first reason (also "no_points": the window shows it dimmed). The specialty is asked for its
-- category when clicked, so a missing category does not lock it.
function PlayerTree.view(pdata, cfg, catalog)
    local view, anyCategory = {}, catalog.weaponCategories[1].id
    for _, branch in ipairs(catalog.playerBranches) do
        for _, perk in ipairs(branch.perks) do
            if pdata.perks[perk.id] then
                view[perk.id] = { state = "owned" }
            else
                local ok, reason = PlayerTree.canBuy(pdata, perk.id, cfg, catalog, anyCategory)
                view[perk.id] = ok and { state = "available" } or { state = "locked", reason = reason }
            end
        end
    end
    return view
end

return PlayerTree
