-- "/pg ..." typed in the chat box goes to the mod instead of the server's own command parser.
-- PlagueHearts does the same for "/ph": each one hands over to whatever was there before, so the load order does not matter.
if isServer() then return end

require "Chat/ISChat"
local Net = require "PlagueGenetics/Net"

local original = ISChat.onCommandEntered

function ISChat:onCommandEntered()
    local text = ISChat.instance.textEntry:getText() or ""
    if text ~= "/pg" and text:sub(1, 4) ~= "/pg " then return original(self) end
    ISChat.instance:unfocus()
    ISChat.instance.textEntry:setText("")
    doKeyPress(false) -- so that Enter does nothing else...
    ISChat.instance.timerTextEntry = 20 -- ...until ISChat.ontick turns the keys back on
    local words = {}
    for word in text:sub(5):gmatch("%S+") do words[#words + 1] = word end
    sendClientCommand(getPlayer(), Net.MODULE, "admin", { words = words })
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Net.MODULE or command ~= "adminReply" then return end
    print("[PlagueGenetics] " .. tostring(args.text))
    getPlayer():addLineChatElement(tostring(args.text))
end)
