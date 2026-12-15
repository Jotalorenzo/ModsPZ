-- The contamination bar, 0..100. Pure.
local Contamination = {}

-- dtMin: real minutes. ctx = {inZone, density, protection 0..1, decon, cfg, fallFactor (optional, natural fall only)}
function Contamination.step(value, dtMin, ctx)
    local cfg = ctx.cfg
    if ctx.inZone then
        value = value + dtMin * cfg.contamRisePerMin * ctx.density * (1 - ctx.protection)
    elseif ctx.decon then
        value = value - dtMin * cfg.deconFallPerMin
    else
        value = value - dtMin * cfg.contamFallPerMin * (ctx.fallFactor or 1)
    end
    return math.max(0, math.min(100, value))
end

-- 0 = fine, 1 = nausea, 2 = sick, 3 = severe, 4 = infection
function Contamination.level(value, cfg)
    local level = 0
    for i = 1, 4 do if value >= cfg.thresholds[i] then level = i end end
    return level
end

return Contamination
