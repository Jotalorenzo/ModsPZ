-- Right-click options added by the mod. They only queue timed actions; the server decides.
if isServer() then return end

require "TimedActions/ISPlagueAttackHeart"
require "TimedActions/ISPlagueDecontaminate"
require "TimedActions/ISPlagueInject"
require "TimedActions/ISPlagueReadNote"
require "TimedActions/ISPlagueSealSuit"
require "TimedActions/ISPlagueSynthesize"
local ClientState = require "PlagueHearts/ClientState"

local Config = require "PlagueHearts/Config"
local CureRecipe = require "PlagueHearts/CureRecipe"

local ContextMenu = {}

local function decontaminate(player, sink)
    if luautils.walkAdjObject(player, sink, true, true) then ISTimedActionQueue.add(ISPlagueDecontaminate:new(player, sink)) end
end

local function attack(player, object)
    if luautils.walkAdj(player, object:getSquare(), true) then ISTimedActionQueue.add(ISPlagueAttackHeart:new(player, object)) end
end

local function firstObject(objects, matches)
    for i = 1, #objects do
        if matches(objects[i]) then return objects[i] end
    end
    return nil
end

local function named(name) return function(object) return object.getName and object:getName() == name end end

local function hasWater(object)
    return object.hasWater and object:hasWater() and object:getFluidAmount() >= ISPlagueDecontaminate.WATER
end

local function heartOption(player, context, heart)
    local option = context:addOption(getText("IGUI_PH_AttackHeart"), player, attack, heart)
    local weapon = player:getPrimaryHandItem()
    if not weapon or not instanceof(weapon, "HandWeapon") or weapon:isBroken() then option.notAvailable = true end
end

local function synthesize(player, station)
    if not station or luautils.walkAdj(player, station:getSquare(), true) then ISTimedActionQueue.add(ISPlagueSynthesize:new(player, station)) end
end

local function synthesizeOption(player, context, station)
    local option = context:addOption(getText("IGUI_PH_Synthesize"), player, synthesize, station)
    local plan, missing = CureRecipe.plan(player:getInventory())
    local tooltip = ISToolTip:new()
    tooltip:initialise()
    tooltip.description = getText("IGUI_PH_CureNeeds", Config.get().cureFragments)
    if not plan then
        option.notAvailable = true
        tooltip.description = tooltip.description .. " <LINE> " .. getText("IGUI_PH_CureMissing_" .. missing)
    end
    option.toolTip = tooltip
end

local function inject(player, target)
    if target == player or luautils.walkAdj(player, target:getCurrentSquare(), true) then ISTimedActionQueue.add(ISPlagueInject:new(player, target)) end
end

-- Living players on or next to the clicked square.
local function playersAround(square, except)
    local list = {}
    for x = square:getX() - 1, square:getX() + 1 do
        for y = square:getY() - 1, square:getY() + 1 do
            local sq = getCell():getGridSquare(x, y, square:getZ())
            local moving = sq and sq:getMovingObjects()
            for i = 0, (moving and moving:size() or 0) - 1 do
                local o = moving:get(i)
                if instanceof(o, "IsoPlayer") and o ~= except and not o:isDead() then list[#list + 1] = o end
            end
        end
    end
    return list
end

local function injectOptions(player, context, square)
    if player:getInventory():getCountTypeRecurse(CureRecipe.CURE) == 0 then return end
    context:addOption(getText("IGUI_PH_InjectSelf"), player, inject, player)
    local others = playersAround(square, player)
    for i = 1, #others do context:addOption(getText("IGUI_PH_InjectOther", others[i]:getDisplayName()), player, inject, others[i]) end
end

function ContextMenu.fill(playerNum, context, objects, test)
    if test then return end
    local player = getSpecificPlayer(playerNum)
    local heart = firstObject(objects, named("PlagueHeart"))
    if heart then heartOption(player, context, heart) end
    local station = firstObject(objects, named("PlagueLab"))
    if station then synthesizeOption(player, context, station) end
    if objects[1] and objects[1].getSquare then injectOptions(player, context, objects[1]:getSquare()) end
    local sink = ClientState.contam > 0 and firstObject(objects, hasWater)
    if sink then context:addOption(getText("IGUI_PH_Decontaminate"), player, decontaminate, sink) end
end

-- The item may be in a bag or on a shelf.
local function take(player, item) ISInventoryPaneContextMenu.transferIfNeeded(player, item) end

local function readNote(player, item) take(player, item); ISTimedActionQueue.add(ISPlagueReadNote:new(player, item)) end

local function injectItem(player, item) take(player, item); ISTimedActionQueue.add(ISPlagueInject:new(player, player)) end

local function seal(player, item) take(player, item); ISTimedActionQueue.add(ISPlagueSealSuit:new(player, item)) end

local function sealOption(player, context, item)
    local option = context:addOption(getText("IGUI_PH_SealSuit"), player, seal, item)
    if player:getInventory():getCountTypeRecurse(ISPlagueSealSuit.TAPE) == 0 then option.notAvailable = true end
end

-- Right click on the items themselves.
function ContextMenu.fillInventory(playerNum, context, items)
    local player = getSpecificPlayer(playerNum)
    for i = 1, #items do
        local item = items[i].items and items[i].items[1] or items[i] -- stacks come as {items = {...}}
        local type = item.getFullType and item:getFullType()
        if type == CureRecipe.CURE then
            context:addOption(getText("IGUI_PH_InjectSelf"), player, injectItem, item)
            return
        elseif type == "PlagueHearts.FieldNote" then
            context:addOption(getText("IGUI_PH_ReadNote"), player, readNote, item)
            return
        elseif type == CureRecipe.FRAGMENT and not Config.get().cureNeedsStation then
            synthesizeOption(player, context, nil)
            return
        elseif instanceof(item, "Clothing") and (item:getModData().ph_breached or (item:getHolesNumber() > 0 and item:hasTag(ItemTag.HAZMAT_SUIT))) then
            sealOption(player, context, item)
            return
        end
    end
end

Events.OnFillInventoryObjectContextMenu.Add(ContextMenu.fillInventory)
Events.OnFillWorldObjectContextMenu.Add(ContextMenu.fill)

return ContextMenu
