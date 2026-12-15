-- Draws the mark of a field note on the player's own world map, which the game saves with the player's symbols.
if isServer() then return end

local ClientState = require "PlagueHearts/ClientState"
local ZoneFX = require "PlagueHearts/ZoneFX"

local SYMBOL, SCALE = "Skull", 0.666 -- ISMap.SCALE

local symbols = nil
-- A map widget of our own that is never shown: the real one may not have been opened yet. Both share the same symbols.
local function symbolsAPI()
    if not symbols then
        local map = UIWorldMap.new({}):getAPIv3()
        map:setMapItem(MapItem.getSingleton())
        symbols = map:getSymbolsAPIv2()
    end
    return symbols
end

local function mark(x, y)
    local api = symbolsAPI()
    for i = 0, api:getSymbolCount() - 1 do
        local s = api:getSymbolByIndex(i)
        if math.abs(s:getWorldX() - x) < 1 and math.abs(s:getWorldY() - y) < 1 then return end
    end
    local symbol = api:addTexture(SYMBOL, x, y)
    symbol:setRGBA(0.35, 0.55, 0.1, 1)
    symbol:setAnchor(0.5, 0.5)
    symbol:setScale(SCALE)
end

ClientState.on("clue", function(args)
    if args.cleared then ZoneFX.notice("IGUI_PH_ClueCleared"); return end
    mark(args.x, args.y)
    ZoneFX.notice("IGUI_PH_ClueMarked", args.tier)
end)
