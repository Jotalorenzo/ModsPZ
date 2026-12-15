-- "Sentir la plaga": draws on the player's own map the marks the server sends once per game day. The game saves them with the
-- rest of his symbols, and he can delete them. The positions come already blurred: the client never knows the exact ones.
if isServer() then return end

local Net = require "PlagueGenetics/Net"
local Notifications = require "PlagueGenetics/Notifications"

local SYMBOL, SCALE = "Question", 0.666 -- ISMap.SCALE

local symbols = nil
-- A map widget that is never shown: the real one may not have been opened yet. Both share the symbols.
local function symbolsAPI()
    if not symbols then
        local map = UIWorldMap.new({}):getAPIv3()
        map:setMapItem(MapItem.getSingleton())
        symbols = map:getSymbolsAPIv2()
    end
    return symbols
end

-- Returns false if it was already there (the same heart on another day has the same mark).
local function mark(x, y)
    local api = symbolsAPI()
    for i = 0, api:getSymbolCount() - 1 do
        local s = api:getSymbolByIndex(i)
        if math.abs(s:getWorldX() - x) < 1 and math.abs(s:getWorldY() - y) < 1 then return false end
    end
    local symbol = api:addTexture(SYMBOL, x, y)
    symbol:setRGBA(0.55, 0.15, 0.55, 1)
    symbol:setAnchor(0.5, 0.5)
    symbol:setScale(SCALE)
    return true
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Net.MODULE or command ~= "plagueSense" then return end
    local new = 0
    for _, m in ipairs(args.marks or {}) do if mark(m.x, m.y) then new = new + 1 end end
    if new > 0 then Notifications.show("sense", { count = new }) end
end)
