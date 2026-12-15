-- Rules of the tree of the base (design §7.3, §7.4). Pure: no game calls, no state of its own.
-- base: a record of State.get().bases, see BaseTree.new. cfg: Config.get(). catalog: Catalog. The branch may come straight
-- from a client: anything is accepted and refused.
--
-- Reasons (the client translates IGUI_PG_reason_base_<reason>). When several apply, the FIRST of this list is returned:
--   1 "unknown"    it is not a branch of the base
--   2 "max"        every level is bought
--   3 "tier"       no core of the tier cfg.levelTierReq[level] has been delivered (exactly that tier: a T3 is not a T2)
--   4 "no_points"  fewer points than cfg.levelCosts[level]
local BaseTree = {}

-- The record of a community that has just been made. The server adds `table` {x, y, z} and `home`, see BaseTable.
--   log   list of {username, count, points} (a delivery) or {username, upgradeId} (a purchase), the newest one last
function BaseTree.new(members)
    return { points = 0, upgrades = {}, coresDelivered = { t1 = 0, t2 = 0, t3 = 0 }, log = {}, members = members }
end

local function record(base, entry, cfg)
    base.log[#base.log + 1] = entry
    while #base.log > cfg.logSize do table.remove(base.log, 1) end
end

-- The tier whose core is still missing for that level, or nil.
local function missingTier(base, level, cfg)
    local tier = cfg.levelTierReq[level]
    if tier > 0 and base.coresDelivered["t" .. tier] < 1 then return tier end
    return nil
end

-- Returns true, or false and the reason. Never changes anything.
function BaseTree.canBuy(base, branch, cfg, catalog)
    local entry = type(branch) == "string" and catalog.baseBranch(branch)
    if not entry then return false, "unknown" end
    local level = (base.upgrades[branch] or 0) + 1
    if level > #entry.levels then return false, "max" end
    if missingTier(base, level, cfg) then return false, "tier" end
    if base.points < cfg.levelCosts[level] then return false, "no_points" end
    return true
end

-- Buys the next level of the branch. All or nothing: when it returns false, base is as it was.
function BaseTree.buy(base, branch, username, cfg, catalog)
    local ok, reason = BaseTree.canBuy(base, branch, cfg, catalog)
    if not ok then return false, reason end
    local level = (base.upgrades[branch] or 0) + 1
    base.points = base.points - cfg.levelCosts[level]
    base.upgrades[branch] = level
    record(base, { username = username, upgradeId = catalog.baseBranch(branch).levels[level].id }, cfg)
    return true
end

-- cores: list of tiers; one that is not 1, 2 or 3 counts as a T1. Returns the points they gave.
function BaseTree.deliver(base, cores, username, cfg)
    if #cores == 0 then return 0 end
    local total, delivered = 0, base.coresDelivered
    for i = 1, #cores do
        local tier = cfg.corePoints[cores[i]] and cores[i] or 1
        total = total + cfg.corePoints[tier]
        delivered["t" .. tier] = delivered["t" .. tier] + 1
    end
    base.points = base.points + total
    record(base, { username = username, count = #cores, points = total }, cfg)
    return total
end

-- What the community has earned: the points it has left and what its upgrades cost.
function BaseTree.progress(base, cfg)
    local total = base.points
    for _, level in pairs(base.upgrades) do
        for i = 1, level do total = total + cfg.levelCosts[i] end
    end
    return total
end

-- {[branch] = {level, state = "available" | "locked" | "max", reason, next, cost, tier}} for every branch.
-- next: id of the next upgrade; cost: what it costs; tier: the core that is still missing for it, or nil. None of them at the top.
function BaseTree.view(base, cfg, catalog)
    local view = {}
    for _, branch in ipairs(catalog.baseBranches) do
        local ok, reason = BaseTree.canBuy(base, branch.id, cfg, catalog)
        local level = base.upgrades[branch.id] or 0
        local entry = { level = level, state = ok and "available" or "locked", reason = reason }
        if reason == "max" then entry.state = "max"
        else entry.next, entry.cost, entry.tier = branch.levels[level + 1].id, cfg.levelCosts[level + 1], missingTier(base, level + 1, cfg) end
        view[branch.id] = entry
    end
    return view
end

return BaseTree
