-- Communities and the table of the base on the server. The rules are in core/Community.lua, core/BaseTree.lua and core/Area.lua.
--   openBase {x, y, z}                              -> baseState. The square of the table that was clicked
--   deliverCores {communityId}                      -> every heart core of the inventory, bags included
--   buyBaseUpgrade {communityId, branch, level}     level: the one the player saw, so that nobody buys the next one by mistake
--   baseState {communityId, points, upgrades, coresDelivered, log, table, radius, range, view, station, reserve}, or {} for who no longer has a base
-- A refused request changes nothing and gets notify("rejected", {reason, base = true}). Reasons, in this order: "dead", "no_table",
-- "no_safehouse", "not_member", "too_far", then "other_table", "no_cores", "stale" or those of core/BaseTree.lua.
--
-- bases[id] (see BaseTree.new) also has table = {x, y, z} of the main tile, nil without one, and home = the corner of its safehouse.
-- Its members are those of the safehouse it was last seen in; while they have none, the last ones stay, so whoever of them
-- builds a table elsewhere finds the progress (Community.resolve says which one, if there are several). To move, the group removes
-- its old table or gives up the old safehouse first: while both stand, the new safehouse is another community. A safehouse where none of them is left belongs to other people: it changes nothing.
-- In single player there are no safehouses: the table is valid anywhere and the community is the player, whatever their name:
-- there the username is that of the character, so it changes after each death.
if isClient() then return end

local Area = require "PlagueGenetics/core/Area"
local BaseTree = require "PlagueGenetics/core/BaseTree"
local Catalog = require "PlagueGenetics/Catalog"
local Commands = require "PlagueGenetics/Commands"
local Community = require "PlagueGenetics/core/Community"
local Config = require "PlagueGenetics/Config"
local Items = require "PlagueGenetics/Items"
local Net = require "PlagueGenetics/Net"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local State = require "PlagueGenetics/State"
local TableObject = require "PlagueGenetics/TableObject"
local Tables = require "PlagueGenetics/core/Tables"
local World = require "PlagueGenetics/World"

local BaseTable = {}

-- ---- Safehouses ----

-- {id, members} of the safehouse that covers that square, or nil.
local function homeAt(x, y)
    if isServer() then return World.safehouseAt(x, y) end
    local player = getPlayer()
    return player and { id = "single player", members = { player:getUsername() } } or nil
end

-- Where the community lives now, with a table or without one.
local function homeOf(base)
    if not isServer() then return homeAt() end
    return base.table and homeAt(base.table.x, base.table.y) or base.home and isServer() and World.safehouseNamed(base.home) or nil
end

-- ---- The records ----

local function isGone(at)
    local square = World.square(at.x, at.y, at.z)
    return square ~= nil and TableObject.on(square) == nil -- not loaded: it is still there
end

