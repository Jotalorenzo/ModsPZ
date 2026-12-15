-- The last playerState and baseState of the server. ClientState.get() is nil until the first one arrives; ClientState.base() is nil
-- while the player has no base in use. Their fields are in PlayerTreeServer.lua and BaseTable.lua.
-- Read only: in single player the tables may be the server's.
if isServer() then return end

local Net = require "PlagueGenetics/Net"

local ClientState = {}

local state, listeners, refusals = nil, {}, {}
local base, baseListeners = nil, {}

function ClientState.get() return state end

-- What this client has to apply by itself (Effects.forClient): always a table, {} without perks.
function ClientState.effects() return state and state.effects or {} end

-- fn(state) runs after each playerState.
function ClientState.onChanged(fn) listeners[#listeners + 1] = fn end

function ClientState.base() return base end

-- fn(base) runs after each baseState and with each new character; base is nil when he has none.
function ClientState.onBaseChanged(fn) baseListeners[#baseListeners + 1] = fn end

-- fn(data) runs when the server refuses a request. data: the one of the notice "rejected".
function ClientState.onRejected(fn) refusals[#refusals + 1] = fn end

local function setBase(new)
    base = new
    for i = 1, #baseListeners do baseListeners[i](base) end
end

-- The only place that sends requestSync. The server answers with a playerState and, with a base, a baseState, and pays what is pending.
function ClientState.request()
    local player = getPlayer()
    if player then sendClientCommand(player, Net.MODULE, "requestSync", {}) end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= Net.MODULE then return end
    if command == "playerState" then
        state = args
        for i = 1, #listeners do listeners[i](state) end
    elseif command == "baseState" then
        setBase(args.communityId and args or nil)
    elseif command == "notify" and args.kind == "rejected" then
        for i = 1, #refusals do refusals[i](args.data or {}) end
        ClientState.request() -- what this client believed was out of date: another character, points already spent...
    end
end)

-- Entering the world, or coming back after a death: what was known belongs to the previous character. When entering, this runs
-- behind the loading screen and the game loses what is sent from there, so the request waits for the first tick.
local isNew = false
Events.OnCreatePlayer.Add(function()
    state, isNew = nil, true
    setBase(nil)
end)
Events.OnTick.Add(function()
    if not isNew or not getPlayer() then return end
    isNew = false
    ClientState.request()
end)

return ClientState
