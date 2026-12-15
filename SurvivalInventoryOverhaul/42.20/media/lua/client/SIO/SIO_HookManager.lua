local SIO = require("SIO/SIO_Core")

local Hooks = { records = {}, ticks = 0 }
local unpackValues = table.unpack or unpack

local function pack(...)
    return { n = select("#", ...), ... }
end

local function installRecord(record, nextFunction)
    if record.wrappers[nextFunction] then
        record.wrapper = nextFunction
        record.target[record.method] = nextFunction
        return
    end
    if type(nextFunction) ~= "function" then nextFunction = function() end end
    local generated = record.factory(nextFunction)
    assert(type(generated) == "function", "hook factory must return a function")
    local wrapper = function(...)
        if record.active then return nextFunction(...) end
        record.active = true
        local results = pack(pcall(generated, ...))
        record.active = false
        if not results[1] then error(results[2]) end
        return unpackValues(results, 2, results.n)
    end
    record.wrapper = wrapper
    record.wrappers[wrapper] = true
    record.target[record.method] = wrapper
end

function Hooks.install(target, method, id, factory)
    assert(target and type(method) == "string" and type(id) == "string", "invalid hook registration")
    assert(type(factory) == "function", "hook factory is required")
    local existing = Hooks.records[id]
    if existing then return existing.wrapper end
    local record = {
        target = target, method = method, id = id, factory = factory,
        wrappers = setmetatable({}, { __mode = "k" }), warned = false,
    }
    Hooks.records[id] = record
    installRecord(record, target[method])
    return record.wrapper
end

function Hooks.claim(target, method, id, implementation)
    local wrapper = Hooks.install(target, method, id, function()
        return function(...)
            return implementation(...)
        end
    end)
    Hooks.records[id].exclusive = true
    return wrapper
end

function Hooks.verify()
    for _, record in pairs(Hooks.records) do
        local current = record.target[record.method]
        if current ~= record.wrapper then
            if record.exclusive and not record.warned then
                record.warned = true
                SIO.warn("Another mod replaced exclusive UI method '" .. record.id .. "'; Survival Inventory Overhaul reclaimed it.")
            end
            SIO.log("Rebuilding compatibility hook: " .. record.id)
            installRecord(record, current)
        end
    end
end

Events.OnTick.Add(function()
    Hooks.ticks = Hooks.ticks + 1
    if Hooks.ticks < 120 then return end
    Hooks.ticks = 0
    Hooks.verify()
end)

SIO.Hooks = Hooks
return Hooks
