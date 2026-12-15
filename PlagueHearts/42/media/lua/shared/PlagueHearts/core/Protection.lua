-- Worn gear -> protection 0..1 (design §5.2). Pure: gear comes from server/GearAdapter.
-- gear = {mask, maskActive, gloves, fullBody, hazmat, hazmatActive, hazmatIncludesMask, breached = {gloves, fullBody, hazmat}}
local API = require "PlagueHearts/API"

local Protection = {}

local REQUIRED = { { "mask" }, { "mask", "gloves", "fullBody" }, { "mask", "hazmat" } }

-- nil when the piece counts, otherwise why not: "absent", "inactive" (no filter/oxygen) or "breached".
local function problem(gear, piece)
    local breached = gear.breached or {}
    local suit = gear.hazmat and not breached.hazmat
    if piece == "mask" then
        if gear.mask and gear.maskActive then return nil end
        if suit and gear.hazmatIncludesMask and gear.hazmatActive then return nil end
        if gear.hazmat and gear.hazmatIncludesMask and breached.hazmat and not gear.mask then return "breached" end
        return (gear.mask or (gear.hazmat and gear.hazmatIncludesMask)) and "inactive" or "absent"
    end
    if piece ~= "hazmat" and suit then return nil end
    if not gear[piece] then return "absent" end
    return breached[piece] and "breached" or nil
end

-- e.g. {"mask_inactive", "gloves_breached", "fullBody_absent"}
function Protection.missing(gear, tier)
    local list, required = {}, REQUIRED[tier]
    for i = 1, #required do
        local why = problem(gear, required[i])
        if why then list[#list + 1] = required[i] .. "_" .. why end
    end
    return list
end

-- ctx (optional) is handed to the "protection" modifiers.
function Protection.compute(gear, tier, ctx)
    local value = 0
    if not problem(gear, "mask") then
        value = 1 - #Protection.missing(gear, tier) / #REQUIRED[tier]
    end
    value = API.applyModifiers("protection", value, ctx or { tier = tier })
    return math.max(0, math.min(1, value))
end

return Protection
