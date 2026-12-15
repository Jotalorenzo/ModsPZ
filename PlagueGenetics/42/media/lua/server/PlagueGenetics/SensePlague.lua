-- "Sentir la plaga": once per game day, the hearts near the player appear on his map, more or less where they are.
-- The exact place never leaves the server, and the error of each heart is drawn once and kept: otherwise the average of the
-- marks of several days would give it away.
--   plagueSense {marks = {{x, y}...}}   to the client, which draws them (client/PlagueSense.lua)
if isClient() then return end

local Init = require "PlagueGenetics/Init"
local Net = require "PlagueGenetics/Net"
local PlayerEffects = require "PlagueGenetics/PlayerEffects"
local State = require "PlagueGenetics/State"

local SensePlague = {}

local function today() return math.floor(getGameTime():getWorldAgeHours() / 24) end

-- A day without any heart near is not spent: it works as soon as one is.
function SensePlague.check(player)
    local username = player:getUsername()
    local e, api = PlayerEffects.of(username), Init.getApi()
    if not e.sensePlague or not api then return end
    local pdata, day = State.player(username), today()
    if pdata.lastSenseDay == day then return end
    local hearts = api.getHeartsNear(player:getX(), player:getY(), e.sensePlagueRadius)
    if #hearts == 0 then return end
    local errors, marks, jitter = pdata.sensed or {}, {}, math.floor(e.sensePlagueJitter)
    for i = 1, #hearts do
        local heart = hearts[i]
        errors[heart.id] = errors[heart.id] or { x = ZombRand(-jitter, jitter + 1), y = ZombRand(-jitter, jitter + 1) }
        marks[i] = { x = math.floor(heart.x) + errors[heart.id].x, y = math.floor(heart.y) + errors[heart.id].y }
    end
    local kept = {} -- without the destroyed ones
    for id, e in pairs(errors) do if api.getHeart(id) then kept[id] = e end end
    pdata.sensed, pdata.lastSenseDay = kept, day
    Net.send(player, "plagueSense", { marks = marks })
end

PlayerEffects.onPass("plague sense", SensePlague.check)

return SensePlague
