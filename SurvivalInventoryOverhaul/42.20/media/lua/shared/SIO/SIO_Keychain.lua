local SIO = require("SIO/SIO_Core")

local Keychain = {}

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function hasTag(item, tag)
    if not item or not item.hasTag or tag == nil then return false end
    local ok, value = pcall(item.hasTag, item, tag)
    return ok and value == true
end

function Keychain.isKeychainItem(item)
    if not item then return false end
    if ItemType and ItemType.KEY_RING and safeCall(item, "isItemType", false, ItemType.KEY_RING) then return true end
    if ItemTag and ItemTag.KEY_RING and hasTag(item, ItemTag.KEY_RING) then return true end
    local fullType = tostring(safeCall(item, "getFullType", ""))
    return string.find(string.lower(fullType), "keyring", 1, true) ~= nil
end

function Keychain.isKeychainContainer(container)
    return Keychain.isKeychainItem(safeCall(container, "getContainingItem", nil))
end

function Keychain.isKey(item)
    if not item or Keychain.isKeychainItem(item) then return false end
    if instanceof and instanceof(item, "Key") then return true end
    if ItemTag and ItemTag.FITS_KEY_RING and hasTag(item, ItemTag.FITS_KEY_RING) then return true end
    return tostring(safeCall(item, "getCategory", "")) == "Key"
end

function Keychain.carriedKeychains(player, capacityModule)
    local result = {}
    if not player then return result end
    local items = capacityModule and capacityModule.collectItems
        and capacityModule.collectItems(player:getInventory()) or {}
    for _, item in ipairs(items) do
        if Keychain.isKeychainItem(item) and safeCall(item, "getInventory", nil) then
            table.insert(result, item)
        end
    end
    return result
end

SIO.registerContainerGrid(
    Keychain.isKeychainContainer,
    15,
    5,
    function(_, item) return Keychain.isKey(item) end
)

return Keychain
