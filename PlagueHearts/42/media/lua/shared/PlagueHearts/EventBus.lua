-- Server-side events for this mod and for others (see API.lua). A broken listener never breaks the rest.
local EventBus = {}

local listeners = {}

function EventBus.on(name, fn)
    listeners[name] = listeners[name] or {}
    table.insert(listeners[name], fn)
end

function EventBus.off(name, fn)
    local list = listeners[name]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == fn then table.remove(list, i) end
    end
end

function EventBus.emit(name, ...)
    local list = listeners[name]
    if not list then return end
    local snapshot = {}
    for i = 1, #list do snapshot[i] = list[i] end
    for i = 1, #snapshot do
        local ok, err = pcall(snapshot[i], ...)
        if not ok then print("[PlagueHearts] listener error in " .. name .. ": " .. tostring(err)) end
    end
end

return EventBus