local function samePlace(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end

-- Brings the record up to date with the world: a table that is gone, and who lives in the safehouse.
local function refresh(base)
    if base.table and isGone(base.table) then base.table = nil end
    local home = homeOf(base)
    if home and (not isServer() or Community.shares(base.members, home.members)) then base.members, base.home = home.members, home.id end
end

-- The safehouse of its table, or nil if the table is not in use: there is none, or it is in no safehouse or in that of other people.
local function activeHome(base)
    local home = base.table and homeAt(base.table.x, base.table.y)
    return home and Community.shares(base.members, home.members) and home or nil
end

-- What communityAt reads, up to 10 s old: {id, x, y} of each table in use, by id.
local active, radius = nil, 0

local watchers = {}
-- fn() runs whenever the tables in use and the upgrades may have changed. It must be cheap and must not ask for another refresh.
function BaseTable.onRefresh(fn) watchers[#watchers + 1] = fn end

local function refreshAll(cfg)
    active, radius = {}, cfg.baseRadius
    for id, base in pairs(State.get().bases) do
        refresh(base)
        if activeHome(base) then active[#active + 1] = { id = id, x = base.table.x, y = base.table.y } end
    end
    table.sort(active, function(a, b) return a.id < b.id end)
    for i = 1, #watchers do watchers[i]() end
end

-- List of {id, x, y} of the tables in use, read only.
function BaseTable.inUse()
    if not active then refreshAll(Config.get()) end
    return active
end

-- The community whose area covers that square, or nil. With several, that of the nearest table. Floors do not count.
-- Cheap: it only goes through the tables in use, so it can be called for every object of a loop.
function BaseTable.communityAt(x, y)
    if not active then refreshAll(Config.get()) end
    local found, nearest = nil, nil
    for i = 1, #active do
        local at = active[i]
        if Area.contains(at, x, y, radius) then
            local distance = (x - at.x) ^ 2 + (y - at.y) ^ 2
            if not found or distance < nearest then found, nearest = at.id, distance end
        end
    end
    return found
end

-- The community that uses a table in that safehouse, or nil.
local function tableIn(home)
    for i = 1, #active do
        if homeAt(active[i].x, active[i].y).id == home.id then return active[i].id end
    end
    return nil
end

-- The community that has its table in the safehouse that covers that square, or nil and "no_safehouse", "not_member" or "no_table".
-- username: who has to belong to that safehouse (optional).
function BaseTable.communityOfHome(x, y, username)
    refreshAll(Config.get())
    local home = homeAt(x, y)
    if not home then return nil, "no_safehouse" end
    if username and not Tables.has(home.members, username) then return nil, "not_member" end
    local id = tableIn(home)
    if not id then return nil, "no_table" end
    return id
end

-- From now on that community uses the table that is there and lives in that safehouse. Nobody else keeps either of them.
local function bind(id, at, home, cfg)
    for _, base in pairs(State.get().bases) do
        if base.table and samePlace(base.table, at) then base.table = nil end
        if base.home == home.id then base.home = nil end
    end
    local base = State.get().bases[id]
    base.table, base.members, base.home = at, home.members, home.id
    refreshAll(cfg)
end

local function newCommunity(members)
    local s = State.get()
    local id = s.nextId
    s.nextId = id + 1
    s.bases[id] = BaseTree.new(members)
    return id
end

-- The community that takes a table that is in no use, an old one or a new one. `active` has to be up to date.
local function communityFor(home, cfg)
    local inUse = {} -- the safehouse itself has no table in use: these are all in others
    if isServer() then for i = 1, #active do inUse[active[i].id] = true end end -- in single player the last table built counts
    return Community.resolve(State.get().bases, home.members, home.id, inUse, function(base) return BaseTree.progress(base, cfg) end)
        or newCommunity(home.members)
end

-- ---- What the clients are told ----

local told = {} -- [username] = the last baseState sent to him

local extras, openers = {}, {}
-- fn(id, state) adds fields to the state of a base before it is compared and sent (the radar of the field lab). It must be cheap.
function BaseTable.addToState(fn) extras[#extras + 1] = World.guard("state of the base, extra", fn) end
-- fn(id) runs when a member opens the table.
function BaseTable.onOpen(fn) openers[#openers + 1] = World.guard("opening the table", fn) end

-- Tables are copied: in single player the client gets the very same table the server holds.
local function stateOf(id, cfg)
    local base = State.get().bases[id]
    local state = { communityId = id, points = base.points, upgrades = Tables.copy(base.upgrades), coresDelivered = Tables.copy(base.coresDelivered),
        log = Tables.copy(base.log), table = Tables.copy(base.table), radius = cfg.baseRadius, range = cfg.tableRange,
        view = BaseTree.view(base, cfg, Catalog), station = Tables.copy(base.station), reserve = Tables.copy(base.reserve) }
    for i = 1, #extras do extras[i](id, state) end
    return state
end

-- His base: the one he was looking at if it is still his, else the first one. {} if he has none.
local function stateFor(username, looking, cfg)
    local first, bases = nil, State.get().bases
    for i = 1, #active do
        local id = active[i].id
        if Tables.has(bases[id].members, username) then
            if id == looking then return stateOf(id, cfg) end
            first = first or id
        end
    end
    return first and stateOf(first, cfg) or {}
end

-- id: the base to show. always: also when he has been told the same before.
local function tell(player, cfg, always, id)
    local username = player:getUsername()
    local before = told[username]
    local state = stateFor(username, id or before and before.communityId, cfg)
    if not always and Tables.same(state, before) then return end
    told[username] = state
    if state.communityId or before and before.communityId then Net.send(player, "baseState", state) end
end

-- Whoever has asked for his state and has now another one. The others get it when they ask.
local function tellAll(cfg)
    local players = World.players()
    for i = 1, #players do
        if told[players[i]:getUsername()] then tell(players[i], cfg) end
    end
end

-- Whoever changes the record of a community from outside says so here.
function BaseTable.changed()
    local cfg = Config.get()
    refreshAll(cfg)
    tellAll(cfg)
end

Commands.onSync("state of the base", function(player)
    local cfg = Config.get()
    refreshAll(cfg)
    tell(player, cfg, true)
end)

PlayerEffects.afterPass("the bases", function(here)
    local gone = {}
    for username in pairs(told) do if not here[username] then gone[#gone + 1] = username end end
    for i = 1, #gone do told[gone[i]] = nil end
    BaseTable.changed()
end)

-- ---- Who may use a table ----

-- at: where the table is. Returns its safehouse, or nil and the reason.
local function access(player, at, cfg)
    local home = homeAt(at.x, at.y)
    if not home then return nil, "no_safehouse" end
    if not Tables.has(home.members, player:getUsername()) then return nil, "not_member" end
    -- The position of a square is its corner; that of a player standing in the middle of it is half a tile further.
    if math.floor(player:getZ()) ~= at.z or not Area.contains(at, player:getX() - 0.5, player:getY() - 0.5, cfg.tableRange) then
        return nil, "too_far"
    end
    return home
end

local function reject(player, reason) Net.notify(player, "rejected", { reason = reason, base = true }) end

-- The record of the community a client names, if he may use its table now. Else nil and the reason.
local function baseFor(player, id, cfg)
    if player:isDead() then return nil, "dead" end
    refreshAll(cfg)
    local base = type(id) == "number" and id == id and State.get().bases[id]
    if not base or not base.table then return nil, "no_table" end
    local home, reason = access(player, base.table, cfg)
    if not home then return nil, reason end
    if not Tables.has(base.members, player:getUsername()) then return nil, "not_member" end
    return base
end

-- For the other modules of the table (the field lab): the record of the community if this player may use its table now, else nil and
-- the reason (it is not told to him).
function BaseTable.baseFor(player, id) return baseFor(player, id, Config.get()) end

-- ---- The table ----

-- The community that uses the table that is there, or the one it has to be given to. nil and the reason if it cannot be used.
local function ownerOf(at, home, cfg)
    local bases = State.get().bases
    for i = 1, #active do
        if samePlace(bases[active[i].id].table, at) then return active[i].id end
    end
    -- A table without a community: that of a group that left, or one this mod did not see being built.
    if tableIn(home) then return nil, "other_table" end
    local id = communityFor(home, cfg)
    bind(id, at, home, cfg)
    return id
end

Commands.register("openBase", function(player, args)
    if player:isDead() then return reject(player, "dead") end
    local x, y, z = args.x, args.y, args.z
    local square = type(x) == "number" and type(y) == "number" and type(z) == "number" and x == x and y == y and z == z and World.square(x, y, z)
    local object = square and TableObject.on(square)
    if not object then return reject(player, "no_table") end
    local cfg, at = Config.get(), TableObject.place(object)
    refreshAll(cfg)
    local home, reason = access(player, at, cfg)
    if not home then return reject(player, reason) end
    local id, problem = ownerOf(at, home, cfg)
    if not id then return reject(player, problem) end
    for i = 1, #openers do openers[i](id) end
    tellAll(cfg)
    tell(player, cfg, true, id)
end)

-- A table has just been built. Returns true, or false and the reason ("no_safehouse", "not_member", "has_table").
function BaseTable.onPlaced(object, player)
    local cfg, at = Config.get(), TableObject.place(object)
    local home = homeAt(at.x, at.y)
    if not home then return false, "no_safehouse" end
    if not Tables.has(home.members, player:getUsername()) then return false, "not_member" end
    refreshAll(cfg)
    if isServer() and tableIn(home) then return false, "has_table" end
    local id = communityFor(home, cfg)
    bind(id, at, home, cfg)
    World.log("community " .. id .. " uses the table at " .. at.x .. "," .. at.y .. "," .. at.z .. ", built by " .. player:getUsername())
    tellAll(cfg)
    return true
end

-- The two functions named in scripts/PlagueGenetics_entities.txt. In multiplayer, client/BaseTableCheck.lua has the one of the clients.
PlagueGeneticsTable = {}

-- Asked for each tile, also right before the materials are taken: only a plain true lets the table be built.
function PlagueGeneticsTable.OnIsValid(params)
    if not isServer() then return true end
    local home = homeAt(params.square:getX(), params.square:getY())
    if not home then return false end
    refreshAll(Config.get())
    return tableIn(home) == nil
end

-- After each tile is built. The materials are already gone: the game does not say who builds in OnIsValid, and stops strangers
-- only in their own game.
function PlagueGeneticsTable.OnCreate(params)
    local object, player = params.thumpable, params.character
    local square = object:getSquare()
    local home = homeAt(square:getX(), square:getY())
    if not home or not Tables.has(home.members, player:getUsername()) then
        square:RemoveTileObject(object)
        World.log("removed a table built by " .. player:getUsername() .. " outside his safehouse")
        return { objectAlreadyTransmitted = true } -- no client has seen it
    end
    object:setIsDismantable(false) -- the game lets everything that is built be taken apart, which would give materials back
    if (object:getMasterObject() or object) == object then World.guard("a new table", BaseTable.onPlaced)(object, player) end
    return nil
end

-- ---- Cores and upgrades ----

Commands.register("deliverCores", function(player, args)
    local cfg = Config.get()
    local base, reason = baseFor(player, args.communityId, cfg)
    if not base then return reject(player, reason) end
    local cores, tiers = player:getInventory():getAllTypeRecurse(Items.CORE), {}
    for i = 0, cores:size() - 1 do
        local item = cores:get(i)
        local tier = item:getModData().pg_tier
        World.guard("taking a core", Items.take)(item)
        if item:getContainer() == nil then tiers[#tiers + 1] = tier or 1 end -- what is gone is paid, whatever else fails
    end
    if #tiers == 0 then return reject(player, "no_cores") end
    local points = BaseTree.deliver(base, tiers, player:getUsername(), cfg)
    Net.notify(player, "core_delivered", { count = #tiers, points = points })
    tellAll(cfg)
end)

Commands.register("buyBaseUpgrade", function(player, args)
    local cfg, username = Config.get(), player:getUsername()
    local base, reason = baseFor(player, args.communityId, cfg)
    if not base then return reject(player, reason) end
    local branch = args.branch
    local level = type(branch) == "string" and base.upgrades[branch] or 0
    if args.level ~= nil and args.level ~= level + 1 then return reject(player, "stale") end
    local ok, problem = BaseTree.buy(base, branch, username, cfg, Catalog)
    if not ok then return reject(player, problem) end
    refreshAll(cfg) -- the effects of the base are others now
    local players, upgradeId = World.players(), Catalog.baseBranch(branch).levels[level + 1].id
    for i = 1, #players do
        if Tables.has(base.members, players[i]:getUsername()) then
            Net.notify(players[i], "base_upgrade", { username = username, upgradeId = upgradeId })
        end
    end
    tellAll(cfg)
end)

-- ---- Repair by hand ----

-- The table an admin means: the one beside him (also an old one that nobody uses), else the one in use in the safehouse where he
-- stands, else the nearest one in use. Returns its place, or nil.
local function tableFor(player, cfg)
    local px, py, reach = math.floor(player:getX()), math.floor(player:getY()), math.floor(cfg.tableRange)
    local found, nearest = nil, nil
    local function offer(at)
        local distance = (at.x - px) ^ 2 + (at.y - py) ^ 2
        if not found or distance < nearest then found, nearest = at, distance end
    end
    for x = px - reach, px + reach do
        for y = py - reach, py + reach do
            local square = World.square(x, y, math.floor(player:getZ()))
            local object = square and TableObject.on(square)
            if object then offer(TableObject.place(object)) end
        end
    end
    if found then return found end
    local home, bases = homeAt(px, py), State.get().bases
    local own = home and tableIn(home)
    if own then return Tables.copy(bases[own].table) end
    for i = 1, #active do offer(Tables.copy(bases[active[i].id].table)) end
    return found
end

-- The table of the admin (see tableFor) and the people of its safehouse go to community `id`, with its points and upgrades. The
-- community that had that table keeps its record with no table and no members, so it does not come back by itself at the
-- next table: only another rebind brings it back. Returns the text for the admin, which names it.
function BaseTable.rebind(player, id)
    local cfg, bases = Config.get(), State.get().bases
    refreshAll(cfg)
    local at = tableFor(player, cfg)
    if not at then return "no table of a base found: stand beside one" end
    local where = "the table at " .. at.x .. "," .. at.y .. "," .. at.z
    local home = homeAt(at.x, at.y)
    if not home then return where .. " is not inside a safehouse" end
    local displaced = ""
    for other, base in pairs(bases) do
        if other ~= id and (base.table and samePlace(base.table, at) or base.home == home.id) then
            base.members, base.home = {}, nil
            displaced = displaced .. "; community " .. other .. " is left without table and members (/pg rebind " .. other .. " gives it back)"
        end
    end
    bind(id, at, home, cfg)
    tellAll(cfg)
    return where .. " belongs now to community " .. id .. " (" .. bases[id].points .. " points), members: " .. table.concat(home.members, ", ") .. displaced
end

return BaseTable
