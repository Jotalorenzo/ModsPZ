-- The health lost by bleeding: less with "Sangre espesa", more with "Piel frágil". The game says how much each unbandaged part has
-- just taken (OnPlayerGetDamage), in every step while it bleeds, and the difference is given back or taken at once.
-- A bandage stops it, as always. Bites are nothing special here: what changes is the blood, never the infection.
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local World = require "PlagueGenetics/World"

local Bleeding = {}

-- The opposite of BodyDamage.ReduceGeneralHealth, part by part. A part without health had nothing taken,
-- and one with a bite gets nothing back, as in PlayerEffects: its share is lost.
local function giveBack(body, amount)
    local parts = body:getBodyParts()
    local share = amount / parts:size()
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        if part:getHealth() > 0 and part:getBiteTime() <= 0 then part:AddHealth(share / BodyPartType.getDamageModifyer(i)) end
    end
end

function Bleeding.onDamage(character, kind, amount)
    if kind ~= "BLEEDING" or not instanceof(character, "IsoPlayer") or character:isDead() then return end
    local rate = PlayerEffects.of(character:getUsername()).bleedRate
    if rate < 1 then giveBack(character:getBodyDamage(), amount * (1 - rate))
    elseif rate > 1 then character:getBodyDamage():ReduceGeneralHealth(amount * (rate - 1)) end
end

Init.onReady(function() Events.OnPlayerGetDamage.Add(World.guard("bleeding", Bleeding.onDamage)) end)

return Bleeding
