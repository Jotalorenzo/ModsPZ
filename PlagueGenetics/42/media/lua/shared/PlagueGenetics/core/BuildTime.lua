-- How long building takes in multiplayer, where only Java decides it: 200 - 5 for each level of Carpentry - 50 if handy. Pure.
local BuildTime = {}

local WHOLE, LEVEL, HANDY = 200, 5, 50 -- numbers of the game (BuildAction.getDuration)

function BuildTime.of(level, handy) return WHOLE - LEVEL * level - (handy and HANDY or 0) end

-- The level of Carpentry with which the game itself works out a time `speed` times shorter, to the nearest level.
function BuildTime.levelFor(level, handy, speed)
    local saved = BuildTime.of(level, handy) * (1 - 1 / speed)
    return level + math.floor(saved / LEVEL + 0.5)
end

return BuildTime
