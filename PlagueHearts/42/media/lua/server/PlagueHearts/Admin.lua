-- /ph admin commands, typed in chat (client/PlagueHearts/AdminChat.lua forwards them).
if isClient() then return end

local Commands = require "PlagueHearts/Commands"
local HeartCombat = require "PlagueHearts/HeartCombat"
local LifecycleServer = require "PlagueHearts/LifecycleServer"
local State = require "PlagueHearts/State"

local Admin = {}

local actions = {}
local HELP = "/ph spawn <tier> | destroy <id> | list | contam <0-100> | evolve <id> | tp <id>"

-- fn(player, a, b) -> text [, rows]. rows: list of {key, values..., x, y, z} for client/PlagueHearts/PlacesWindow.lua,
-- which translates IGUI_PH_list_<key>; x, y, z only where there is somewhere to go.
function Admin.add(name, fn) actions[name] = fn end

-- Action that takes a heart id: fn(player, heart).
function Admin.addForHeart(name, fn)
    actions[name] = function(player, id)
        local heart = State.heart(tonumber(id))
        if not heart then return "no heart with id " .. tostring(id) end
        return fn(player, heart)
    end
end

Admin.add("spawn", function(player, tier)
    tier = tonumber(tier)
    if tier ~= 1 and tier ~= 2 and tier ~= 3 then return "tier must be 1, 2 or 3" end
    local heart = State.newHeart { x = math.floor(player:getX()), y = math.floor(player:getY()), z = math.floor(player:getZ()), tier = tier, forced = true }
    return "heart " .. heart.id .. " (T" .. tier .. ") created"
end)

Admin.add("contam", function(player, value)
    value = tonumber(value)
    if not value then return HELP end
    State.player(player:getUsername()).contam = math.max(0, math.min(100, value))
    return "contamination set to " .. value
end)

local function besideHeart(heart) return { x = heart.x + 3, y = heart.y + 3, z = heart.z } end

-- The rows of those things, the nearest to the player first. row(thing, distance) -> {key, values...}
local function addNearest(rows, player, things, row)
    local list = {}
    for _, thing in pairs(things) do
        local dx, dy = player:getX() - thing.x, player:getY() - thing.y
        list[#list + 1] = { thing = thing, distance = math.floor(math.sqrt(dx * dx + dy * dy)) }
    end
    table.sort(list, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.thing.id < b.thing.id
    end)
    for i = 1, #list do rows[#rows + 1] = row(list[i].thing, list[i].distance) end
    if #list == 0 then rows[#rows + 1] = { "none" } end
end

Admin.add("list", function(player)
    local lines, alive = {}, State.alive()
    for i = 1, #alive do
        local h = alive[i]
        lines[i] = h.id .. ": T" .. h.tier .. " " .. h.x .. "," .. h.y .. " " .. math.floor(h.hp) .. "/" .. h.maxHp .. " " .. h.status
    end
    for _, lab in pairs(State.get().labStations) do lines[#lines + 1] = "lab " .. lab.id .. ": " .. lab.x .. "," .. lab.y .. " " .. lab.status end
    local rows = { { "labs" } }
    addNearest(rows, player, State.get().labStations, function(lab, distance) return { "lab", distance, lab.x, lab.y, x = lab.x, y = lab.y, z = lab.z } end)
    rows[#rows + 1] = { "hearts" }
    addNearest(rows, player, alive, function(h, distance)
        local to = besideHeart(h)
        return { "heart", h.id, h.tier, distance, math.ceil(100 * h.hp / h.maxHp), x = to.x, y = to.y, z = to.z }
    end)
    return #lines > 0 and table.concat(lines, " | ") or "no hearts", rows
end)

Admin.addForHeart("destroy", function(player, heart)
    return HeartCombat.destroy(heart, player) and "heart " .. heart.id .. " destroyed" or "already destroyed"
end)

Admin.addForHeart("evolve", function(_, heart) return LifecycleServer.force(heart) end)

Admin.addForHeart("tp", function(player, heart)
    Commands.reply(player, "teleport", besideHeart(heart))
    return "teleporting to heart " .. heart.id
end)

function Admin.run(player, words)
    local action = actions[tostring(words[1])]
    if not action then return HELP end
    local ok, result, rows = pcall(action, player, words[2], words[3])
    if not ok then return "error: " .. tostring(result) end
    return result or "error: " .. tostring(result), rows
end

Commands.register("admin", function(player, args)
    local text, rows = Admin.run(player, args.words or {})
    Commands.reply(player, "adminReply", { text = text, rows = rows })
end, true)

return Admin
