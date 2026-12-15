-- A superior zombie with the plague eyes has somebody in sight in the dark. The server sees it (server/PlagueGenetics/Superior.lua),
-- but only the client that moves the zombie can send it after him.
if isServer() then return end

local Net = require "PlagueGenetics/Net"

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Net.MODULE or command ~= "hunt" then return end
    local prey, zombies = getPlayerByOnlineID(args.player), getCell():getZombieList()
    if not prey or prey:isDead() then return end
    for i = 0, zombies:size() - 1 do
        local zombie = zombies:get(i)
        if zombie:getOnlineID() == args.zombie then
            if not zombie:isRemoteZombie() and not zombie:getTarget() then zombie:spotted(prey, true) end
            return
        end
    end
end)
