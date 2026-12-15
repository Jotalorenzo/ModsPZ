-- What the perks change in the game's own timed actions: crafting, eating and medicine.
-- These actions finish on the server (complete) in multiplayer and on the spot in single player, so their Lua is wrapped here.
if isClient() then return end

local BaseEffects = require "PlagueGenetics/BaseEffects"
local Conversions = require "PlagueGenetics/Conversions"
local Init = require "PlagueGenetics/Init"
local Net = require "PlagueGenetics/Net"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local Refund = require "PlagueGenetics/core/Refund"
local World = require "PlagueGenetics/World"

local ActionEffects = {}

local wrap = World.wrap

local function effectsOf(character)
    local username = instanceof(character, "IsoPlayer") and character:getUsername()
    return username and PlayerEffects.of(username)
end

-- ---- Materials back ----

-- Objects that carry something of their own (contents, uses, wear, text): a new one would be worth more than the one spent.
local WITH_STATE = { "Food", "DrainableComboItem", "Clothing", "InventoryContainer", "Radio", "Literature", "Key", "MapItem",
    "AlarmClock", "Moveable", "WeaponPart", "AnimalInventoryItem" }

-- It left the world for good: neither in a container nor on the ground.
local function isGone(item)
    local onGround = item:getWorldItem()
    return item:getContainer() == nil and (onGround == nil or onGround:getWorldObjectIndex() == -1)
end

-- spentWhole[item]: the recipe asks for it to disappear, without leaving what the game gives in exchange (a dirty rag...).
local function isMaterial(item, spentWhole)
    for i = 1, #WITH_STATE do if instanceof(item, WITH_STATE[i]) then return false end end
    if instanceof(item, "HandWeapon") and item:isRanged() then return false end -- planks and branches are weapons too
    if item:getFluidContainer() or item:getCondition() < item:getConditionMax() then return false end
    if item:hasSharpness() and item:getSharpness() < item:getMaxSharpness() then return false end
    if item:hasHeadCondition() and item:getHeadCondition() < item:getHeadConditionMax() then return false end
    return item:getReplaceOnUse() == nil or spentWhole[item] == true
end

-- Some material is the result itself before a change (unfired, dirty, blank...): the change is not a craft.
local function isSameObject(gone, created)
    for i = 1, #gone do
        for k = 0, created:size() - 1 do if Refund.sameObject(gone[i]:getFullType(), created:get(k):getFullType()) then return true end end
    end
    return false
end

