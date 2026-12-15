-- What the laboratory uses and makes. Shared: the client shows it, the server decides with it.
-- The injections are not craftRecipe scripts: those cannot read the costs from the sandbox nor ask for the station.
local LabItems = {
    FRAGMENT = "PlagueHearts.BioFragment", TISSUE = "PlagueGenetics.MutatedTissue", SYRINGE = "PlagueHearts.Syringe",
    STATION = "PlagueLab", -- the name PlagueHearts gives to the object of its stations
}

function LabItems.injection(mutId) return "PlagueGenetics.Injection_" .. mutId end

-- The mutation of an injection by its full type, or nil.
function LabItems.mutationOf(fullType)
    return type(fullType) == "string" and fullType:match("^PlagueGenetics%.Injection_([%w_]+)$") or nil
end

-- What somebody carries, in bags too, as core/Mutations.missing wants it.
function LabItems.carried(inventory)
    return {
        fragments = inventory:getAllTypeRecurse(LabItems.FRAGMENT):size(),
        tissue = inventory:getAllTypeRecurse(LabItems.TISSUE):size(),
        syringe = inventory:getAllTypeRecurse(LabItems.SYRINGE):size(),
    }
end

return LabItems
