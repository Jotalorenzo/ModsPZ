-- Materials that come back after crafting or building (design §6.3). Pure.
local Refund = {}

-- Nothing of either plague mod ever comes back: fragments, tissue, cores, syringes, injections... whatever is added later too.
local function ofThePlague(fullType)
    return fullType:find("^PlagueHearts%.") ~= nil or fullType:find("^PlagueGenetics%.") ~= nil
end

-- ingredients: list of {fullType, consumable}, one per object used; consumable = it was really used up.
-- chance: 0 to 1, rolled apart for each one. rng() -> [0, 1). excluded: {[fullType] = true} (optional).
-- Returns the list of full types to give back.
function Refund.roll(ingredients, chance, rng, excluded)
    local back = {}
    if chance <= 0 then return back end
    for _, ingredient in ipairs(ingredients) do
        local fullType = ingredient.fullType
        if ingredient.consumable and not ofThePlague(fullType) and not (excluded and excluded[fullType]) and rng() < chance then
            back[#back + 1] = fullType
        end
    end
    return back
end

local NO_CATEGORY = {
    Packing = true, -- boxes of nails, ammunition, seeds: packing and unpacking would multiply what is inside
    Repair = true,  -- nothing is made
}
local NO_NAME = { "^dismantle", "^disassemble", "^reclaim", "^unpack", "^get", "^open" } -- taking apart, opening

-- Whether that recipe may give materials back at all.
-- recipe: {name, category, outputs = lines of results, spent = objects used up, made = objects created,
--   building = true when what is made is placed in the world}
--   no results written: opening, repairing, refilling, changing a battery, recipes whose result is decided by code
--   one object into several: sawing, slicing, cutting up, taking apart
-- The caller also leaves out fluids, food, anything with uses or wear, and what core/RecipeGraph says can be turned back.
function Refund.allows(recipe)
    if NO_CATEGORY[recipe.category] then return false end
    local name = recipe.name:gsub("^.*%.", ""):lower()
    for _, pattern in ipairs(NO_NAME) do if name:find(pattern) then return false end end
    if recipe.made == 0 then return recipe.building == true end
    return recipe.outputs > 0 and not (recipe.spent == 1 and recipe.made > 1)
end

-- Whether two types are versions of one object (ClayBrickUnfired and ClayBrick, a clean rag and a dirty one): turning one into
-- the other is not making anything. They are if they share at least half of the longer name.
function Refund.sameObject(a, b)
    a, b = a:gsub("^.*%.", ""):lower(), b:gsub("^.*%.", ""):lower()
    if #a < #b then a, b = b, a end
    local needed = math.ceil(#a / 2)
    for from = 1, #b - needed + 1 do
        if a:find(b:sub(from, from + needed - 1), 1, true) then return true end
    end
    return false
end

-- Perk and workshop do not add up: the highest one.
function Refund.chance(playerChance, baseChance)
    return math.min(1, math.max(0, playerChance or 0, baseChance or 0))
end

return Refund
