-- Reads the recipes and the items of the game (and of the other mods) into a core/RecipeGraph, once, when the server starts.
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local RecipeGraph = require "PlagueGenetics/core/RecipeGraph"
local World = require "PlagueGenetics/World"

local Conversions = {}

local graph = RecipeGraph.new() -- empty: no refund for anybody

-- Code of vanilla recipes (OnCreate) that only touches the objects their script already names: uses, colour, condition, name...
-- Read in 42.22.2. Any other code may hand over anything: its result is unknown.
local KNOWN_CODE = {}
for _, name in ipairs { "makeCoffee", "refillBlowTorch", "refillLighter", "refillLighterGasoline", "refillHurricaneLantern", "setEcruColor",
    "torchBatteryInsert", "inheritColorFromMaterial", "inheritFoodNameBowl", "inheritFoodDisplayName", "makeJar", "name_muffins",
    "createLogStack", "fixFishingRope", "makeOmelette", "radioCraft", "makeMilkFromPowder", "purifyWater", "carveSpear", "fireHardenSpear",
    "dismantleSpear", "dismantleFishingNet", "assignRagFilterLife", "minorCondition", "sharpenBlade", "sharpenBladeGrindstone", "genericFixing",
    "genericBetterFixing", "genericEvenBetterFixing", "cutChicken", "slightlyMoreDurable", "smeltIronOrSteelSmall", "smeltIronOrSteelMedium",
    "smeltIronOrSteelMediumPlus", "smeltIronOrSteelLarge", "smeltIronOrSteelIngot", "sewHideJacket", "copyKey", "placeInBox",
    "placeItemTypeInBox", "addGasFilter", "addOxygenTank" } do KNOWN_CODE["recipecodeoncreate." .. name:lower()] = true end
local GIVES = { oncreate = true, onstart = true, onupdate = true, onfailed = true }

-- The kinds of code of a recipe are a Java enum that Lua does not see, so its script is read.
local function hasUnknownCode(recipe)
    local bodies = recipe:getLoadedScriptBodies()
    for i = 0, bodies:size() - 1 do
        for moment, code in bodies:get(i):lower():gmatch("(on%a+)%s*=%s*([%w_%.]+)") do
            if GIVES[moment] and not (moment == "oncreate" and KNOWN_CODE[code]) then return true end
        end
    end
    return false
end

