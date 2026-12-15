-- Whether the furniture of a base can be built on a square, as the player's own game knows it: it paints the cursor red elsewhere.
-- The server asks itself again (Fixtures.lua, which also has the functions of single player).
if not isClient() then return end

local ClientState = require "PlagueGenetics/ClientState"
local FixtureObject = require "PlagueGenetics/FixtureObject"

PlagueGeneticsFixtures = {} -- the name written in scripts/PlagueGenetics_entities.txt

for kind, fixture in pairs(FixtureObject.KINDS) do
    PlagueGeneticsFixtures[fixture.name .. "_OnIsValid"] = function(params)
        local base, safehouse = ClientState.base(), SafeHouse.getSafeHouse(params.square)
        return base ~= nil and safehouse ~= nil and safehouse:containsLocation(base.table.x, base.table.y)
            and not base[kind] and FixtureObject.unlocked(kind, base.upgrades)
    end
end
