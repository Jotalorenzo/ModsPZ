if not isClient or not isClient() then return end
require "BEI_MPProtocol"
require "BEI_Coordination"
local N=BetterIdleVisualSyncV1
if N.Client then return end -- Both articles include this implementation.
local C={localRows={},remote={},pending={},exiting={},seen={},nonce=0}
N.Client=C
local Control=BetterIdleCoordination
local function send(p,row,op)
    local ok,err=pcall(sendClientCommand,p,N.module,"request",{v=1,origin=row.origin,
        gesture=row.gesture,onlineID=row.id,nonce=row.nonce,op=op})
    if not ok and not row.sendError then print("[BetterIdle/MP] send error: "..tostring(err));row.sendError=true end
end
function C.StartLocal(p,origin,gesture)
    if not isClient or not isClient() or not p:isLocalPlayer() then return end
    local spec=N.specs[origin];local id=p:getOnlineID()
    if not spec or not spec.clips[gesture] or not N.Integer(id,0,32767) then return end
    C.StopLocal(p,"superseded local record")
    C.nonce=math.max(C.nonce+1,getTimestampMs())
    local row={player=p,id=id,origin=origin,gesture=gesture,nonce=C.nonce,started=getTimestampMs()}
    C.localRows[p]=row;send(p,row,"start")
    N.Log(origin,"local start id="..id.." nonce="..row.nonce.." gesture="..gesture.." clip="..spec.clips[gesture])
end
function C.StopLocal(p,reason,origin)
    local row=C.localRows[p]
    if not row or (origin and row.origin~=origin) then return end
    C.localRows[p]=nil
    if isClient and isClient() then send(p,row,"stop") end
    N.Log(row.origin,"local stop id="..row.id.." nonce="..row.nonce.." reason="..tostring(reason))
end
local function safe(p)
    if p:isDead() or p:isOnFloor() or p:isKnockedDown() or p:isAsleep() then return "not standing/alive" end
    if p:getVehicle() or p:isSitOnGround() or p:isSittingOnFurniture() then return "seated/vehicle" end
    if p:isSneaking() or p:isAiming() or p:isAttacking() or p:isTurning() then return "crouch/aim/attack/turn" end
    if p:isPlayerMoving() or p:isRunning() or p:isSprinting() then return "movement" end
    for _,v in ipairs({"Aim","AttackAnim","initiateAttack","IsPerformingAnAction","EmotePlaying","isMoving","isTurning90","isTurningAround"}) do
        if p:getVariableBoolean(v) then return v end
    end
    local actions=p:getCharacterActions()
    if p:isPerformingAnAction() or (actions and actions:size()>0) then return "action" end
    if string.lower(tostring(p:getAnimationStateName()))~="idle" then return "non-idle" end
    return nil -- No moodles and no local input queries on a remote survivor.
end
local function equipment(p)
    local a,b=p:getPrimaryHandItem(),p:getSecondaryHandItem()
    if a and b then return nil end
    local i=a or b
    if i and (p:isItemInBothHands(i) or i:isRequiresEquippedBothHands() or i:isTwoHandWeapon()) then return nil end
    return {primary=a,secondary=b,item=i,hand=a and "R" or "L"}
end
local function restore(row)
    local v=row.visibility
    if not v then return true end
    local ok,err=pcall(function()
        if v.wrote and v.get(row.player)==true then v.set(row.player,v.original) end
    end)
    if ok then row.visibility=nil
    elseif not row.restoreError then print("[BetterIdle/MP] restore retry: "..tostring(err));row.restoreError=true end
    return ok
end
local function clear(row)
    local ok=pcall(function() row.player:setVariable(row.spec.active,false) end)
    return restore(row) and ok
end
function C.StopRemote(row,reason)
    if not row then return end
    row.stopping=true;row.reason=reason
    local ready=clear(row)
    Control.CancelWait(row.player,"MPVisual")
    Control.Finish(row.player,"MPVisual",row.controlToken,row.spec.fade,
        function() return clear(row) end,reason)
    C.exiting[row.id]=row
    if ready and C.remote[row.id]==row then C.remote[row.id]=nil end
    if not row.stopLogged then
        N.Log(row.origin,"remote stop id="..row.id.." nonce="..row.nonce.." reason="..tostring(reason));row.stopLogged=true
    end
