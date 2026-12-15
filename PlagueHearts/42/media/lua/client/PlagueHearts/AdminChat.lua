-- "/ph ..." typed in the chat box goes to the mod instead of the server's own command parser.
if isServer() then return end

require "Chat/ISChat"
local PlacesWindow = require "PlagueHearts/PlacesWindow"

local original = ISChat.onCommandEntered

function ISChat:onCommandEntered()
    local text = ISChat.instance.textEntry:getText() or ""
    if text ~= "/ph" and text:sub(1, 4) ~= "/ph " then return original(self) end
    ISChat.instance:unfocus()
    ISChat.instance.textEntry:setText("")
    doKeyPress(false) -- so that Enter does nothing else...
    ISChat.instance.timerTextEntry = 20 -- ...until ISChat.ontick turns the keys back on
    local words = {}
    for word in text:sub(5):gmatch("%S+") do words[#words + 1] = word end
    sendClientCommand(getPlayer(), "PlagueHearts", "admin", { words = words })
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "PlagueHearts" then return end
    if command == "adminReply" then
        print("[PlagueHearts] " .. tostring(args.text))
        if args.rows then PlacesWindow.show(args.rows) else getPlayer():addLineChatElement(tostring(args.text)) end
    elseif command == "teleport" then
        PlacesWindow.teleport(args.x, args.y, args.z)
    end
end)