local function addNames(list, scripts, names)
    for i = 0, scripts:size() - 1 do
        local script = scripts:get(i)
        names[script] = names[script] or script:getFullName()
        list[#list + 1] = names[script]
    end
end

local function readRecipe(recipe, names)
    local r, inputs, outputs = { consumes = {}, makes = {}, unknown = hasUnknownCode(recipe) }, recipe:getInputs(), recipe:getOutputs()
    for i = 0, inputs:size() - 1 do
        local input = inputs:get(i)
        if input:hasCreateToItem() then r.unknown = true end
        if not input:isKeep() then
            if input:isAcceptsAnyItem() then
                r.any = r.any or not input:hasConsumeFromItem() -- if it has, it only takes the fluid out of any container
            else
                addNames(r.consumes, input:getPossibleInputItems(), names)
                r.conversion = r.conversion or input:inheritCondition() or input:inheritHeadCondition() or input:inheritSharpness()
                    or input:inheritUses()
            end
        end
    end
    for i = 0, outputs:size() - 1 do
        local output = outputs:get(i)
        local results = output:getPossibleResultItems() -- containsItem says yes to everything
        if output:hasCreateToItem() or not results or results:size() == 0 then r.unknown = true else addNames(r.makes, results, names) end
    end
    return r
end

local SCRIPT_GETTERS = { "getReplaceOnUse", "getReplaceOnDeplete", "getReplaceOnExtinguish", "getReplaceTypes", "getReplaceWhenUnequip",
    "getWithDrainable", "getWithoutDrainable", "getItemAfterCleaning" }
-- These are in the script too, but only an object lets Lua read them.
local ITEM_GETTERS = { "getItemWhenDry", "getMilkReplaceItem", "getReplaceOnUseOn", "getReplaceOnRotten" }
local WITH_ITEM_GETTERS = { ["base:normal"] = true, ["base:food"] = true, ["base:drainable"] = true }

local function readItem(script)
    local becomes, kind, module = {}, script:getItemType():toString(), script:getModuleName()
    -- value: "Rag", "Base.Rag" or several of them with other words. A name that is no item leads nowhere and does no harm.
    local function add(value)
        for name in tostring(value or ""):gmatch("[%w_%.%-]+") do
            becomes[#becomes + 1] = name:find(".", 1, true) and name or module .. "." .. name
        end
    end
    for _, getter in ipairs(SCRIPT_GETTERS) do add(script[getter](script)) end
    if WITH_ITEM_GETTERS[kind] then
        local item = instanceItem(script:getFullName())
        for _, getter in ipairs(ITEM_GETTERS) do if item[getter] then add(item[getter](item)) end end
        local cooked = item.getReplaceOnCooked and item:getReplaceOnCooked()
        for i = 0, (cooked and cooked:size() or 0) - 1 do add(cooked:get(i)) end
    end
    -- OnBreak is a function that hands over pieces; furniture can be taken apart in the world.
    return becomes, script:getOnBreak() ~= nil or kind == "base:moveable"
end

-- Building and then taking apart with the furniture tool gives what the game has written for the kind of material, not what was
-- spent. Getting back the very same pieces is no gain, so only the former counts: all the buildings are one recipe that takes
-- what any of them takes and may give what any of them gives.
local function addBuildings(new, manager, names)
    local built, recipes = { consumes = {}, makes = {} }, manager:getAllBuildableRecipes()
    for i = 0, recipes:size() - 1 do
        local consumes = readRecipe(recipes:get(i), names).consumes
        for k = 1, #consumes do built.consumes[#built.consumes + 1] = consumes[k] end
    end
    for _, definition in pairs(ISMoveableDefinitions:getInstance().scrapDefinitions) do
        for _, list in ipairs { definition.returnItems or {}, definition.returnItemsStatic or {} } do
            for _, piece in ipairs(list) do built.makes[#built.makes + 1] = piece.returnItem end
        end
        built.makes[#built.makes + 1] = definition.unusableItem
    end
    new:addRecipe("built and taken apart", built)
end

-- If anything cannot be read there are no refunds, instead of refunds that multiply objects.
Conversions.build = World.guard("reading the recipes, there will be no materials back", function()
    graph = RecipeGraph.new()
    local new, names, manager = RecipeGraph.new(), {}, ScriptManager.instance
    local recipes, items, evolved = manager:getAllCraftRecipes(), manager:getAllItems(), manager:getAllEvolvedRecipesList()
    for i = 0, recipes:size() - 1 do new:addRecipe(recipes:get(i):getName(), readRecipe(recipes:get(i), names)) end
    for i = 0, items:size() - 1 do
        local script = items:get(i)
        local ok, becomes, unknown = pcall(readItem, script)
        new:addItem(script:getFullName(), ok and becomes or {}, not ok or unknown)
    end
    for i = 0, evolved:size() - 1 do
        local r = evolved:get(i) -- soups, pies...: they end up as the empty pot
        new:addRecipe("evolved " .. i, { consumes = { r:getBaseItem() }, makes = { r:getFullResultItem() } })
    end
    for i, trap in ipairs(Traps or {}) do -- TrapDefinition.lua of the game: what is left on the ground when one breaks
        local pieces = type(trap.destroyItem) == "table" and trap.destroyItem or { trap.destroyItem }
        new:addRecipe("broken trap " .. i, { consumes = { trap.type }, makes = pieces })
    end
    addBuildings(new, manager, names)
    graph = new
end)

function Conversions.graph() return graph end

Init.onReady(Conversions.build)

return Conversions
