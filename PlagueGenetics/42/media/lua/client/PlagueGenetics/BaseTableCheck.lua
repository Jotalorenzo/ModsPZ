-- Whether the table of the base can be built on a square, as the player's own game knows it: it paints the cursor red elsewhere.
-- The server asks itself again (BaseTable.lua, which also has the function of single player).
if not isClient() then return end

local ClientState = require "PlagueGenetics/ClientState"

PlagueGeneticsTable = {} -- the name written in scripts/PlagueGenetics_entities.txt

function PlagueGeneticsTable.OnIsValid(params)
    local square, username = params.square, getPlayer():getUsername()
    local safehouse = SafeHouse.getSafeHouse(square)
    if not safehouse or not (safehouse:getOwner() == username or safehouse:getPlayers():contains(username)) then return false end
    local base = ClientState.base()
    return not (base and safehouse:containsLocation(base.table.x, base.table.y)) -- one in each safehouse
end
