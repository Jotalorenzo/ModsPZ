local SIO = require("SIO/SIO_Core")
local Capacity = require("SIO/SIO_Capacity")

local Integration = {}

local function multiplayerClient()
    return isClient and isClient()
end

local function framework()
    if type(UnifiedCarryWeightFramework) == "table" then return UnifiedCarryWeightFramework end
    if multiplayerClient() then return nil end
    local loaded = require("UnifiedCarryWeightFramework")
    if type(loaded) == "table" then return loaded end
    return type(UnifiedCarryWeightFramework) == "table" and UnifiedCarryWeightFramework or nil
end

function Integration.register()
    local carryWeight = framework()
    if not carryWeight or not carryWeight.registerMaxModifier then return false end

    -- Versions before 0.7.4 replaced the game's normal carry values with a
    -- Strength x 5 formula. Remove it if this Lua environment was hot-reloaded.
    if carryWeight.baseModifiers then carryWeight.baseModifiers["SurvivalInventoryOverhaul_BaseStrength"] = nil end
    carryWeight.registerMaxModifier({
        id = "SurvivalInventoryOverhaul_GearReduction",
        resolve = function(context)
            local _, reduction = Capacity.getPlayerCapacity(context.player)
            return {
                add = 0,
                mult = (Capacity.hasPackMule(context.player) and 1.25 or 1.0)
                    / math.max(0.10, 1.0 - reduction),
            }
        end,
    })
    return true
end

function Integration.recompute(player)
    if not player then return end
    if multiplayerClient() then
        -- UCWF owns this server command and performs the authoritative update.
        sendClientCommand(player, "UCWF", "update_weight", {})
        return
    end
    local carryWeight = framework()
    if carryWeight and carryWeight.recomputeAll then carryWeight.recomputeAll(player) end
end

Integration.register()

return Integration
