-- Notices over the player's head. The server sends a kind and its data; the text is made here.
if isServer() then return end

local Net = require "PlagueGenetics/Net"

local Notifications = {}

local SETTLE_MS = 3000 -- from the first tick of a character until the screen has faded in and he can read

local kinds = {}
-- fn(data) -> translated text and, if it is bad news, true as a second value (shown in red)
function Notifications.on(kind, fn) kinds[kind] = fn end

-- The text of a reason (the strings of the core modules and the server). One that this version does not know gets a general text.
-- where: "base" or "lab", when it comes from there: the same reason may be said in other words (IGUI_PG_reason_<where>_<reason>).
function Notifications.reason(reason, where)
    return where and getTextOrNull("IGUI_PG_reason_" .. where .. "_" .. tostring(reason))
        or getTextOrNull("IGUI_PG_reason_" .. tostring(reason)) or getText("IGUI_PG_reason_other")
end

local watchers = {}
-- fn(kind, data) runs with each notice, as soon as it comes.
function Notifications.watch(fn) watchers[#watchers + 1] = fn end

local waiting, seesAt = {}, nil -- {text, bad} still to be shown; when the player begins to see the world

function Notifications.show(kind, data)
    if not kinds[kind] then return end
    local text, bad = kinds[kind](data or {})
    waiting[#waiting + 1] = { text = text, bad = bad }
    for i = 1, #watchers do watchers[i](kind, data or {}) end
end

-- The game does not tick while the world loads, so the first tick is the first moment in it.
Events.OnTick.Add(function()
    if seesAt and #waiting == 0 then return end
    local now = getTimestampMs()
    seesAt = seesAt or now + SETTLE_MS
    local player = getPlayer()
    if now < seesAt or not player then return end
    for i = 1, #waiting do
        local notice = waiting[i]
        if notice.bad then HaloTextHelper.addBadText(player, notice.text) else HaloTextHelper.addGoodText(player, notice.text) end
    end
    waiting = {}
end)
Events.OnCreatePlayer.Add(function() seesAt = nil end)

-- data = {points, tier, participated, pending}. pending: earned while disconnected, maybe from several hearts.
Notifications.on("points", function(data)
    if data.pending then return getText("IGUI_PG_notify_points_pending", data.points) end
    return getText(data.participated and "IGUI_PG_notify_points" or "IGUI_PG_notify_points_half", data.points, data.tier)
end)

-- data = {reason, perkId, base, lab}: why a request was refused. Those of the personal tree are listed in core/PlayerTree.lua
-- and server/PlayerTreeServer.lua ("stale", "dead"); those of the base (base = true) in server/BaseTable.lua and those
-- of the laboratory (lab = true) in core/Mutations.lua and server/Lab.lua.
Notifications.on("rejected", function(data)
    return Notifications.reason(data.reason, data.base and "base" or data.lab and "lab" or nil), true
end)

-- data = {items = {full types}}: materials that came back after crafting.
Notifications.on("refund", function(data)
    local names = {}
    for _, fullType in ipairs(data.items) do names[#names + 1] = getItemNameFromFullType(fullType) end
    return getText("IGUI_PG_notify_refund", table.concat(names, ", "))
end)

-- data = {count}: new marks on the map (PlagueSense.lua).
Notifications.on("sense", function(data) return getText("IGUI_PG_notify_sense", data.count) end)

-- data = {count, points}: cores this player has just delivered and what they gave to the base.
Notifications.on("core_delivered", function(data) return getText("IGUI_PG_notify_core_delivered", data.count, data.points) end)

-- data = {username, upgradeId}: who bought which upgrade of the base (an id of Catalog.baseBranches).
Notifications.on("base_upgrade", function(data)
    return getText("IGUI_PG_notify_base_upgrade", data.username, getText("IGUI_PG_" .. data.upgradeId))
end)

-- data = {born, evolved, nearest, tier}: the early warning of the field lab, everything that happened since the last one.
Notifications.on("heart_alert", function(data)
    return getText("IGUI_PG_notify_heart_alert", data.born, data.evolved, data.nearest), true
end)

-- No data: the hazmat workshop repaired a garment.
Notifications.on("suit_repaired", function() return getText("IGUI_PG_notify_suit_repaired") end)

-- data = {outcome = "permanent" | "sickness", effectId}: the body rejected an injection. effectId: an id of Catalog.rejectionEffects.
Notifications.on("rejection", function(data)
    if data.outcome ~= "permanent" then return getText("IGUI_PG_notify_rejection_sickness"), true end
    return getText("IGUI_PG_notify_rejection_permanent", getText("IGUI_PG_" .. data.effectId)), true
end)

-- data = {mutId, username}: a mutation is active in this player. username: who injected him, nil if he did it himself.
Notifications.on("mutation", function(data)
    return getText(data.username and "IGUI_PG_notify_mutation_by" or "IGUI_PG_notify_mutation", getText("IGUI_PG_" .. data.mutId), data.username)
end)

-- data = {mutId, username}: this player has injected that one.
Notifications.on("injected", function(data)
    return getText("IGUI_PG_notify_injected", getText("IGUI_PG_" .. data.mutId), data.username)
end)

-- data = {points}: what the genetic sample gave.
Notifications.on("legacy_claimed", function(data) return getText("IGUI_PG_notify_legacy_claimed", data.points) end)

Events.OnServerCommand.Add(function(module, command, args)
    if module == Net.MODULE and command == "notify" then Notifications.show(args.kind, args.data) end
end)

return Notifications
