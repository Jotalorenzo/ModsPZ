-- Better Exhausted Idle v1.1.1 - Project Zomboid Build 42.21.
-- Visual animation controller only. It never changes endurance or recovery.

require "BEI_Config"
require "BEI_Equipment"
require "BEI_Coordination"
require "BEI_MPClient"
local Control=BetterIdleCoordination

if BEI.State and BEI.Cancel then
    for p in pairs(BEI.State) do BEI.Cancel(p,"controller reload") end
end
BEI.State = setmetatable({}, { __mode = "k" })

local VARIABLE = "BEI_ExhaustedIdle"
local POSITION_EPSILON = 0.0001
local PHASE_BLOCKED = "blocked"
local PHASE_WAITING = "waiting"
local PHASE_ANIMATING = "animating"
local PHASE_NORMAL_IDLE = "normalIdle"

function BEI.IsEligibleEndurance(level)
    return level>=BEI.Config.minimumEnduranceLevel and level<=4
end

local function getState(player)
    local state = BEI.State[player]
    if state then return state end
    state = {
        phase = PHASE_BLOCKED,
        phaseStartedMs = nil,
        idleSeconds = 0,
        phaseSeconds = 0,
        normalIdleTargetSeconds = nil,
        blocker = "initializing",
        lastX = player:getX(),
        lastY = player:getY(),
        lastZ = player:getZ(),
    }
    BEI.State[player] = state
    player:setVariable(VARIABLE, false)
    player:setVariable("BEI_IdleReserved",false)
    player:setVariable("BEI_VisibilityHeld",false)
    return state
end

local function getActionCount(player)
    local actions = player:getCharacterActions()
    if actions == nil then return 0 end
    return actions:size()
end

local function updatePosition(player, state)
    local x, y, z = player:getX(), player:getY(), player:getZ()
    local changed = math.abs(x - state.lastX) > POSITION_EPSILON or
        math.abs(y - state.lastY) > POSITION_EPSILON or
        math.abs(z - state.lastZ) > POSITION_EPSILON
    state.lastX, state.lastY, state.lastZ = x, y, z
    return changed
end

local function readSnapshot(player, state)
    local snapshot = {}
    snapshot.actualEnduranceLevel = player:getMoodles():getMoodleLevel(MoodleType.ENDURANCE)
    snapshot.enduranceLevel = snapshot.actualEnduranceLevel
    snapshot.positionChanged = updatePosition(player, state)
    snapshot.playerMoving = player:isPlayerMoving()
    snapshot.running = player:isRunning()
    snapshot.sprinting = player:isSprinting()
    snapshot.aiming = player:isAiming()
    snapshot.attacking = player:isAttacking()
    snapshot.actionCount = getActionCount(player)
    snapshot.performingAction = player:isPerformingAnAction()
    snapshot.sneaking = player:isSneaking()
    snapshot.sitting = player:isSitOnGround() or player:isSittingOnFurniture()
    snapshot.inVehicle = player:getVehicle() ~= nil
    snapshot.asleep = player:isAsleep()
    snapshot.dead = player:isDead()
    snapshot.logicState = tostring(player:getAnimationStateName())
    snapshot.idleLogic = string.lower(snapshot.logicState) == "idle"
    snapshot.variable = player:getVariableBoolean(VARIABLE)
    snapshot.equipment,snapshot.equipmentBlocker=BEI.Equipment.Inspect(player)
    snapshot.extraBlocker=nil
    for _,name in ipairs({"Aim","AttackAnim","initiateAttack","IsPerformingAnAction","EmotePlaying","isMoving","isTurning90","isTurningAround"}) do
        if player:getVariableBoolean(name) then snapshot.extraBlocker=name;break end
    end
    if player:isOnFloor() or player:isKnockedDown() then snapshot.extraBlocker="not standing" end
    snapshot.movementPressed = player:pressedMovement(false)
    snapshot.turning = player:isTurning()
    return snapshot
end

