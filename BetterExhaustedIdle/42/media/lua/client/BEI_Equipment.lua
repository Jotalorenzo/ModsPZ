-- Independent BEI visibility lease; compatible with its timed, looped 4s gesture.
require "BEI_Config"

BEI.Equipment = {}
local E = BEI.Equipment
local leases = {} -- Strong references only while a temporary visibility change exists.

function E.Inspect(p)
    local primary, secondary = p:getPrimaryHandItem(), p:getSecondaryHandItem()
    if primary and secondary then
        return nil, primary == secondary and "same item in both hands" or "two equipped items"
    end
    local item = primary or secondary
    if not item then return { primary=primary, secondary=secondary, hand="empty", label="none" } end
    if p:isItemInBothHands(item) then return nil, "item equipped in both hands" end
    -- Both methods are public InventoryItem methods in the installed B42.21.
    if item:isRequiresEquippedBothHands() then return nil, "requires both hands" end
    if item:isTwoHandWeapon() then return nil, "two-hand weapon definition" end
    if not BEI.Config.allowOneHandAutomatic then
        return nil, "one-hand support disabled"
    end
    return { primary=primary, secondary=secondary, item=item,
        hand=primary and "R" or "L", label=tostring(item:getFullType()) }
end

function E.Changed(p, s)
    local v=s.equipment
    return v and (p:getPrimaryHandItem()~=v.primary or p:getSecondaryHandItem()~=v.secondary)
end

function E.Acquire(p, s, equipment)
    s.equipment=equipment

    if not equipment.item then return end
    -- Snapshot all three flags, but own and write only the occupied hand flag.
    local lease={ hand=equipment.hand, originalR=p:isHideEquippedHandR(),
        originalL=p:isHideEquippedHandL(), originalWeapon=p:isHideWeaponModel() }
    lease.get=lease.hand=="R" and p.isHideEquippedHandR or p.isHideEquippedHandL
    lease.set=lease.hand=="R" and p.setHideEquippedHandR or p.setHideEquippedHandL
    -- Explicit assignment preserves false snapshots on either side.
    if lease.hand=="R" then lease.original=lease.originalR else lease.original=lease.originalL end
    lease.wrote=not lease.original
    s.visibility=lease; leases[p]=s -- Register BEFORE a setter can fail.
    p:setVariable("BEI_VisibilityHeld",true)
    if lease.wrote then lease.set(p,true) end
    if lease.get(p)~=true then error("BEI hand visibility setter did not take effect") end

end

function E.Conflict(p, s)
    local v=s.visibility
    if not v then return nil end
    if v.get(p)~=true then return "hand visibility changed externally" end
    if p:isHideWeaponModel()~=v.originalWeapon then return "global visibility changed externally" end
    local other,original
    if v.hand=="R" then other=p:isHideEquippedHandL() else other=p:isHideEquippedHandR() end
    if v.hand=="R" then original=v.originalL else original=v.originalR end
    if other~=original then return "other hand visibility changed externally" end
    return nil
end

function E.Release(p, s, reason)
    local v=s.visibility
    if not v then
        s.equipment=nil
        return true
    end
    -- Compare-and-restore only our false->true write. Never reset untouched
    -- flags, an originally hidden model, or a newer observed false value.
    local ok,err=pcall(function()
        if v.wrote and v.get(p)==true then v.set(p,v.original) end
        p:setVariable("BEI_VisibilityHeld",false)
    end)
    if not ok then
        if not v.errorLogged then print("[BEI] RESTORE ERROR; retry pending: "..tostring(err));v.errorLogged=true end
        return false
    end

    s.visibility=nil;s.equipment=nil;leases[p]=nil
    return true
end

function E.Sweep()
    -- Only temporary leases, not every survivor or inventory, are visited.
    for p,s in pairs(leases) do
        local ok=pcall(function()
            if s.restorePending or s.phase~="animating" then
                if E.Release(p,s,"cleanup retry") then s.restorePending=nil end
            elseif not p:isLocalPlayer() or p:isDead() or not BEI.Config.autoEnabled then
                BEI.Cancel(p,"visibility safety sweep")
            end
        end)
        if not ok then
            -- A stale/temporarily unavailable player must not abort other leases.
            BEI.Cleanup(p,s,"sweep error")
            s.phase="blocked";s.blocker="visibility sweep error"
        end
    end
end

function E.ReleaseAll(reason)
    for p in pairs(BEI.State or {}) do BEI.Cancel(p,reason or "session exit") end
end

Events.OnTick.Add(E.Sweep)
