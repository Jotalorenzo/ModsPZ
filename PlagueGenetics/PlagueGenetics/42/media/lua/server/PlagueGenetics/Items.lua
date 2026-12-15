-- Creates the mod's objects. The caller puts them in the world or in an inventory.
if isClient() then return end

local Config = require "PlagueGenetics/Config"

local Items = { CORE = "PlagueGenetics.HeartCore", TISSUE = "PlagueGenetics.MutatedTissue" }

local function create(fullType)
    local item = instanceItem(fullType)
    if not item then error("the game cannot create " .. fullType) end
    return item
end

-- Everything is set before the object reaches the world: the game sends and saves it whole.
function Items.core(tier)
    local item, weight = create(Items.CORE), Config.get().coreWeight
    item:getModData().pg_tier = tier
    item:setTooltip("Tooltip_PG_HeartCore_T" .. tier) -- a key, kept in the ModData; each client translates it
    if item:getActualWeight() ~= weight then
        item:setActualWeight(weight)
        item:setCustomWeight(true) -- without this the weight is neither saved nor sent
    end
    return item
end

function Items.tissue() return create(Items.TISSUE) end

return Items