local function incompatibleReason(snapshot)
    if snapshot.dead then return "dead" end
    if snapshot.asleep then return "asleep" end
    if snapshot.inVehicle then return "in vehicle" end
    if snapshot.sitting then return "sitting" end
    if snapshot.sneaking then return "sneaking" end
    if snapshot.equipmentBlocker then return snapshot.equipmentBlocker end
    if snapshot.aiming then return "aiming" end
    if snapshot.attacking then return "attacking" end
    if snapshot.actionCount > 0 or snapshot.performingAction then
        return "performing an action"
    end
    if snapshot.positionChanged or snapshot.playerMoving or
        snapshot.running or snapshot.sprinting or snapshot.movementPressed then
        return "moving"
    end
    if not snapshot.idleLogic then return "animation state " .. snapshot.logicState end
    if snapshot.turning then return "turning" end
    if snapshot.extraBlocker then return snapshot.extraBlocker end
    return nil
end

local function resetAutomaticState(state, blocker)
    state.phase = PHASE_BLOCKED
    state.phaseStartedMs = nil
    state.idleSeconds = 0
    state.phaseSeconds = 0
    state.normalIdleTargetSeconds = nil
    state.blocker = blocker
end

function BEI.Cleanup(player,state,reason)
    if BetterIdleVisualSyncV1 and BetterIdleVisualSyncV1.Client then BetterIdleVisualSyncV1.Client.StopLocal(player,reason,"BEI") end
    local ok,err=pcall(function()
        if player:getVariableBoolean(VARIABLE) then player:setVariable(VARIABLE,false) end
        player:setVariable("BEI_IdleReserved",false)
    end)
    state.restorePending=not BEI.Equipment.Release(player,state,reason) or nil
    Control.CancelWait(player,"BEI")
    Control.Finish(player,"BEI",state.controlToken,BEI.Config.exitControlSeconds,function()
        player:setVariable(VARIABLE,false)
        state.restorePending=not BEI.Equipment.Release(player,state,"coordination retry") or nil
        return not state.restorePending
    end,reason)
    if not ok then print("[BEI] animation cleanup error: "..tostring(err)) end
end

local function cancelAutomatic(player, state, reason)
    BEI.Cleanup(player,state,reason)

    resetAutomaticState(state, reason)
end

local function beginWaiting(state, now)
    state.phase = PHASE_WAITING
    state.phaseStartedMs = now
    state.idleSeconds = 0
    state.phaseSeconds = 0
    state.blocker = nil

end

local function beginExhaustedAnimation(player, state, now)
    if state.restorePending or state.controlToken then return end
    if not Control.Owner(player) and (player:getVariableBoolean("BTI_Active") or player:getVariableBoolean("BTI_VisibilityHeld")) then
        state.blocker="foreign BTI gesture";return
    end
    if not Control.Request(player,"BEI",state,function()
        return BEI.Config.autoEnabled and player:isLocalPlayer() and not player:isDead()
    end,function(reason) BEI.Cancel(player,reason) end,function() end) then return end
    BEI.Equipment.Acquire(player,state,state.acceptedEquipment)
    state.phase = PHASE_ANIMATING
    state.phaseStartedMs = now
    state.phaseSeconds = 0
    state.normalIdleTargetSeconds = nil
    state.blocker = nil
    if not player:getVariableBoolean(VARIABLE) then player:setVariable(VARIABLE, true) end
    if BetterIdleVisualSyncV1 and BetterIdleVisualSyncV1.Client then BetterIdleVisualSyncV1.Client.StartLocal(player,"BEI","bentDouble") end

end

local function beginNormalIdle(player, state, now,reason)
    -- Rest clock starts at animation end as before; only the outgoing fade retains control.
    BEI.Cleanup(player,state,reason or "duration")
    state.finishReason=reason or "duration"

    state.phase = PHASE_NORMAL_IDLE
    state.phaseStartedMs = now
    state.phaseSeconds = 0
    state.normalIdleTargetSeconds = ZombRand(
        BEI.Config.normalIdleMinSeconds, BEI.Config.normalIdleMaxSeconds + 1)
    state.blocker = nil

