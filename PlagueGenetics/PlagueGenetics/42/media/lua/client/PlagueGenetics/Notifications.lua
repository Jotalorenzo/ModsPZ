-- Notices of the server on the player's screen. The server sends a kind and its data; the text is made here.
if isServer() then return end

local Net = require "PlagueGenetics/Net"

local Notifications = {}

local kinds = {}
-- fn(data) -> translated text
function Notifications.on(kind, fn) kinds[kind] = fn end

function Notifications.show(text)
    local player = getPlayer()
    if player then HaloTextHelper.addGoodText(player, text) end
end

-- data = {points, tier, participated, pending}. pending: earned while disconnected, maybe from several hearts.
Notifications.on("points", function(data)
    if data.pending then return getText("IGUI_PG_notify_points_pending", data.points) end
    return getText(data.participated and "IGUI_PG_notify_points" or "IGUI_PG_notify_points_half", data.points, data.tier)
end)

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Net.MODULE or command ~= "notify" or not kinds[args.kind] then return end
    Notifications.show(kinds[args.kind](args.data or {}))
end)
-- Tells the server that this player can now be paid what is pending and told about it.
Events.OnCreatePlayer.Add(function(_, player) sendClientCommand(player, Net.MODULE, "requestSync", {}) end)

return Notifications