end
local function startRemote(a)
    local p=getPlayerByOnlineID(a.onlineID)
    if not p then N.Log(a.origin,"skip remote not located id="..a.onlineID);return true end
    if p:isLocalPlayer() then return true end -- Never replay the owner's echo.
    if C.exiting[a.onlineID] then return false end
    if safe(p) then return true end
    local eq=equipment(p)
    if not eq then return true end
    local row={player=p,id=a.onlineID,origin=a.origin,gesture=a.gesture,nonce=a.nonce,
        spec=N.specs[a.origin],started=getTimestampMs(),x=p:getX(),y=p:getY(),z=p:getZ(),equipment=eq}
    if not Control.Request(p,"MPVisual",row,function() return not row.stopping and not p:isDead() and not p:isLocalPlayer() end,
        function(r) C.StopRemote(row,r) end,function() end) then
        Control.CancelWait(p,"MPVisual");return false
    end
    C.remote[row.id]=row
    local ok,err=pcall(function()
        if eq.item then
            local right=eq.hand=="R"
            local v={get=right and p.isHideEquippedHandR or p.isHideEquippedHandL,
                set=right and p.setHideEquippedHandR or p.setHideEquippedHandL}
            v.original=v.get(p);v.wrote=not v.original;row.visibility=v
            if v.wrote then v.set(p,true) end
            assert(v.get(p)==true,"remote hand did not hide")
        end
        if row.spec.gestureVar then p:setVariable(row.spec.gestureVar,row.gesture) end
        p:setVariable(row.spec.active,true)
    end)
    if not ok then C.StopRemote(row,"start error");print("[BetterIdle/MP] remote start error: "..tostring(err));return true end
    N.Log(row.origin,"remote requested id="..row.id.." nonce="..row.nonce.." gesture="..row.gesture.." clip="..row.spec.clips[row.gesture].." visual=unverified")
    return true
end
function C.OnCommand(module,command,a)
    if module~=N.module or command~="visual" or type(a)~="table" or a.v~=1 then return end
    local spec=N.specs[a.origin]
    if not spec or not spec.clips[a.gesture] or not N.Integer(a.onlineID,0,32767)
        or not N.Integer(a.nonce,1,9007199254740991) or not N.Integer(a.event,1,9007199254740991)
        or (a.op~="start" and a.op~="stop") then return end
    if a.event<=(C.seen[a.onlineID] or 0) then return end
    C.seen[a.onlineID]=a.event
    local p=getPlayerByOnlineID(a.onlineID)
    if p and p:isLocalPlayer() then return end
    N.Log(a.origin,"received "..a.op.." id="..a.onlineID.." event="..a.event)
    local row=C.remote[a.onlineID]
    if a.op=="stop" then
        local wait=C.pending[a.onlineID]
        if wait and wait.message.nonce==a.nonce and wait.message.origin==a.origin then C.pending[a.onlineID]=nil end
        if row and row.nonce==a.nonce and row.origin==a.origin then C.StopRemote(row,"server "..tostring(a.reason)) end
        return
    end
    if row then C.StopRemote(row,"superseded") end
    C.pending[a.onlineID]={message=a,expires=getTimestampMs()+2000}
end
function C.Tick()
    local now=getTimestampMs()
    for p,row in pairs(C.localRows) do
        local spec=N.specs[row.origin]
        if not p:isLocalPlayer() or p:isDead() or not p:getVariableBoolean(spec.active) or now-row.started>=7000 then
            C.StopLocal(p,"local End/lifecycle/watchdog")
        end
    end
    for id,row in pairs(C.exiting) do
        Control.Poll(row.player)
        if not row.controlToken and not row.visibility then C.exiting[id]=nil end
    end
    for id,row in pairs(C.remote) do
        local ok,err=pcall(function()
            local p=row.player
            if row.stopping then C.StopRemote(row,row.reason);return end
            if getPlayerByOnlineID(id)~=p or p:isLocalPlayer() then C.StopRemote(row,"remote removed/replaced");return end
            local why=safe(p)
            local eq=row.equipment
            if p:getPrimaryHandItem()~=eq.primary or p:getSecondaryHandItem()~=eq.secondary then why="equipment changed" end
            if math.abs(p:getX()-row.x)>0.001 or math.abs(p:getY()-row.y)>0.001 or p:getZ()~=row.z then why="position changed" end
            if why then C.StopRemote(row,why)
            elseif not p:getVariableBoolean(row.spec.active) then C.StopRemote(row,"End/external release")
            elseif now-row.started>=row.spec.maxMs then C.StopRemote(row,"duration/watchdog") end
        end)
        if not ok then C.StopRemote(row,"remote update error");N.Log(row.origin,tostring(err)) end
    end
    for id,wait in pairs(C.pending) do
        if now>=wait.expires then C.pending[id]=nil
        elseif startRemote(wait.message) then C.pending[id]=nil end
    end
end
function C.Cleanup(reason)
    for p in pairs(C.localRows) do C.StopLocal(p,reason) end
    C.pending={};C.seen={}
    for _,row in pairs(C.remote) do C.StopRemote(row,reason) end
end
Events.OnServerCommand.Add(C.OnCommand)
Events.OnTick.Add(C.Tick)
Events.OnDisconnect.Add(function() C.Cleanup("disconnect") end)
Events.OnMainMenuEnter.Add(function() C.Cleanup("main menu") end)
Events.OnPlayerDeath.Add(function(p)
    C.StopLocal(p,"death")
    for _,row in pairs(C.remote) do if row.player==p then C.StopRemote(row,"death") end end
end)
