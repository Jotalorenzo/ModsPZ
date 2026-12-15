if not isServer or not isServer() then return end
require "BEI_MPProtocol"
local N=BetterIdleVisualSyncV1
if N.Server then return end -- One server handler whichever mod loads first.
local S={active={},history=setmetatable({}, {__mode="k"}),serial=0}
N.Server=S
local function emit(row,op,reason)
    S.serial=S.serial+1
    sendServerCommand(N.module,"visual",{v=1,origin=row.origin,gesture=row.gesture,
        onlineID=row.id,nonce=row.nonce,event=S.serial,op=op,reason=reason})
    N.Log(row.origin,"server "..op.." id="..row.id.." event="..S.serial.." reason="..reason)
end
function S.OnCommand(module,command,p,a)
    if module~=N.module or command~="request" or not p or type(a)~="table" then return end
    local id=p:getOnlineID();local spec=N.specs[a.origin]
    if not spec or not spec.clips[a.gesture] or a.v~=1 or a.onlineID~=id
        or not N.Integer(id,0,32767) or not N.Integer(a.nonce,1,9007199254740991)
        or (a.op~="start" and a.op~="stop") then return end
    -- p is resolved by GameServer from the authenticated sending connection.
    -- The payload never chooses another character or an arbitrary clip/variable.
    local now=getTimestampMs();local h=S.history[p]
    if not h then h={nonce=0,started=-100000};S.history[p]=h end
    local old=S.active[id]
    if a.op=="stop" then
        h.nonce=math.max(h.nonce,a.nonce) -- Stop-before-start tombstone.
        if old and old.player==p and old.nonce==a.nonce and old.origin==a.origin then
            emit(old,"stop","owner stop");S.active[id]=nil
        end
        return
    end
    if a.nonce<=h.nonce then return end
    h.nonce=a.nonce
    if p:isDead() or p:getVehicle() or now-h.started<1000 then return end
    h.started=now
    -- A newer owner's gesture supersedes a delayed end packet. Never two rows.
    if old then emit(old,"stop","superseded");S.active[id]=nil end
    local row={player=p,id=id,origin=a.origin,gesture=a.gesture,nonce=a.nonce,expires=now+8000}
    S.active[id]=row;emit(row,"start","owner selected")
end
function S.Tick()
    local now=getTimestampMs()
    for id,row in pairs(S.active) do
        if now>=row.expires or row.player:isDead() or getPlayerByOnlineID(id)~=row.player then
            emit(row,"stop","timeout/death/disconnect");S.active[id]=nil
        end
    end
end
Events.OnClientCommand.Add(S.OnCommand)
Events.OnTick.Add(S.Tick)
