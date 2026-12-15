-- Creates the mod's objects. The caller puts them in the world or in an inventory.
if isClient() then return end

local Config = require "PlagueGenetics/Config"

local LabItems = require "PlagueGenetics/LabItems"

local Items = { CORE = "PlagueGenetics.HeartCore", TISSUE = "PlagueGenetics.MutatedTissue", SAMPLE = "PlagueGenetics.GeneticSample" }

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

-- The genetic sample of that legacy. owner and value are only for its tooltip, which the client writes (client/PlagueGenetics/Samples.lua).
function Items.sample(id, legacy)
    local item = create(Items.SAMPLE)
    local md = item:getModData()
    md.pg_legacy, md.pg_serial, md.pg_owner, md.pg_value = id, legacy.serial, legacy.owner, legacy.value
    return item
end

function Items.injection(mutId) return create(LabItems.injection(mutId)) end

-- Out of its container, here and in the clients.
function Items.take(item)
    local container = item:getContainer()
    container:Remove(item)
    sendRemoveItemFromContainer(container, item)
end

function Items.give(container, item)
    container:AddItem(item)
    sendAddItemToContainer(container, item)
end

return Items
