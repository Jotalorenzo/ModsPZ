-- Options of this mod in the right-click menu. They only walk there and ask; the server decides.
if isServer() then return end

require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/ISPlagueGeneticsInject"
local BaseTableUI = require "PlagueGenetics/BaseTableUI"
local Catalog = require "PlagueGenetics/Catalog"
local ClientState = require "PlagueGenetics/ClientState"
local Config = require "PlagueGenetics/Config"
local LabItems = require "PlagueGenetics/LabItems"
local LabUI = require "PlagueGenetics/LabUI"
local Mutations = require "PlagueGenetics/core/Mutations"
local Net = require "PlagueGenetics/Net"
local Notifications = require "PlagueGenetics/Notifications"
local Samples = require "PlagueGenetics/Samples"
local TableObject = require "PlagueGenetics/TableObject"

-- ---- The windows of the table of the base and of the laboratory ----

-- Only of this client (it has no complete()): it waits for the walk to end and opens the window of what is on the square.
-- find(square) -> the object or nil. open(square).
local OpenWindow = ISBaseTimedAction:derive("PlagueGeneticsOpenWindow")

function OpenWindow:new(character, square, find, open)
    local action = { character = character, square = square, find = find, open = open, maxTime = 1, stopOnWalk = true, stopOnRun = true }
    setmetatable(action, self)
    self.__index = self
    return action
end

function OpenWindow:isValid() return self.find(self.square) ~= nil end

function OpenWindow:perform()
    self.open(self.square)
    ISBaseTimedAction.perform(self) -- the next one of the queue
end

local function walkAndOpen(player, square, find, open)
    if luautils.walkAdj(player, square, true) then ISTimedActionQueue.add(OpenWindow:new(player, square, find, open)) end
end

local function openBase(player, square)
    walkAndOpen(player, square, TableObject.on, function(at) BaseTableUI.open(at:getX(), at:getY(), at:getZ()) end)
end

local function openLab(player, square) walkAndOpen(player, square, LabUI.stationOn, LabUI.open) end

-- The square of the first of the clicked objects where find(square) has something, or nil.
local function squareWith(objects, find)
    for _, object in ipairs(objects) do
        local square = object:getSquare()
        if square and find(square) then return square end
    end
    return nil
end

-- ---- The injections ----

local function inject(player, target, mutId)
    local state = ClientState.get()
    if not state then return ClientState.request() end
    if target ~= player and not luautils.walkAdj(player, target:getCurrentSquare(), true) then return end
    ISTimedActionQueue.add(ISPlagueGeneticsInject:new(player, target, mutId, state.lifeId))
end

local function nameOf(mutId) return getText("IGUI_PG_" .. mutId) end

-- The other living players on or next to the clicked square.
local function playersAround(square, except)
    local list = {}
    for x = square:getX() - 1, square:getX() + 1 do
        for y = square:getY() - 1, square:getY() + 1 do
            local at = getCell():getGridSquare(x, y, square:getZ())
            local moving = at and at:getMovingObjects()
            for i = 0, (moving and moving:size() or 0) - 1 do
                local object = moving:get(i)
                if instanceof(object, "IsoPlayer") and object ~= except and not object:isDead() then list[#list + 1] = object end
            end
        end
    end
    return list
end

local function injectOthers(player, context, square)
    local others = nil
    for _, mutation in ipairs(Catalog.mutations) do
        if player:getInventory():getAllTypeRecurse(LabItems.injection(mutation.id)):size() > 0 then
            others = others or playersAround(square, player)
            for i = 1, #others do
                local text = getText("IGUI_PG_inject_other", others[i]:getDisplayName(), nameOf(mutation.id))
                context:addOption(text, player, inject, others[i], mutation.id)
            end
        end
    end
end

-- That player if he is the first one of this game and alive: the windows and the state of the server are his. Or nil.
local function active(playerNum)
    local player = getSpecificPlayer(playerNum)
    return player and player == getPlayer() and not player:isDead() and player or nil
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, objects, test)
    local player = not test and active(playerNum)
    if not player then return end
    local base, lab = squareWith(objects, TableObject.on), squareWith(objects, LabUI.stationOn)
    if base then context:addOption(getText("IGUI_PG_base_open"), player, openBase, base) end
    if lab then context:addOption(getText("IGUI_PG_lab_open"), player, openLab, lab) end
    local clicked = objects[1] and objects[1]:getSquare()
    if clicked then injectOthers(player, context, clicked) end
end)

-- The item may be in a bag or on a shelf.
-- What cannot work is refused before walking or moving anything, as the server would do at the end.
local function injectItem(player, item, mutId)
    local state = ClientState.get()
    if state then
        local me = { alive = true, lifeIdMatch = true, distance = 0, mutations = state.mutations }
        local ok, reason = Mutations.canInject(me, mutId, Config.get())
        if not ok then return Notifications.show("rejected", { reason = reason, lab = true }) end
    end
    ISInventoryPaneContextMenu.transferIfNeeded(player, item)
    inject(player, player, mutId)
end

-- ---- The genetic samples ----

-- Only of this client: it waits until the sample is in his hands and asks the server.
local UseSample = ISBaseTimedAction:derive("PlagueGeneticsUseSample")

function UseSample:new(character, item)
    local action = { character = character, item = item, maxTime = 50, stopOnWalk = true, stopOnRun = true }
    setmetatable(action, self)
    self.__index = self
    return action
end

function UseSample:isValid() return self.item:getContainer() ~= nil and self.item:getContainer():isInCharacterInventory(self.character) end

function UseSample:perform()
    sendClientCommand(self.character, Net.MODULE, "claimLegacy", { itemId = self.item:getID() })
    ISBaseTimedAction.perform(self)
end

local function useSample(player, item)
    ISInventoryPaneContextMenu.transferIfNeeded(player, item)
    ISTimedActionQueue.add(UseSample:new(player, item))
end

-- Right click on the samples and the injections themselves. A stack comes as {items = {...}}.
Events.OnFillInventoryObjectContextMenu.Add(function(playerNum, context, items)
    local player = active(playerNum)
    if not player then return end
    local sample = Samples.usable(player, items)
    if sample then context:addOption(getText("IGUI_PG_sample_use"), player, useSample, sample) end
    for i = 1, #items do
        local item = items[i].items and items[i].items[1] or items[i]
        local mutId = LabItems.mutationOf(item:getFullType())
        if mutId and Catalog.mutation(mutId) then
            context:addOption(getText("IGUI_PG_inject_self", nameOf(mutId)), player, injectItem, item, mutId)
            return
        end
    end
end)
