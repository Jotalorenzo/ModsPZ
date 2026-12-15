-- Viewpoint Hands: Loot & Inventory (byDGV) switches Viewpoint's loot menu off and aims with its own. What it looks
-- at, or the furniture its side-by-side menu has open, goes to Java (ShelfContents3D_setAim) so drawers and doors
-- still open. Without Hands (no DGVQ) nothing is sent.

local function aimedObject()
    local Q = DGVQ
    local dual = Q.dual
    if dual ~= nil and dual.opened and dual.available and dual.target ~= nil then return dual.target.object end
    local s = Q.state
    if s ~= nil and s.aimed then return s.object end
    return nil
end

local sentNil = false

local function tick()
    if DGVQ == nil or type(ShelfContents3D_setAim) ~= "function" then return end
    local ok, obj = pcall(aimedObject)
    if not ok or obj == nil or not instanceof(obj, "IsoObject") then
        if not sentNil then pcall(ShelfContents3D_setAim, nil); sentNil = true end
        return
    end
    sentNil = false
    pcall(ShelfContents3D_setAim, obj)
end

if Events ~= nil and Events.OnTick ~= nil then Events.OnTick.Add(tick) end
