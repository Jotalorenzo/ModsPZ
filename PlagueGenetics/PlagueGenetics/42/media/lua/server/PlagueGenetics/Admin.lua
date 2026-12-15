-- /pg admin commands, typed in chat (client/PlagueGenetics/AdminChat.lua forwards them).
if isClient() then return end

local Commands = require "PlagueGenetics/Commands"
local Items = require "PlagueGenetics/Items"
local Net = require "PlagueGenetics/Net"
local State = require "PlagueGenetics/State"
local World = require "PlagueGenetics/World"

local Admin = {}

local MAX_POINTS = 100000 -- per command: a typing mistake should not ruin a character

local actions, usages, order = {}, {}, {}

-- fn(player, words) -> text. words[1] is the first one after the name. Returning nil shows the usage.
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
    return username .. " has " .. p.points .. " points"
end))

Admin.add("tier", "tier <user> <0-3>", userAndValue(function(username, text)
    local n = wholeNumber(text, 0, 3)
    if not n then return "the tier goes from 0 to 3" end
    State.player(username).maxTierParticipated = n
    return username .. " has taken part up to tier " .. n
end))

Admin.add("reset", "reset <user>", function(_, words)
    if #words < 1 then return nil end
    local username, problem = findUser(words, #words)
    if not username then return problem end
    return username .. " starts from zero (life " .. State.wipe(username).lifeId .. ")"
end)

Admin.add("basepoints", "basepoints <communityId> <n>", function(_, words)
    if #words < 2 then return nil end
    local bases, id = State.get().bases, tonumber(words[1])
    local base = bases[words[1]] or (id and bases[id])
    if not base then return "no community with id " .. words[1] .. " exists yet" end
    local n, problem = pointsFrom(words[2])
    if not n then return problem end
    base.points = math.max(0, base.points + n)
    return "community " .. words[1] .. " has " .. base.points .. " points"
end)

local function give(player, item)
    local inventory = player:getInventory()
    inventory:AddItem(item)
    sendAddItemToContainer(inventory, item)
end

Admin.add("give", "give core <tier> or give tissue", function(player, words)
    if words[1] == "core" then
        local tier = wholeNumber(words[2], 1, 3)
        if not tier then return "the tier of the core must be 1, 2 or 3" end
        give(player, Items.core(tier))
        return "T" .. tier .. " core given"
    elseif words[1] == "tissue" then
        give(player, Items.tissue())
        return "mutated tissue given"
    end
    return nil
end)

Admin.add("list", "list", function()
    local s, lines, users = State.get(), {}, knownUsers()
    for i = 1, #users do
        local p, award = s.players[users[i]], s.pendingAwards[users[i]]
        if p then
            lines[#lines + 1] = users[i] .. ": " .. p.points .. " points, " .. p.spentPoints .. " spent, tier "
                .. p.maxTierParticipated .. ", life " .. p.lifeId
        end
        if award then lines[#lines + 1] = users[i] .. ": " .. award.points .. " points pending (T" .. award.maxTier .. ")" end
    end
    for id, base in pairs(s.bases) do lines[#lines + 1] = "community " .. id .. ": " .. tostring(base.points) .. " points" end
    for i = 1, #s.pendingDrops do
        local drop = s.pendingDrops[i]
        lines[#lines + 1] = "core waiting: T" .. drop.tier .. " at " .. drop.x .. "," .. drop.y .. "," .. drop.z
    end
    return #lines > 0 and table.concat(lines, " | ") or "nothing yet"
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
    local ok, result = pcall(actions[name], player, rest)
    if not ok then
        World.log("ERROR in /pg " .. name .. ": " .. tostring(result))
        return "error: " .. tostring(result)
    end
    return result or "usage: /pg " .. usages[name]
end

Commands.register("admin", function(player, args)
    Net.send(player, "adminReply", { text = Admin.run(player, args.words) })
end, { admin = true })

return Admin
