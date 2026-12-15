-- Optional Better Idle protocol 1. Identical bootstrap bundled by each mod.
-- Unique require filenames avoid the game's filename override rules. Neither
-- package requires the other. Lua callbacks execute serially on the client.
if BetterIdleCoordination then
    assert(BetterIdleCoordination.protocol==1,"Unsupported Better Idle coordination protocol")
    return
end
BetterIdleCoordination={protocol=1}
local C=BetterIdleCoordination
local players={} -- Retained only for live leases or one pending ticket per owner.
local serial=0
local function empty(t)
    for _ in pairs(t) do return false end
    return true
end

local function row(p)
    local r=players[p]
    if not r then r={pending={}};players[p]=r end
    return r
end
local function note(v,text)
    if v.log then v.log(text) end
end
function C.Owner(p)
    local r=players[p];return r and r.lock and r.lock.id or nil
end
function C.CancelWait(p,id)
    local r=players[p]
    if r then r.pending[id]=nil;if not r.lock and empty(r.pending) then players[p]=nil end end
end
function C.Poll(p)
    local r=players[p];if not r then return end
    local now=getTimestampMs()
    for id,q in pairs(r.pending) do
        if now-q.lastSeen>10000 then r.pending[id]=nil end
    end
    local v=r.lock
    if v then
        -- Lifecycle/disabled/error recovery also covers empty hands. Never drop
        -- a live lease merely on a timeout: its owner's cleanup must restore it.
        if not v.releaseAt then
            local ok,enabled=pcall(v.enabled)
            if not ok or not enabled or now-v.started>10000 then
                if not v.safetyLogged then note(v,"safety cleanup requested");v.safetyLogged=true end
                pcall(v.cancel,"coordination safety/watchdog")
            end
        end
        if v.releaseAt and now>=v.releaseAt then
            local ok,ready=pcall(v.ready)
            if ok and ready then
                r.lock=nil
                v.state.controlToken=nil
                note(v,"release owner="..v.id.." reason="..tostring(v.reason))
            elseif not v.retryLogged then
                note(v,"release waiting for animation/visibility restoration")
                v.retryLogged=true
            end
        end
    end
    if not r.lock and empty(r.pending) then players[p]=nil end
end
function C.Request(p,id,s,enabled,cancel,logger)
    C.Poll(p)
    local r=row(p);local q=r.pending[id];local now=getTimestampMs()
    if not q then serial=serial+1;q={ticket=serial,lastSeen=now};r.pending[id]=q end
    q.lastSeen=now
    local head=id
    for other,t in pairs(r.pending) do
        if t.ticket<r.pending[head].ticket then head=other end
    end
    local reason=r.lock and ("owner="..r.lock.id) or (head~=id and "older pending="..head)
    if reason then
        if q.reason~=reason then logger("wait "..reason.."; due timer preserved");q.reason=reason end
        q.since=q.since or now
        if now-q.since>=15000 and now-(q.warnedAt or 0)>=15000 then
            logger("long wait "..reason);q.warnedAt=now
        end
        return nil
    end
    local token={}
    r.lock={id=id,token=token,state=s,enabled=enabled,cancel=cancel,log=logger,started=now}
    r.pending[id]=nil;s.controlToken=token
    logger("acquire owner="..id)
    return token
end
function C.Finish(p,id,token,fadeSeconds,ready,reason)
    C.CancelWait(p,id)
    local r=players[p];local v=r and r.lock
    if not v or v.id~=id or v.token~=token then return false end
    -- Repeated cancellation must NOT keep moving the release deadline forward.
    if not v.releaseAt then
        v.releaseAt=getTimestampMs()+fadeSeconds*1000;v.ready=ready;v.reason=reason
        note(v,"exit owner="..id.." fade="..fadeSeconds.."s reason="..tostring(reason))
    end
    C.Poll(p)
    return true
end
function C.Sweep()
    for p in pairs(players) do C.Poll(p) end
end
Events.OnTick.Add(C.Sweep)
