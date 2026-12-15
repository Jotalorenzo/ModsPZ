-- The perks, mutations and rejection effects that act through the modifiers of PlagueHearts.
if isClient() then return end

local Effects = require "PlagueGenetics/core/Effects"
local Init = require "PlagueGenetics/Init"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"

local Modifiers = {}

local KINDS = { { "contaminationRate", 1 }, { "heartDamage", 1 }, { "filterDrain", 2 }, { "contaminationFall", 2 } } -- {kind, since}

-- Runs often (each zone tick of each player), so it only reads the cached effects. 
-- In version 1 of the API ctx has no username, only player (nil for a bomb without an owner). Version 2 always brings it if
-- there is a player, so the other half is only for servers with the older PlagueHearts: do not remove it.
local function modifier(kind)
    return function(value, ctx)
        local username = ctx and (ctx.username or (ctx.player and ctx.player:getUsername()))
        if not username then return value end
        return value * Effects.at(PlayerEffects.of(username), kind, ctx.tier)
    end
end

function Modifiers.register(api)
    for _, kind in ipairs(KINDS) do
        if api.VERSION >= kind[2] then api.registerModifier(kind[1], modifier(kind[1])) end
    end
end

Init.onReady(Modifiers.register)

return Modifiers
