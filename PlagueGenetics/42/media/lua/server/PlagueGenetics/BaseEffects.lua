-- What the upgrades of a base give at each place of its area. The numbers come from core/Effects.lua (forBase). Who applies them:
--   ActionEffects, BuildRefund, BuildSpeed   workshop        Structures   defenses
--   Crops                                    crops           Services     generators, rain collectors, water reserve
--   Production                               the station     here         the infirmary (through the pass of PlayerEffects)
-- The effects reach everything in the area, whoever built it; healing is only for the members. They need the table to be in use
-- (BaseTable.communityAt) and not that somebody is there: what is loaded is worked on, and the rest catches up as it can.
if isClient() then return end

local BaseTable = require "PlagueGenetics/BaseTable"
local Catalog = require "PlagueGenetics/Catalog"
local Config = require "PlagueGenetics/Config"
local Effects = require "PlagueGenetics/core/Effects"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local State = require "PlagueGenetics/State"
local Tables = require "PlagueGenetics/core/Tables"

local BaseEffects = {}

local cache = {} -- [communityId] = effects, until something changes in any base
BaseTable.onRefresh(function() cache = {} end)

-- The effects of a community, read only.
function BaseEffects.of(id)
    if not cache[id] then cache[id] = Effects.forBase(State.get().bases[id].upgrades, Catalog, Config.get()) end
    return cache[id]
end

-- The effects at that place and the id of the community, or nil outside every area. As cheap as communityAt.
function BaseEffects.at(x, y)
    local id = BaseTable.communityAt(x, y)
    if not id then return nil end
    return BaseEffects.of(id), id
end

-- Chance (0 to 1) of getting a material back when crafting or building at that place.
function BaseEffects.refundChanceAt(x, y)
    local e = BaseEffects.at(x, y)
    return e and e.refundChance or 0
end

-- How many times faster one builds at that place.
function BaseEffects.buildSpeedAt(x, y)
    local e = BaseEffects.at(x, y)
    return e and e.buildSpeed or 1
end

PlayerEffects.healsFaster(function(player)
    local e, id = BaseEffects.at(player:getX(), player:getY())
    return e and Tables.has(State.get().bases[id].members, player:getUsername()) and e.healRate or 1
end)

return BaseEffects
