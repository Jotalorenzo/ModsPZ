-- Release settings. Preserve the approved 1.5 / 4 / 5-9 second cycle.
BEI = BEI or {}
BEI.Config = BEI.Config or {}
local defaults={autoEnabled=true,idleDelaySeconds=1.5,animationDurationSeconds=4.0,
    normalIdleMinSeconds=5,normalIdleMaxSeconds=9,
    watchdogSeconds=7.0,allowOneHandAutomatic=true,
    minimumEnduranceLevel=2,exitControlSeconds=0.8}
for key,value in pairs(defaults) do
    if BEI.Config[key]==nil then BEI.Config[key]=value end
end
