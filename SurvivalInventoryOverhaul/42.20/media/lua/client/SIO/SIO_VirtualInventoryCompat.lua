require("ISUI/ISInventoryPage")

local SIO = require("SIO/SIO_Core")
local Compatibility = require("SIO/SIO_Compatibility")

local VirtualCompat = {}

local function forwardDropToOwningMod(container, playerNum, items)
    if not SafehouseInventoryTab or not SafehouseInventoryTab.isEnabled
        or not SafehouseInventoryTab.isEnabled:getValue() or not BaseInv
    then
        return false
    end
    local lootPage = getPlayerLoot and getPlayerLoot(playerNum or 0) or nil
    if not lootPage or not lootPage.dropItemsInContainer or not ISMouseDrag then return false end

    -- Safehouse Inventory exposes its routing through the normal loot-page
    -- drop entry point. Present our original item references for this single
    -- synchronous call, then restore vanilla drag state immediately.
    local previousDragging = ISMouseDrag.dragging
    local previousFocus = ISMouseDrag.draggingFocus
    ISMouseDrag.dragging = items
    ISMouseDrag.draggingFocus = nil
    local ok, handled = pcall(lootPage.dropItemsInContainer, lootPage, { inventory = container })
    ISMouseDrag.dragging = previousDragging
    ISMouseDrag.draggingFocus = previousFocus
    if not ok then
        SIO.warn("Safehouse Inventory drop bridge failed: " .. tostring(handled))
        return false
    end
    return handled ~= false
end

local function enableProximitySupport()
    SIO.registerVirtualContainerType("proxInv", { labelKey = "UI_SIO_NearbyItems", label = "Nearby items", owner = "ProximityInventory" })
    SIO.registerVirtualContainerType("proximityInv", { labelKey = "UI_SIO_NearbyItems", label = "Nearby items", owner = "ProximityInventory" })
    VirtualCompat.proximityActive = true
    SIO.log("Proximity Inventory compatibility enabled.")
end

local function enableSafehouseSupport()
    local options = {
        labelKey = "UI_SIO_SafehouseItems", label = "Safehouse items",
        owner = "SafehouseInventory",
        handleDrop = forwardDropToOwningMod,
    }
    SIO.registerVirtualContainerType("safehouseInv", options)
    SIO.registerVirtualContainerType("safehouseInvZone", options)
    SIO.registerVirtualContainerType("safehouseInvCraft", {
        labelKey = "UI_SIO_SafehouseItems", label = "Safehouse items",
        owner = "SafehouseInventory",
        internal = true,
    })
    VirtualCompat.safehouseActive = true
    SIO.log("Safehouse Inventory compatibility enabled.")
end

local function enableSmarterStorageSupport()
    -- Quick Store reads Smarter Storage's persistent name/preset metadata from
    -- the owning world object. Smarter Storage remains responsible for editing,
    -- coloring and synchronizing those tags.
    VirtualCompat.smarterStorageActive = true
    SIO.log("Smarter Storage tag compatibility enabled.")
end

SIO.registerCompatibilityAdapter("ProximityInventory", enableProximitySupport)
SIO.registerCompatibilityAdapter("proximity-inventory-b42", enableProximitySupport)
SIO.registerCompatibilityAdapter("SafehouseInventory", enableSafehouseSupport)
SIO.registerCompatibilityAdapter("SmarterStorage", enableSmarterStorageSupport)

-- Activating here covers normal startup; the client entry point also repeats
-- activation on game start to remain safe across different mod load orders.
Compatibility.activateAdapters()

return VirtualCompat
