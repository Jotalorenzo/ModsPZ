-- What can be made out of what, to tell which crafts may give materials back without making objects out of nothing (pure).
-- A craft may, only if none of its materials can be reached from its results through any chain of recipes and of changes the
-- game makes by itself. It errs on the side of no refund: the other ingredients of each step are taken for granted, and a
-- result that cannot be known could be anything.
local RecipeGraph = {}
RecipeGraph.__index = RecipeGraph

function RecipeGraph.new()
    -- uses[type]: recipes that consume it. becomes[type]: types it turns into. unknown[type]: turns into who knows what.
    return setmetatable({ recipes = {}, uses = {}, becomes = {}, unknown = {}, takeAnything = {}, verdicts = {} }, RecipeGraph)
end

-- recipe: {consumes = {types}, makes = {types}}, every alternative included, without what is kept. Optional:
--   unknown: its results cannot be known      any: it consumes any object at all
--   conversion: the result is the object it consumed, changed. Others may go through it, but it gives nothing back.
-- Two recipes with the same name are treated as one with everything of both.
function RecipeGraph:addRecipe(name, recipe)
    local r = self.recipes[name]
    if not r then
        r = { name = name, consumes = {}, makes = {} }
        self.recipes[name] = r
    end
    for _, t in ipairs(recipe.consumes) do
        r.consumes[#r.consumes + 1] = t
        self.uses[t] = self.uses[t] or {}
        table.insert(self.uses[t], r)
    end
    for _, t in ipairs(recipe.makes) do r.makes[#r.makes + 1] = t end
    r.unknown = r.unknown or recipe.unknown or false
    r.conversion = r.conversion or recipe.conversion or false
    if recipe.any then self.takeAnything[#self.takeAnything + 1] = r end
    self.verdicts = {}
end

-- becomes: types the game turns it into (used up, cooked, dried, cleaned...). unknown: it may turn into something not known.
function RecipeGraph:addItem(fullType, becomes, unknown)
    self.becomes[fullType], self.unknown[fullType] = becomes, unknown or nil
    self.verdicts = {}
end

-- Set of everything that can come out of the results of recipe r, or nil if that cannot be known.
local function reachable(graph, r)
    local seen, done, stack = {}, {}, {}
    local function add(types)
        for i = 1, #types do
            local t = types[i]
            if not seen[t] then
                seen[t] = true
                stack[#stack + 1] = t
            end
        end
    end
    local function follow(recipes)
        for i = 1, #recipes do
            local other = recipes[i]
            if other.unknown then return false end
            if not done[other] then
                done[other] = true
                add(other.makes)
            end
        end
        return true
    end
    if r.unknown or #r.makes == 0 then return nil end
    add(r.makes)
    if not follow(graph.takeAnything) then return nil end
    while #stack > 0 do
        local t = table.remove(stack)
        if graph.unknown[t] or not follow(graph.uses[t] or {}) then return nil end
        add(graph.becomes[t] or {})
    end
    return seen
end

-- Whether that recipe may give its materials back. spent: list of types really used up this time (optional).
-- Worked out the first time it is asked for each recipe.
function RecipeGraph:refunds(name, spent)
    local r = self.recipes[name]
    if not r or r.conversion then return false end
    if self.verdicts[name] == nil then
        local seen = reachable(self, r)
        for _, t in ipairs(r.consumes) do if seen and seen[t] then seen = nil end end
        self.verdicts[name] = seen or false
    end
    local seen = self.verdicts[name]
    if not seen then return false end
    for _, t in ipairs(spent or {}) do if seen[t] then return false end end
    return true
end

return RecipeGraph
