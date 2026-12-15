-- What the cure takes. Shared: the client greys out the option with this, the server decides with it.
-- Not a craftRecipe script: those cannot read the number of fragments from the sandbox nor ask for our own station.
local Config = require "PlagueHearts/Config"

local CureRecipe = { CURE = "PlagueHearts.CureInjection", FRAGMENT = "PlagueHearts.BioFragment", SYRINGE = "PlagueHearts.Syringe" }

-- Any one of these.
CureRecipe.MEDICAL = { "Base.AlcoholWipes", "Base.AlcoholedCottonBalls", "Base.AlcoholBandage", "Base.AlcoholRippedSheets", "Base.Antibiotics" }

-- List of {item, count} to spend, or nil plus what is missing: "fragments", "syringe" or "medical".
function CureRecipe.plan(inventory)
    local fragments = Config.get().cureFragments
    if inventory:getCountTypeRecurse(CureRecipe.FRAGMENT) < fragments then return nil, "fragments" end
    if inventory:getCountTypeRecurse(CureRecipe.SYRINGE) < 1 then return nil, "syringe" end
    for i = 1, #CureRecipe.MEDICAL do
        if inventory:getCountTypeRecurse(CureRecipe.MEDICAL[i]) > 0 then
            return { { item = CureRecipe.FRAGMENT, count = fragments }, { item = CureRecipe.SYRINGE, count = 1 }, { item = CureRecipe.MEDICAL[i], count = 1 } }
        end
    end
    return nil, "medical"
end

return CureRecipe
