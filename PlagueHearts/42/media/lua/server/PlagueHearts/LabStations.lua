-- Laboratory stations: where the cure is made.
local API = require "PlagueHearts/API"
local Candidates = require "PlagueHearts/Candidates"
local Config = require "PlagueHearts/Config"
local State = require "PlagueHearts/State"
local World = require "PlagueHearts/World"

local LabStations = {}

-- As far apart as the map allows: the distance asked for is halved whenever nothing fits. Admin entries only need to differ.
function LabStations.placeAll()
    local placed, separation = {}, Config.LAB_MIN_SEPARATION
    for _, lab in pairs(State.get().labStations) do placed[#placed + 1] = lab end
    while #placed < Config.get().labStationsTarget do
        local site = Candidates.pick("lab", nil, function(s, listed)
            for i = 1, #placed do
                local d = World.dist(s.x, s.y, placed[i].x, placed[i].y)
                if d == 0 or (not listed and d < separation) then return false end
            end
            return true
        end)
        if site then placed[#placed + 1] = State.newLab(site)
        elseif separation < 1 then break
        else separation = separation / 2 end
    end
    World.log(#placed .. " laboratory stations placed")
end

function LabStations.isNear(player, maxDist)
    for _, lab in pairs(State.get().labStations) do
        if lab.status == "materialized" and lab.z == math.floor(player:getZ())
            and World.dist(player:getX(), player:getY(), lab.x + 0.5, lab.y + 0.5) <= (maxDist or Config.LAB_RANGE) + 0.5 then
            return true
        end
    end
    return false
end

API._setProvider({
    getLabStations = function()
        local list = {}
        for _, lab in pairs(State.get().labStations) do list[#list + 1] = { x = lab.x, y = lab.y, z = lab.z } end
        return list
    end,
    isNearLabStation = LabStations.isNear,
})

return LabStations