end

local function finishNormalIdle(player, state, now)

    beginExhaustedAnimation(player, state, now)
end

local function updateAutomatic(player, state, snapshot, now)
    if not BEI.Config.autoEnabled then
        if state.phase ~= PHASE_BLOCKED or state.blocker ~= "automatic mode disabled" then
            cancelAutomatic(player, state, "automatic mode disabled")
        end
        return
    end

    state.effectiveEndurance=snapshot.enduranceLevel
    if not BEI.IsEligibleEndurance(snapshot.enduranceLevel) then
        if state.phase ~= PHASE_BLOCKED or state.blocker ~= "endurance recovered" then
            cancelAutomatic(player, state, "endurance recovered")
        end
        return
    end

    local reason = incompatibleReason(snapshot)
    if reason then
        if state.phase ~= PHASE_BLOCKED or state.blocker ~= reason then
            cancelAutomatic(player, state, reason)
        end
        return
    end

    if BEI.Equipment.Changed(player,state) then cancelAutomatic(player,state,"equipment changed");return end
    local conflict=BEI.Equipment.Conflict(player,state)
    if conflict then cancelAutomatic(player,state,conflict);return end
    state.acceptedEquipment=snapshot.equipment

    if state.phase == PHASE_BLOCKED then beginWaiting(state, now) end
    state.phaseSeconds = math.max(0, now - state.phaseStartedMs) / 1000

    if state.phase == PHASE_WAITING then
        state.idleSeconds = state.phaseSeconds
        if state.phaseSeconds >= BEI.Config.idleDelaySeconds then
            beginExhaustedAnimation(player, state, now)
        end
    elseif state.phase == PHASE_ANIMATING then
        if state.phaseSeconds >= BEI.Config.watchdogSeconds then

            beginNormalIdle(player,state,now,"watchdog")
        elseif state.phaseSeconds >= BEI.Config.animationDurationSeconds then
            beginNormalIdle(player,state,now,"duration")
        elseif not snapshot.variable then
            beginNormalIdle(player,state,now,"external animation release")
        end
    elseif state.phase == PHASE_NORMAL_IDLE and
        state.phaseSeconds >= state.normalIdleTargetSeconds then
        finishNormalIdle(player, state, now)
    end
end

local function updatePlayer(player)
    if not player then return end
    if not player:isLocalPlayer() then
        if BEI.State[player] then BEI.Cancel(player,"no longer local") end
        return
    end
    local state = getState(player)
    Control.Poll(player)
    local now = getTimestampMs()
    local snapshot = readSnapshot(player, state)
    updateAutomatic(player, state, snapshot, now)
end

function BEI.Cancel(player,reason)
    local state=BEI.State[player]
    if state then cancelAutomatic(player,state,reason or "cancelled") end
end

local function onPlayerUpdate(player)
    local ok,err=pcall(updatePlayer,player)
    if not ok then
        local state=player and BEI.State[player]
        if state then
            BEI.Cleanup(player,state,"controller error")
            resetAutomaticState(state,"controller error")
            if not state.errorLogged then print("[BEI] controller error: "..tostring(err));state.errorLogged=true end
        else print("[BEI] update error: "..tostring(err)) end
    end
end
BEI.Update=onPlayerUpdate

Events.OnPlayerUpdate.Add(onPlayerUpdate)
Events.OnPlayerDeath.Add(function(p) BEI.Cancel(p,"player death") end)
local function equipChanged(p)
    local state=BEI.State[p]
    if state and BEI.Equipment.Changed(p,state) then BEI.Cancel(p,"equipment event") end
end
Events.OnEquipPrimary.Add(equipChanged)
Events.OnEquipSecondary.Add(equipChanged)
Events.OnSave.Add(function() BEI.Equipment.ReleaseAll("save") end)
Events.OnDisconnect.Add(function() BEI.Equipment.ReleaseAll("disconnect") end)
Events.OnMainMenuEnter.Add(function() BEI.Equipment.ReleaseAll("main menu") end)