-- What a finished craft or building really used up, as Refund.roll wants it. {} for the recipes that give nothing back.
-- recipeData: CraftRecipeData, once processDestroyAndUsedItems has run. building: what is made is placed in the world.
function ActionEffects.spent(recipeData, building)
    local recipe, used, list, seen = recipeData:getRecipe(), recipeData:getAllConsumedItems(), {}, {}
    if not recipe then return list end
    local whole, gone = {}, {}
    local function leavesNothing(items) for i = 0, items:size() - 1 do whole[items:get(i)] = true end end
    leavesNothing(recipeData:getAllDestroyInputItems())
    leavesNothing(recipeData:getAllInputItemsWithFlag("DontReplace"))
    for i = 0, used:size() - 1 do
        local item = used:get(i)
        if not seen[item] and isGone(item) then
            seen[item] = true
            gone[#gone + 1] = item
        end
    end
    local types, created = {}, recipeData:getAllCreatedItems()
    for i = 1, #gone do types[i] = gone[i]:getFullType() end
    local allowed = Refund.allows({ name = recipe:getName(), category = recipe:getCategory(), outputs = recipe:getOutputs():size(),
        spent = #gone, made = created:size(), building = building })
    -- What is built is not an object and its recipes are not in the graph: BuildRefund sees to what taking it apart gives.
    if not building then allowed = allowed and Conversions.graph():refunds(recipe:getName(), types) and not isSameObject(gone, created) end
    for i = 1, #gone do list[i] = { fullType = types[i], consumable = allowed and isMaterial(gone[i], whole) } end
    return list
end

-- Rolls for each material of a finished craft or building: the full types that come back.
function ActionEffects.roll(player, recipeData, x, y, building)
    local e = effectsOf(player)
    local chance = e and Refund.chance(e.refundChance, BaseEffects.refundChanceAt(x, y)) or 0
    if chance == 0 or not recipeData then return {} end
    return Refund.roll(ActionEffects.spent(recipeData, building), chance, World.random)
end

-- Puts them in the inventory and tells the player.
function ActionEffects.giveBack(player, back)
    local inventory = player:getInventory()
    for i = 1, #back do
        local item = inventory:AddItem(instanceItem(back[i]))
        if isServer() then sendAddItemToContainer(inventory, item) end
    end
    if #back > 0 then Net.notify(player, "refund", { items = back }) end
end

-- Both for a craft. Building is in BuildRefund.lua.
function ActionEffects.refund(player, recipeData, x, y)
    local back = ActionEffects.roll(player, recipeData, x, y)
    ActionEffects.giveBack(player, back)
    return back
end

local refund = World.guard("materials back", function(action)
    ActionEffects.refund(action.character, action.logic and action.logic:getRecipeData(), action.character:getX(), action.character:getY())
end)

-- ---- Food ----

-- Gives back (or adds) a share of the poison and the sickness that this meal brought.
local function eating(original, self, ...)
    local e = effectsOf(self.character)
    local mult = e and e.foodIllness or 1
    if e and e.foodIllnessSpoiled ~= 1 and self.item and instanceof(self.item, "Food") and self.item:isRotten() then
        mult = mult * e.foodIllnessSpoiled
    end
    if mult == 1 then return original(self, ...) end
    local stats, before = self.character:getStats(), {}
    local illness = { CharacterStat.POISON, CharacterStat.FOOD_SICKNESS }
    for i = 1, 2 do before[i] = stats:get(illness[i]) end
    local result = original(self, ...)
    for i = 1, 2 do
        local rise = stats:get(illness[i]) - before[i]
        if rise > 0 then stats:set(illness[i], math.min(illness[i]:getMaximumValue(), before[i] + rise * mult)) end
    end
    return result
end

-- ---- Medicine ----

-- What each treatment leaves on the body part, how the game sends it, and whether it adds to what was there.
local TREATMENTS = {
    { "ISApplyBandage", "getBandageLife", "setBandageLife", 0xc001966b8e },
    { "ISSplint", "getSplintFactor", "setSplintFactor", 0x430000000 },
    { "ISStitch", "getStitchTime", "setStitchTime", 0x00570188, max = 50 },
    { "ISDisinfect", "getAlcoholLevel", "setAlcoholLevel", 0x00608200, adds = true },
    { "ISPlantainCataplasm", "getPlantainFactor", "setPlantainFactor", 0x0000000800000000 },
    { "ISComfreyCataplasm", "getComfreyFactor", "setComfreyFactor", 0x0000001000000000 },
    { "ISGarlicCataplasm", "getGarlicFactor", "setGarlicFactor", 0x0000002000000000 },
}

-- The one who heals has the perk; the body part may be of somebody else.
local function treating(treatment)
    return function(original, self, ...)
        local e = effectsOf(self.character)
        if not e or e.medicalPower == 1 then return original(self, ...) end
        local part = self.bodyPart
        local base = treatment.adds and part[treatment[2]](part) or 0
        local result = original(self, ...)
        local now = part[treatment[2]](part)
        if result and self.doIt ~= false and now > base then
            part[treatment[3]](part, math.min(treatment.max or 1000, base + (now - base) * e.medicalPower))
            if isServer() then syncBodyPart(part, treatment[4]) end
        end
        return result
    end
end

-- ---- Installed once, when the files of the game are all loaded ----

Init.onReady(function()
    wrap("ISHandcraftAction", "performRecipe", function(original, self, ...)
        local result = original(self, ...)
        refund(self)
        return result
    end)
    -- The server times the action with its own getDuration; the client does the same for its bar (client/CraftSpeed.lua).
    wrap("ISHandcraftAction", "getDuration", function(original, self, ...)
        local e, time = effectsOf(self.character), original(self, ...)
        return e and time > 1 and time / e.craftSpeed or time
    end)
    wrap("ISEatFoodAction", "complete", eating)
    wrap("ISEatFoodAction", "eat", eating)
    for _, treatment in ipairs(TREATMENTS) do wrap(treatment[1], "complete", treating(treatment)) end
end)

return ActionEffects
