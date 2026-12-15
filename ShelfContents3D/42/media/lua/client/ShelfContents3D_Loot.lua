-- 0.6.0: furniture opened in the vanilla loot window (the inventory panel) opens in 3D too: the window must be
-- shown and not collapsed, like the game's own container open sound. Sent to Java every tick (ShelfContents3D_setLoot).

local sentNil = true

-- 0.6.6: Viewpoint 0.1.7 has its own inventory screen (Tab) that hides the vanilla loot window. While it is up,
-- the container picked there (or the one it was opened on) counts as the shown one.
local function viewpointScreenContainer()
    local screen = ViewpointInvScreen
    if screen == nil or type(screen.isUp) ~= "function" or not screen.isUp() then return false, nil end
    local s = screen.instance
    if s == nil then return true, nil end
    return true, s.across or s.focus
end

local function shownContainer()
    local up, picked = viewpointScreenContainer()
    if up then return picked end
    local page = getPlayerLoot and getPlayerLoot(0) or nil
    if page == nil or page.inventoryPane == nil then return nil end
    if page.isCollapsed then return nil end
    if page.isReallyVisible ~= nil and not page:isReallyVisible() then return nil end
    return page.inventoryPane.inventory
end

local function tick()
    if type(ShelfContents3D_setLoot) ~= "function" then return end
    local ok, inv = pcall(shownContainer)
    local obj, kind = nil, nil
    if ok and inv ~= nil then
        local ok2, parent = pcall(function() return inv:getParent() end)
        if ok2 and parent ~= nil and instanceof(parent, "IsoObject") and not instanceof(parent, "IsoMovingObject")
                and not instanceof(parent, "IsoWorldInventoryObject") then
            obj = parent
            local ok3, t = pcall(function() return inv:getType() end)
            if ok3 then kind = t end
        end
    end
    if obj == nil then
        if not sentNil then pcall(ShelfContents3D_setLoot, nil, nil); sentNil = true end
        return
    end
    sentNil = false
    pcall(ShelfContents3D_setLoot, obj, kind)
end

if Events ~= nil and Events.OnTick ~= nil then Events.OnTick.Add(tick) end
