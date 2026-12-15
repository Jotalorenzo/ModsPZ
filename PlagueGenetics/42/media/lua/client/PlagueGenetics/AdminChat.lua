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

local TITLES = { players = true, bases = true, drops = true, samples = true }

-- rows: see Admin.add. One per line, in a window of the game.
local function show(rows)
    local lines = {}
    for i = 1, #rows do
        local row = rows[i]
        local text = getText("IGUI_PG_list_" .. row[1], row[2], row[3], row[4], row[5])
        if TITLES[row[1]] then text = (i > 1 and " <LINE> " or "") .. " <RGB:1,0.75,0.3> " .. text .. " <RGB:1,1,1> " end
        lines[i] = text
    end
    local core, width, height = getCore(), 620, 200 -- it grows with its text
    local window = ISModalRichText:new((core:getScreenWidth() - width) / 2, (core:getScreenHeight() - height) / 2, width, height,
        table.concat(lines, " <LINE> "), false)
    window:initialise()
    window:addToUIManager()
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Net.MODULE or command ~= "adminReply" then return end
    print("[PlagueGenetics] " .. tostring(args.text))
    if args.rows then show(args.rows) else getPlayer():addLineChatElement(tostring(args.text)) end
end)
