-- Dependency check and start-up. Nothing else of this mod may start unless PlagueHearts.API is there.
if isClient() then return end

local Init = {}

local MIN_API_VERSION = 1
local MISSING_LINE = "[PlagueGenetics] PlagueHearts API missing or too old"

local ready = {} -- functions to run once the dependency is confirmed
local state = nil -- nil = not checked yet, true = running, false = refused to start
local api = nil

-- api -> true, or false and "missing" | "old".
function Init.checkDependency(candidate)
    if type(candidate) ~= "table" then return false, "missing" end
    if type(candidate.VERSION) ~= "number" or candidate.VERSION < MIN_API_VERSION then return false, "old" end
    return true
end

-- In 42.22.2 require of a module that does not exist only logs a warning and returns nil (it does not throw).
-- pcall is kept in case a future build throws instead.
function Init.loadApi()
    local ok, module = pcall(require, "PlagueHearts/API")
    if ok and type(module) == "table" then return module end
    return nil
end

-- The API once the dependency check passed, nil before that or if it failed.
function Init.getApi() return api end

local function run(fn)
    local ok, err = pcall(fn, api)
    if not ok then print("[PlagueGenetics] ERROR in onReady: " .. tostring(err)) end
end

-- fn runs when the mod starts, never if the dependency check failed. A failing fn does not stop the others.
function Init.onReady(fn)
    if state == false then return end
    if state == true then run(fn) return end
    ready[#ready + 1] = fn
end

local function start()
    if state ~= nil then return end
    local candidate = Init.loadApi()
    local ok = Init.checkDependency(candidate)
    state = ok
    if not ok then
        ready = {}
        print(MISSING_LINE)
        return
    end
    api = candidate
    print("[PlagueGenetics] loaded (server)")
    for i = 1, #ready do run(ready[i]) end
    ready = {}
end

Events.OnServerStarted.Add(start)
Events.OnGameStart.Add(function() if not isServer() then start() end end) -- single player

return Init
