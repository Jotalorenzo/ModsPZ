-- /pg admin commands, typed in chat (client/PlagueGenetics/AdminChat.lua forwards them).
if isClient() then return end

local BaseTable = require "PlagueGenetics/BaseTable"
local Commands = require "PlagueGenetics/Commands"
local Death = require "PlagueGenetics/Death"
local Items = require "PlagueGenetics/Items"
local Legacy = require "PlagueGenetics/core/Legacy"
local Net = require "PlagueGenetics/Net"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local Admin = {}

local MAX_POINTS = 100000 -- per command: a typing mistake should not ruin a character

local actions, usages, order = {}, {}, {}

-- fn(player, words) -> text [, rows]. words[1] is the first one after the name. Returning nil shows the usage.
-- rows: list of {key, values...} for a window instead of the line of chat; the client translates IGUI_PG_list_<key>.
function Admin.add(name, usage, fn)
    if not actions[name] then order[#order + 1] = name end
    actions[name], usages[name] = fn, usage
end

-- The whole number in text, or nil if it is anything else or out of range. Written so that NaN fails too.
local function wholeNumber(text, min, max)
    local n = tonumber(text)
    if n and n >= min and n <= max and n == math.floor(n) then return n end
    return nil
end

-- The points in text, or nil and what is wrong.
local function pointsFrom(text)
    local n = wholeNumber(text, -MAX_POINTS, MAX_POINTS)
    return n, "'" .. tostring(text) .. "' is not a whole number between -" .. MAX_POINTS .. " and " .. MAX_POINTS
end

-- Usernames are compared in any case and with or without quotes.
local function plain(name)
    local text = name:lower():gsub('"', "")
    return text
end

-- Every username the mod can tell: connected, with a record, or with points waiting.
local function knownUsers()
    local s, seen, list = State.get(), {}, {}
    local function add(name)
        if not seen[name] then
            seen[name] = true
            list[#list + 1] = name
        end
    end
    local players = World.players()
    for i = 1, #players do add(players[i]:getUsername()) end
    for name in pairs(s.players) do add(name) end
    for name in pairs(s.pendingAwards) do add(name) end
    table.sort(list)
    return list
end

-- words[1..last] as a username -> the real one, or nil and what is wrong. An exact match wins.
local function findUser(words, last)
    local text, known, matches = table.concat(words, " ", 1, last), knownUsers(), {}
    for i = 1, #known do
        if known[i] == text then return text end
        if plain(known[i]) == plain(text) then matches[#matches + 1] = known[i] end
    end
    if #matches == 1 then return matches[1] end
    if #matches > 1 then return nil, "several players match '" .. text .. "', type it exactly: " .. table.concat(matches, ", ") end
    return nil, "no player called '" .. text .. "'. Known: " .. (#known > 0 and table.concat(known, ", ") or "none")
end

-- Action that takes "<user> <n>", where the name may have spaces: apply(username, text of n) -> text.
local function userAndValue(apply)
    return function(_, words)
        if #words < 2 then return nil end
        local username, problem = findUser(words, #words - 1)
        if not username then return problem end
        return apply(username, words[#words])
    end
end

Admin.add("points", "points <user> <n>", userAndValue(function(username, text)
    local n, problem = pointsFrom(text)
    if not n then return problem end
    local p = State.player(username)
    p.points = math.max(0, p.points + n)
    State.changed(username)
    return username .. " has " .. p.points .. " points"
end))

Admin.add("tier", "tier <user> <0-3>", userAndValue(function(username, text)
    local n = wholeNumber(text, 0, 3)
    if not n then return "the tier goes from 0 to 3" end
    State.player(username).maxTierParticipated = n
    State.changed(username)
    return username .. " has taken part up to tier " .. n
end))

Admin.add("reset", "reset <user>", function(_, words)
    if #words < 1 then return nil end
    local username, problem = findUser(words, #words)
    if not username then return problem end
    return username .. " starts from zero (life " .. State.wipe(username).lifeId .. ")"
end)

-- The record of the community in text, or nil and what is wrong.
local function findBase(text)
    local id = tonumber(text)
    local base = id and State.get().bases[id]
    if base then return base, id end
    return nil, "no community with id " .. text .. " exists yet"
end

Admin.add("basepoints", "basepoints <communityId> <n>", function(_, words)
    if #words < 2 then return nil end
    local base, unknown = findBase(words[1])
    if not base then return unknown end
    local n, problem = pointsFrom(words[2])
    if not n then return problem end
    base.points = math.max(0, base.points + n)
    BaseTable.changed()
    return "community " .. words[1] .. " has " .. base.points .. " points"
end)

-- What it does exactly: BaseTable.rebind.
Admin.add("rebind", "rebind <communityId>", function(player, words)
    if #words < 1 then return nil end
    local base, id = findBase(words[1])
    return base and BaseTable.rebind(player, id) or id
end)

local function give(player, item) Items.give(player:getInventory(), item) end

Admin.add("give", "give core <tier>, give tissue or give sample <value>", function(player, words)
    if words[1] == "core" then
        local tier = wholeNumber(words[2], 1, 3)
        if not tier then return "the tier of the core must be 1, 2 or 3" end
        give(player, Items.core(tier))
        return "T" .. tier .. " core given"
    elseif words[1] == "tissue" then
        give(player, Items.tissue())
        return "mutated tissue given"
    elseif words[1] == "sample" then
        local value = wholeNumber(words[2], 1, MAX_POINTS)
        if not value then return "the value of the sample must be a whole number between 1 and " .. MAX_POINTS end
        Death.giveSample(player, value)
        return "genetic sample of " .. value .. " points given"
    end
    return nil
end)

Admin.add("list", "list", function()
    local s, lines, users = State.get(), {}, knownUsers()
    local rows = { { "players" } }
    local function row(values) rows[#rows + 1] = values end
    for i = 1, #users do
        local p, award = s.players[users[i]], s.pendingAwards[users[i]]
        if p then
            lines[#lines + 1] = users[i] .. ": " .. p.points .. " points, " .. p.spentPoints .. " spent, tier "
                .. p.maxTierParticipated .. ", life " .. p.lifeId
            row({ "player", users[i], p.points, p.spentPoints, p.maxTierParticipated })
        end
        if award then
            lines[#lines + 1] = users[i] .. ": " .. award.points .. " points pending (T" .. award.maxTier .. ")"
            row({ "pending", users[i], award.points, award.maxTier })
        end
    end
    if #rows == 1 then row({ "none" }) end
    row({ "bases" })
    local before = #rows
    for id, base in pairs(s.bases) do
        row({ "base", id, base.points, #base.members > 0 and table.concat(base.members, ", ") or "-" })
        if base.table then row({ "table", base.table.x, base.table.y, base.table.z }) else row({ "no_table" }) end
        lines[#lines + 1] = "community " .. id .. ": " .. base.points .. " points, "
        .. (base.table and "table at " .. base.table.x .. "," .. base.table.y .. "," .. base.table.z or "no table") .. ", " .. table.concat(base.members, " ")
    end
    if #rows == before then row({ "none" }) end
    local cores = 0
    for i = 1, #s.pendingDrops do
        local drop = s.pendingDrops[i]
        if drop.tier then -- the samples are below, with the others
            cores = cores + 1
            if cores == 1 then row({ "drops" }) end
            lines[#lines + 1] = "core waiting: T" .. drop.tier .. " at " .. drop.x .. "," .. drop.y .. "," .. drop.z
            row({ "drop", drop.tier, drop.x, drop.y, drop.z })
        end
    end
    local samples = 0
    for id, legacy in pairs(s.legacies) do
        if legacy.status ~= "claimed" then
            samples = samples + 1
            if samples == 1 then row({ "samples" }) end
            lines[#lines + 1] = "sample " .. id .. " of " .. legacy.owner .. ": " .. legacy.value .. " points, " .. legacy.status .. " at "
                .. legacy.x .. "," .. legacy.y .. "," .. legacy.z
            row({ (Legacy.isOpen(legacy) and "sample_" .. legacy.status or "sample_dropped"), legacy.owner, legacy.value, legacy.x, legacy.y })
        end
    end
    return #lines > 0 and table.concat(lines, " | ") or "nothing yet", rows
end)

local function help()
    local list = {}
    for i = 1, #order do list[i] = usages[order[i]] end
    return "/pg " .. table.concat(list, " | ")
end

-- words: what was typed after /pg, as the client sent it.
function Admin.run(player, words)
    if type(words) ~= "table" then words = {} end
    local name, rest = tostring(words[1]), {}
    for i = 2, #words do rest[i - 1] = tostring(words[i]) end
    if not actions[name] then return help() end
    local ok, result, rows = pcall(actions[name], player, rest)
    if not ok then
        World.log("ERROR in /pg " .. name .. ": " .. tostring(result))
        return "error: " .. tostring(result)
    end
    return result or "usage: /pg " .. usages[name], rows
end

Commands.register("admin", function(player, args)
    local text, rows = Admin.run(player, args.words)
    Net.send(player, "adminReply", { text = text, rows = rows })
end, { admin = true })

return Admin
