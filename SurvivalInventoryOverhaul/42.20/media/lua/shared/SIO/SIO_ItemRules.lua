local SIO = require("SIO/SIO_Core")
local Compatibility = require("SIO/SIO_Compatibility")
local Capacity = require("SIO/SIO_Capacity")

local ItemRules = {}

local function safeCall(object, method, fallback, ...)
    if not object or not object[method] then return fallback end
    local ok, value = pcall(object[method], object, ...)
    if not ok or value == nil then return fallback end
    return value
end

local function clampDimension(value)
    return math.max(1, math.min(8, math.floor(value or 1)))
end

local function itemText(item)
    return string.lower(table.concat({
        tostring(safeCall(item, "getFullType", "")),
        tostring(safeCall(item, "getDisplayName", "")),
        tostring(safeCall(item, "getDisplayCategory", "")),
        tostring(safeCall(item, "getBodyLocation", "")),
    }, " "))
end

local function contains(text, ...)
    for index = 1, select("#", ...) do
        if string.find(text, tostring(select(index, ...)), 1, true) then return true end
    end
    return false
end

local function hasEntries(values)
    for _ in pairs(values or {}) do return true end
    return false
end

local function normalizedText(...)
    local values = {}
    for index = 1, select("#", ...) do
        values[index] = string.lower(tostring(select(index, ...) or ""))
    end
    return table.concat(values, " ")
end

local function hasFoodStorageToken(text)
    return contains(text,
        "fridge", "freezer", "refrigerator", "icebox", "ice box", "cooler",
        "pantry", "larder", "food storage", "foodstorage", "grocery",
        "produce", "greengrocer", "bakery", "butcher", "deli", "kitchen cupboard")
end

local function hasFoodRoomToken(text)
    return contains(text,
        "kitchen", "grocery", "restaurant", "spiffos", "diner", "cafe",
        "cafeteria", "bakery", "butcher", "deli", "market", "food",
        "pantry", "cornerstore", "convenience")
end

local function isGenericStorageType(text)
    return contains(text,
        "counter", "cupboard", "cabinet", "shelf", "shelves",
        "displaycase", "display case")
end

local function isKeyItem(item)
    if ItemType and ItemType.KEY and safeCall(item, "isItemType", false, ItemType.KEY) then return true end
    local display = string.lower(tostring(safeCall(item, "getDisplayCategory", "")))
    local fullType = string.lower(tostring(safeCall(item, "getFullType", "")))
    return display == "key" or fullType == "base.key1" or contains(fullType, "carkey", "padlockkey")
end

local function dimensionsForArea(area, tall)
    area = math.max(1, math.ceil(area))
    local bestW, bestH, bestScore = 1, area, 999999
    for width = 1, math.min(5, area) do
        local height = math.ceil(area / width)
        local score = math.abs(width - height)
        if tall and width > height then score = score + 4 end
        if score < bestScore then
            bestW, bestH, bestScore = width, height, score
        end
    end
    if tall and bestW > bestH then bestW, bestH = bestH, bestW end
    return clampDimension(bestW), clampDimension(bestH)
end

local explicitShapes = {
    ["Base.Lighter"] = { width = 1, height = 1 },
    ["Base.LighterDisposable"] = { width = 1, height = 1 },
    ["Base.LighterFluid"] = { width = 1, height = 1 },
    ["Base.LighterBBQ"] = { width = 1, height = 2 },
    ["Base.Lighter_Battery"] = { width = 1, height = 1 },
    ["Base.MagnesiumFirestarter"] = { width = 1, height = 1 },
    ["Base.Matchbox"] = { width = 1, height = 1 },
    ["Base.Matches"] = { width = 1, height = 1 },
    ["Base.DumbBell"] = { width = 2, height = 2 },
    ["Base.DumbBell_Forged"] = { width = 2, height = 2 },
    ["Base.Remote"] = { width = 2, height = 1, stackLimit = 2 },
    ["Base.WalkieTalkie1"] = { width = 1, height = 2 },
    ["Base.WalkieTalkie2"] = { width = 1, height = 2 },
    ["Base.WalkieTalkie3"] = { width = 1, height = 2 },
    ["Base.WalkieTalkie4"] = { width = 1, height = 2 },
    ["Base.WalkieTalkie5"] = { width = 1, height = 2 },
    ["Base.WalkieTalkieMakeShift"] = { width = 1, height = 2 },
    ["Base.Lantern_Propane"] = { width = 1, height = 2 },
    ["Base.Trousers_Denim"] = { width = 1, height = 2 },
    ["Base.Trousers_Denim_Punk"] = { width = 1, height = 2 },
    ["Base.Trousers_JeanBaggy"] = { width = 1, height = 2 },
    ["Base.Trousers_JeanBaggy_Punk"] = { width = 1, height = 2 },
    ["Base.Crisps"] = { width = 1, height = 1, stackLimit = 5 },
    ["Base.Crisps2"] = { width = 1, height = 1, stackLimit = 5 },
    ["Base.Crisps3"] = { width = 1, height = 1, stackLimit = 5 },
    ["Base.Crisps4"] = { width = 1, height = 1, stackLimit = 5 },
    ["Base.CigaretteSingle"] = { width = 1, height = 1, stackLimit = 20 },
    ["Base.CigaretteRolled"] = { width = 1, height = 1, stackLimit = 20 },
    ["Base.CigarettePack"] = { width = 1, height = 1, stackLimit = 5 },
    ["Base.Cigarillo"] = { width = 1, height = 1, stackLimit = 10 },
    ["Base.RippedSheets"] = { width = 1, height = 2, stackLimit = 10 },
    ["Base.RippedSheetsDirty"] = { width = 1, height = 2, stackLimit = 10 },
    ["Base.AlcoholRippedSheets"] = { width = 1, height = 2, stackLimit = 10 },
    ["Base.Marinara"] = { width = 1, height = 1 },
    ["Base.PaintbucketEmpty"] = { width = 2, height = 2 },
    ["Base.PaintBlack"] = { width = 2, height = 2 },
    ["Base.PaintBlue"] = { width = 2, height = 2 },
    ["Base.PaintBrown"] = { width = 2, height = 2 },
    ["Base.PaintCyan"] = { width = 2, height = 2 },
    ["Base.PaintGreen"] = { width = 2, height = 2 },
    ["Base.PaintGrey"] = { width = 2, height = 2 },
    ["Base.PaintLightBlue"] = { width = 2, height = 2 },
    ["Base.PaintLightBrown"] = { width = 2, height = 2 },
    ["Base.PaintOrange"] = { width = 2, height = 2 },
    ["Base.PaintPink"] = { width = 2, height = 2 },
    ["Base.PaintPurple"] = { width = 2, height = 2 },
    ["Base.PaintRed"] = { width = 2, height = 2 },
    ["Base.PaintTurquoise"] = { width = 2, height = 2 },
    ["Base.PaintWhite"] = { width = 2, height = 2 },
    ["Base.PaintYellow"] = { width = 2, height = 2 },
    ["Base.Pillow"] = { width = 3, height = 2 },
    ["Base.Cushion"] = { width = 2, height = 2 },
    ["Base.Log"] = { width = 2, height = 4 },
    ["Base.LogStacks2"] = { width = 3, height = 4 },
    ["Base.LogStacks3"] = { width = 4, height = 4 },
    ["Base.LogStacks4"] = { width = 5, height = 4 },
    ["Base.Plank"] = { width = 1, height = 5, stackLimit = 2 },
    ["Base.Sledgehammer"] = { width = 2, height = 5 },
    ["Base.Sledgehammer2"] = { width = 2, height = 5 },
    ["Base.GuitarAcoustic"] = { width = 2, height = 5 },
    ["Base.GuitarElectricBlack"] = { width = 2, height = 5 },
    ["Base.GuitarElectricBlue"] = { width = 2, height = 5 },
    ["Base.GuitarElectricRed"] = { width = 2, height = 5 },
    ["Base.Saxophone"] = { width = 2, height = 4 },
    ["Base.Trumpet"] = { width = 2, height = 3 },
    ["Base.Trombone"] = { width = 2, height = 4 },
    ["Base.GasCan"] = { width = 2, height = 3 },
    ["Base.PetrolCan"] = { width = 2, height = 3 },
    ["Base.PropaneTank"] = { width = 3, height = 4 },
    ["Base.CarBattery1"] = { width = 2, height = 2 },
    ["Base.CarBattery2"] = { width = 2, height = 2 },
    ["Base.CarBattery3"] = { width = 2, height = 2 },
    ["Base.BucketEmpty"] = { width = 2, height = 2 },
    ["Base.BucketWaterFull"] = { width = 2, height = 2 },
    ["Base.Saucepan"] = { width = 2, height = 2 },
    ["Base.Pot"] = { width = 2, height = 2 },
    -- Vanilla Gather/foraging rewards. TreeBranch2 is technically a weak
    -- HandWeapon, but its unmodified form is primarily a raw wood supply.
    ["Base.Twigs"] = { width = 1, height = 1, stackLimit = 25, category = "Material" },
    ["Base.TreeBranch2"] = { width = 1, height = 2, stackLimit = 5, category = "Material" },
    -- Extensive Health Rework's tree-harvest rewards are granted directly to
    -- the player inventory. Keep their bulk and stacks deterministic in SIO.
    ["ExtensiveHealth.Honeycomb"] = { width = 1, height = 1, stackLimit = 5 },
    ["ExtensiveHealth.Spiderweb"] = { width = 1, height = 1, stackLimit = 20 },
}

local curatedStackLimits = {
    Ammo = 60,
    Ammunition = 60,
    Nails = 100,
    Screws = 100,
    Seeds = 25,
    Seed = 25,
    Material = 20,
    FirstAid = 10,
}

local fullTypeStackLimits = {
    ["Base.Nails"] = 100,
    ["Base.Screws"] = 100,
    ["Base.Paperclip"] = 25,
    ["Base.SafetyPin"] = 25,
    ["Base.Pills"] = 10,
    ["Base.PillsAntiDep"] = 10,
    ["Base.PillsBeta"] = 10,
    ["Base.PillsSleepingTablets"] = 10,
    ["Base.PillsVitamins"] = 10,
}

-- Raw supplies sometimes inherit weapon behavior from vanilla because they
-- can be swung in an emergency.  Material storage may stack these exact raw
-- forms; modified variants and finished weapons remain individual items.
local materialStorageStackLimits = {
    ["Base.RippedSheets"] = 10,
    ["Base.RippedSheetsDirty"] = 10,
    ["Base.AlcoholRippedSheets"] = 10,
    ["Base.DenimStrips"] = 10,
    ["Base.DenimStripsDirty"] = 10,
    ["Base.LeatherStrips"] = 10,
    ["Base.LeatherStripsDirty"] = 10,
    ["Base.Twigs"] = 25,
    ["Base.TreeBranch2"] = 5,
    ["Base.WoodenStick2"] = 10,
    ["Base.Firewood"] = 5,
    ["Base.FirewoodBundle"] = 2,
    ["Base.Log"] = 5,
    ["Base.Plank"] = 4,
    ["Base.Stone2"] = 10,
    ["Base.MetalBar"] = 5,
    ["Base.MetalPipe"] = 5,
    ["Base.ScrapMetal"] = 20,
    ["Base.Clay"] = 20,
    ["Base.Rope"] = 5,
}

for fullType, definition in pairs(explicitShapes) do
    if not SIO.itemShapes[fullType] then
        SIO.registerItemShape(
            fullType,
            definition.width,
            definition.height,
            definition.stackLimit or 1,
            definition.rotatable ~= false,
            { category = definition.category }
        )
    end
end

function ItemRules.getCategory(item)
    if not item then return "Misc" end
    if safeCall(item, "IsInventoryContainer", false) then return "Container" end
    if safeCall(item, "IsClothing", false) then return "Clothing" end
    if safeCall(item, "getFluidContainer", nil) then return "Fluid" end
    if safeCall(item, "IsFood", false) then return "Food" end
    if instanceof and instanceof(item, "HandWeapon") then
        if safeCall(item, "isRanged", false) then return "Ranged" end
        return "Melee"
    end
    if instanceof and instanceof(item, "Moveable") then return "Moveable" end
    local display = safeCall(item, "getDisplayCategory", nil)
    local displayText = display and string.lower(tostring(display)) or ""
    if contains(displayText, "literature", "book", "magazine") then return "Literature" end
    if contains(displayText, "electronics", "electronic") then return "Electronics" end
    if contains(displayText, "tool") then return "Tool" end
    return display and tostring(display) or "Misc"
end

local function calculateWeapon(item, ranged)
    local script = safeCall(item, "getScriptItem", nil)
    local weight = safeCall(script, "getActualWeight", safeCall(item, "getActualWeight", 1))
    if ranged then
        if weight < 2 then return 2, 1 end
        if weight < 3 then return 3, 1 end
        if weight < 4 then return 3, 2 end
        if weight < 5 then return 4, 2 end
        return 5, 2
    end
    if weight < 0.5 then return 1, 1 end
    if weight < 1.6 then return 1, 2 end
    if weight < 2.5 then return 1, 3 end
    if weight < 3.5 then return 1, 4 end
    return 2, 5
end

local function calculateClothing(item, text)
    local script = safeCall(item, "getScriptItem", nil)
    local weight = safeCall(script, "getActualWeight", safeCall(item, "getActualWeight", 1))
    local defense = safeCall(item, "getBulletDefense", 0)
    if contains(text, "sock", "glove", "scarf", "tie", "underwear", "brief", "bra", "hat", "cap", "mask", "glasses") then return 1, 1 end
    if contains(text, "shoe", "boot", "slipper", "trainer") then return 1, 1 end
    if contains(text, "jeans", "trousers_denim", "trousers denim", "trousers_jean") then return 1, 2 end
    if contains(text, "pants", "trouser", "jeans", "short", "skirt") then return 2, 2 end
    if contains(text, "coat", "parka", "fireman", "hazmat") or defense >= 50 or weight >= 3 then return 3, 3 end
    if contains(text, "jacket", "hoodie", "coverall", "overall", "dress") then return 2, 3 end
    if contains(text, "shirt", "sweater", "vest") then return 2, 2 end
    if weight <= 0.5 then return 1, 1 end
    if weight <= 1 then return 1, 2 end
    return 2, 2
end

local function calculateFluid(item)
    local fluid = safeCall(item, "getFluidContainer", nil)
    local capacity = safeCall(fluid, "getCapacity", 0.5)
    return dimensionsForArea(math.max(1, math.pow(capacity, 0.80)), true)
end

local function calculateContainer(item)
    local inventory = safeCall(item, "getInventory", nil)
    local capacity = safeCall(inventory, "getCapacity", 5)
    if capacity <= 3 then return 1, 2 end
    if capacity <= 8 then return 2, 2 end
    if capacity <= 15 then return 3, 3 end
    if capacity <= 22 then return 3, 4 end
    return dimensionsForArea(math.max(12, capacity * 0.60), true)
end

local function calculateFood(item, text, weight)
    if contains(text, "pepper", "salt", "spice", "herb", "berry", "mushroom", "seed", "tea", "coffee", "yeast") then return 1, 1 end
    if contains(text, "watermelon", "pumpkin", "turkey", "ham whole") then return 3, 2 end
    if contains(text, "bread", "baguette") then return 2, 1 end
    if contains(text, "cabbage", "melon", "pineapple", "large fish") then return 2, 2 end
    if contains(text, "pot ", "saucepan", "bowl", "roasting", "baking tray") then return 2, 2 end
    if weight <= 0.6 then return 1, 1 end
    if weight <= 1.2 then return 1, 2 end
    if weight <= 2.5 then return 2, 2 end
    return dimensionsForArea(math.min(12, math.max(4, weight * 2)), true)
end

local function calculateGeneric(item, category, text)
    local script = safeCall(item, "getScriptItem", nil)
    local weight = safeCall(script, "getActualWeight", safeCall(item, "getActualWeight", 0.5))
    if isKeyItem(item) or contains(text, "pepper", "salt", "spice", "paperclip", "needle", "thread", "button", "ring", "earring", "necklace", "creditcard", "credit card") then return 1, 1 end
    if category == "Literature" then
        if contains(text, "newspaper", "magazine", "map", "sheet", "paper") then return 1, 1 end
        if contains(text, "binder", "photo album") then return 2, 2 end
        return 1, 2
    end
    if contains(text, "generator", "mattress", "armchair", "microwave", "television", "tv ", "barbecue", "bbq") then
        return dimensionsForArea(math.max(12, weight * 2.5), false)
    end
    if contains(text, "bucket", "propane tank", "gas can", "petrol can", "toolbox") then return 2, 3 end
    if contains(text, "hammer", "wrench", "screwdriver", "pliers", "flashlight", "torch") then
        if weight <= 1 then return 1, 2 end
        return 1, 3
    end
    if category == "Moveable" then
        return dimensionsForArea(math.max(2, weight * 2 + 2), false)
    end
    if category == "Food" then
        return calculateFood(item, text, weight)
    end
    local fallback = SIO.Settings.unknownItemDefaultSize()
    if not SIO.Settings.smartUnknownSizing() then return fallback, fallback end
    if weight < 1 then return 1, 1 end
    if weight < 2 then return 1, 2 end
    return 2, 2
end

local function stackLimit(item, category)
    if category == "Container" or category == "Clothing" or category == "Melee" or category == "Ranged" or category == "Moveable" or category == "Fluid" then
        return 1
    end
    local fullType = safeCall(item, "getFullType", "")
    local text = itemText(item)
    if isKeyItem(item) or safeCall(item, "IsMap", false) then return 1 end
    if fullTypeStackLimits[fullType] then return fullTypeStackLimits[fullType] end
    local script = safeCall(item, "getScriptItem", nil)
    local scriptLimit = safeCall(script, "getMaxStackSize", 1)
    if scriptLimit and scriptLimit > 1 then return scriptLimit end
    local display = safeCall(item, "getDisplayCategory", nil)
    if display and curatedStackLimits[tostring(display)] then return curatedStackLimits[tostring(display)] end
    local weight = safeCall(script, "getActualWeight", safeCall(item, "getActualWeight", 1))
    if category == "Food" then
        if weight <= 0.2 then return 10 end
        if weight <= 0.5 then return 5 end
        return 1
    end
    if weight <= 0.1 then return 20 end
    if weight <= 0.3 then return 10 end
    return 1
end

function ItemRules.getDefinition(item)
    local fullType = safeCall(item, "getFullType", "")
    local override = SIO.itemShapes[fullType]
    local metadata = Compatibility.getItemMetadata(item) or {}

    local category = (override and override.category) or metadata.category or ItemRules.getCategory(item)
    local text = itemText(item)
    local width, height
    if category == "Ranged" then
        width, height = calculateWeapon(item, true)
    elseif category == "Melee" then
        width, height = calculateWeapon(item, false)
    elseif category == "Clothing" then
        width, height = calculateClothing(item, text)
    elseif category == "Fluid" then
        width, height = calculateFluid(item)
    elseif category == "Container" then
        width, height = calculateContainer(item)
    else
        width, height = calculateGeneric(item, category, text)
    end

    local generatedStackLimit = stackLimit(item, category)
    local hasRegisteredShape = override and override.width and override.height
    local hasMetadataShape = metadata.width and metadata.height
    local source = "inferred"
    if hasRegisteredShape then source = override.source or "registry"
    elseif hasMetadataShape then source = "metadata"
    elseif override or hasEntries(metadata) then source = "inferred+metadata" end

    local knownCategories = {
        container = true, clothing = true, fluid = true, food = true,
        ranged = true, melee = true, moveable = true, literature = true,
        electronics = true, tool = true,
    }
    local confidence = (hasRegisteredShape or hasMetadataShape) and "explicit"
        or (knownCategories[string.lower(tostring(category))] and "high" or "low")
    local rotatable = true
    if metadata.rotatable ~= nil then rotatable = metadata.rotatable end
    if override and override.rotatable ~= nil then rotatable = override.rotatable end

    return {
        width = clampDimension((override and override.width) or metadata.width or width),
        height = clampDimension((override and override.height) or metadata.height or height),
        stackLimit = math.max(1, math.floor((override and override.stackLimit) or metadata.stackLimit or generatedStackLimit)),
        rotatable = rotatable,
        category = category,
        source = source,
        confidence = confidence,
    }
end

function ItemRules.isForagedItem(item)
    if not item then return false end
    local script = safeCall(item, "getScriptItem", nil)
    if safeCall(script, "canBeForaged", false) then return true end
    local herbalistType = string.lower(tostring(safeCall(item, "getHerbalistType", "")))
    if herbalistType ~= "" then return true end
    local foodType = string.lower(tostring(safeCall(item, "getFoodType", "")))
    return foodType == "berry" or foodType == "mushroom" or foodType == "herb"
end

function ItemRules.isForagedFood(item)
    return item ~= nil and safeCall(item, "IsFood", false) and ItemRules.isForagedItem(item)
end

function ItemRules.isMushroom(item)
    if not item or not safeCall(item, "IsFood", false) then return false end
    local herbalistType = string.lower(tostring(safeCall(item, "getHerbalistType", "")))
    if herbalistType == "mushroom" then return true end
    local foodType = string.lower(tostring(safeCall(item, "getFoodType", "")))
    if foodType ~= "mushroom" then return false end
    -- This includes fresh/button and modded mushrooms while excluding prepared
    -- mushroom dishes that happen to retain FoodType=Mushroom.
    local text = itemText(item)
    if contains(text, "soup", "stew", "pizza", "omelette", "omelet", "sauce", "burger") then return false end
    return contains(text, "mushroom") or safeCall(item, "getActualWeight", 1) <= 0.35
end

local function forageStorageStackLimit(item)
    local foodType = string.lower(tostring(safeCall(item, "getFoodType", "")))
    local herbalistType = string.lower(tostring(safeCall(item, "getHerbalistType", "")))
    local weight = safeCall(item, "getActualWeight", 1)
    if foodType == "berry" or foodType == "mushroom" or foodType == "herb"
    or herbalistType == "berry" or herbalistType == "mushroom"
    or weight <= 0.30 then
        return 10
    end
    if weight <= 1.00 then return 5 end
    if weight <= 2.50 then return 3 end
    return 2
end

function ItemRules.isFoodStorageContainer(container)
    if not container then return false end
    local data = safeCall(container, "getModData", nil)
    if data and data.SIOFoodStorage ~= nil then return data.SIOFoodStorage == true end

    local containerType = normalizedText(safeCall(container, "getType", ""))
    if hasFoodStorageToken(containerType) then return true end
    if contains(containerType, "floor", "inventory", "keyring", "key ring") then return false end

    local containingItem = safeCall(container, "getContainingItem", nil)
    if containingItem then
        local itemData = safeCall(containingItem, "getModData", nil)
        if itemData and itemData.SIOFoodStorage ~= nil then return itemData.SIOFoodStorage == true end
        local itemTextValue = normalizedText(
            safeCall(containingItem, "getFullType", ""),
            safeCall(containingItem, "getDisplayName", ""))
        if hasFoodStorageToken(itemTextValue)
        or contains(itemTextValue, "lunchbox", "lunch box", "picnic basket", "food bag") then
            return true
        end
    end

    local parent = safeCall(container, "getParent", nil)
    local parentText = normalizedText(
        safeCall(parent, "getName", ""),
        safeCall(parent, "getObjectName", ""),
        safeCall(parent, "getType", ""))
    local sprite = safeCall(parent, "getSprite", nil)
    local properties = safeCall(sprite, "getProperties", nil)
    local propertyText = normalizedText(
        safeCall(properties, "Val", "", "CustomName"),
        safeCall(properties, "Val", "", "GroupName"),
        safeCall(properties, "Val", "", "Container"))
    if hasFoodStorageToken(parentText .. " " .. propertyText) then return true end

    local square = safeCall(container, "getSourceGrid", nil) or safeCall(parent, "getSquare", nil)
    local room = safeCall(square, "getRoom", nil)
    local roomDef = safeCall(room, "getRoomDef", nil)
    local roomText = normalizedText(
        safeCall(room, "getName", ""),
        safeCall(roomDef, "getName", ""))
    return isGenericStorageType(containerType .. " " .. propertyText) and hasFoodRoomToken(roomText)
end

local function storageDescriptor(container)
    local containingItem = safeCall(container, "getContainingItem", nil)
    local parent = safeCall(container, "getParent", nil)
    local sprite = safeCall(parent, "getSprite", nil)
    local properties = safeCall(sprite, "getProperties", nil)
    local square = safeCall(container, "getSourceGrid", nil) or safeCall(parent, "getSquare", nil)
    local room = safeCall(square, "getRoom", nil)
    local roomDef = safeCall(room, "getRoomDef", nil)
    return normalizedText(
        safeCall(container, "getType", ""),
        safeCall(containingItem, "getFullType", ""),
        safeCall(containingItem, "getDisplayName", ""),
        safeCall(parent, "getName", ""),
        safeCall(parent, "getObjectName", ""),
        safeCall(properties, "Val", "", "CustomName"),
        safeCall(properties, "Val", "", "GroupName"),
        safeCall(properties, "Val", "", "Container"),
        safeCall(room, "getName", ""),
        safeCall(roomDef, "getName", ""))
end

function ItemRules.getStorageProfile(container)
    local data = safeCall(container, "getModData", nil)
    if data and data.SIOStorageProfile then
        local profile = string.lower(tostring(data.SIOStorageProfile))
        return profile == "log" and "logs" or profile
    end
    if ItemRules.isFoodStorageContainer(container) then return "food" end
    local text = storageDescriptor(container)
    if contains(text,
        "logs", "log storage", "logstorage", "log stack", "logstack",
        "log pile", "logpile", "wood pile", "woodpile", "firewood storage") then
        return "logs"
    end
    if contains(text,
        "wood storage", "woodstorage", "wood rack", "woodrack",
        "firewood rack", "firewoodrack", "lumber storage", "timber storage") then
        return "wood"
    end
    if contains(text, "medicine", "medical", "pharmacy", "first aid", "firstaid") then return "medical" end
    if contains(text,
        "crate", "pallet", "hardware", "warehouse", "lumber", "building supplies",
        "metal_shelves", "metal shelves", "tool cabinet", "toolcabinet", "workshop",
        "garage", "shed", "armory", "gun locker", "gunlocker") then
        return "material"
    end
    return "general"
end

local function isCrateStorageContainer(container)
    return contains(storageDescriptor(container), "crate")
end

local function isCupboardStorageContainer(container)
    return Capacity.isWorldStorageContainer(container)
        and contains(storageDescriptor(container), "cupboard")
end

local function capCrateStack(container, limit)
    limit = math.max(1, math.floor(tonumber(limit) or 1))
    if Capacity.isWorldStorageContainer(container) and isCrateStorageContainer(container) then
        return math.min(5, limit)
    end
    return limit
end

function ItemRules.isFloorContainer(container)
    return string.lower(tostring(safeCall(container, "getType", ""))) == "floor"
end

local function isDurableNonStackable(item, definition)
    local category = string.lower(tostring(definition.category or ItemRules.getCategory(item)))
    return category == "container" or category == "clothing" or category == "melee"
        or category == "ranged" or category == "moveable" or category == "fluid"
        or category == "tool" or category == "electronics"
end

function ItemRules.isModdedItem(item)
    if not item then return false end
    local fullType = string.lower(tostring(safeCall(item, "getFullType", "")))
    local moduleName = string.match(fullType, "^([^%.]+)%.")
    if moduleName and moduleName ~= "base" then return true end

    -- Some content mods deliberately add their items to the Base module.  In
    -- that case the source script path is the only useful distinction from a
    -- vanilla item.  Both local and Workshop mods pass through a /mods/ path.
    local script = safeCall(item, "getScriptItem", nil)
    local sourcePath = string.lower(table.concat({
        tostring(safeCall(script, "getFileAbsPath", "")),
        tostring(safeCall(script, "getFileName", "")),
    }, " ")):gsub("\\", "/")
    return contains(sourcePath, "/mods/", "/workshop/content/108600/")
end

local function unpatchedModStackLimit(item, definition)
    if not ItemRules.isModdedItem(item) then return nil end

    local fullType = safeCall(item, "getFullType", "")
    if SIO.itemShapes[fullType] or SIO.carryRules[fullType]
    or hasEntries(Compatibility.getItemMetadata(item)) then
        return nil
    end
    if isKeyItem(item) or safeCall(item, "IsMap", false)
    or isDurableNonStackable(item, definition) then
        return nil
    end

    -- Preserve a larger stack intentionally authored by the content mod.
    -- Otherwise unknown safe items receive the predictable five-item fallback.
    local script = safeCall(item, "getScriptItem", nil)
    local nativeLimit = math.max(1, math.floor(tonumber(safeCall(script, "getMaxStackSize", 1)) or 1))
    return math.max(5, nativeLimit)
end

local function isMaterialSupply(item, definition)
    local category = string.lower(tostring(definition.category or ItemRules.getCategory(item)))
    local display = string.lower(tostring(safeCall(item, "getDisplayCategory", "")))
    if contains(category, "material", "ammo", "ammunition", "component", "craft")
    or contains(display, "material", "ammo", "ammunition", "component", "craft") then
        return true
    end
    local text = itemText(item)
    return contains(text,
        "nail", "screw", "bolt", "washer", "paperclip", "safety pin", "wire",
        "thread", "twine", "rope", "duct tape", "glue", "welding rod", "metal sheet",
        "metal bar", "scrap metal", "electronic scrap", "gunpowder", "charcoal",
        "plank", "log", "firewood", "stone", "branch", "twig", "wooden stick",
        "ripped sheet", "rag", "denim strip", "leather strip", "fabric", "cloth",
        "clay", "cement", "concrete")
end

local function materialStackLimit(item, definition)
    local fullType = safeCall(item, "getFullType", "")
    if materialStorageStackLimits[fullType] then return materialStorageStackLimits[fullType] end
    local registered = math.max(1, tonumber(definition.stackLimit) or 1)
    if registered > 1 then return registered end
    local weight = safeCall(item, "getActualWeight", 1)
    if weight <= 0.10 then return 50 end
    if weight <= 0.30 then return 25 end
    if weight <= 1.00 then return 10 end
    if weight <= 2.00 then return 5 end
    if weight <= 5.00 then return 3 end
    if weight <= 10.00 then return 2 end
    return 1
end

local function isMedicalSupply(item, definition)
    local category = string.lower(tostring(definition.category or ItemRules.getCategory(item)))
    local display = string.lower(tostring(safeCall(item, "getDisplayCategory", "")))
    if contains(category, "firstaid", "first aid", "medical", "medicine", "drug")
    or contains(display, "firstaid", "first aid", "medical", "medicine", "drug") then
        return true
    end
    local text = itemText(item)
    return contains(text,
        "bandage", "bandaid", "gauze", "suture", "splint", "poultice",
        "antibiotic", "antiseptic", "disinfectant", "alcohol wipe", "cotton ball",
        "painkiller", "pain killer", "beta blocker", "sleeping tablet", "vitamin",
        "tweezers", "forceps", "scalpel", "stethoscope", "tongue depressor")
end

local function medicalStackLimit(item, definition)
    local registered = math.max(1, tonumber(definition.stackLimit) or 1)
    local text = itemText(item)
    local inferred
    if contains(text, "pill", "tablet", "capsule", "wipe", "bandaid", "suture needle", "cotton ball") then
        inferred = 20
    elseif contains(text, "bandage", "gauze", "ripped sheet", "poultice") then
        inferred = 10
    else
        local weight = safeCall(item, "getActualWeight", 1)
        if weight <= 0.10 then inferred = 20
        elseif weight <= 0.30 then inferred = 10
        elseif weight <= 1.00 then inferred = 5
        elseif weight <= 2.50 then inferred = 3
        else inferred = 2 end
    end
    return math.max(2, registered, inferred)
end

function ItemRules.isSeedItem(item)
    if not item then return false end
    local fullType = string.lower(tostring(safeCall(item, "getFullType", "")))
    local category = string.lower(tostring(ItemRules.getCategory(item)))
    local displayCategory = string.lower(tostring(safeCall(item, "getDisplayCategory", "")))
    return string.find(fullType, "seed", 1, true) ~= nil
        or string.find(category, "seed", 1, true) ~= nil
        or string.find(displayCategory, "seed", 1, true) ~= nil
end

function ItemRules.getStackLimit(item, container)
    local fullType = safeCall(item, "getFullType", "")
    if ItemRules.isSeedItem(item) then
        -- Seeds are small countable supplies regardless of whether vanilla or
        -- a content mod classifies them as Food, Material, Seed or Seeds.
        -- Keep one predictable limit in player, bag, vehicle, world and floor
        -- grids; stackKey still separates different types and relevant state.
        return 25
    end
    if fullType == "Base.CigaretteSingle" or fullType == "Base.CigaretteRolled" then
        -- Loose manufactured and rolled cigarettes use one universal stack
        -- size, including floors, crates and storage whose normal role would
        -- otherwise reduce or forbid food stacks.
        return 20
    end
    if fullType == "Base.TreeBranch2" then
        -- Gathered, full-condition raw branches may share a carried bulk tile.
        -- Keep world/floor branches separate unless the container is dedicated
        -- wood storage; stackKey still separates damaged/modified branches.
        if ItemRules.isFloorContainer(container) then return 1 end
        local branchProfile = ItemRules.getStorageProfile(container)
        if not Capacity.isWorldStorageContainer(container)
        or branchProfile == "logs" or branchProfile == "wood" then
            return capCrateStack(container, 5)
        end
        return 1
    end
    if isCupboardStorageContainer(container) and safeCall(item, "IsFood", false) then
        return 5
    end
    if ItemRules.isFloorContainer(container) then
        -- Floor piles are presentation groups only; every PZ InventoryItem is
        -- retained individually underneath the tile entry.  A deliberately
        -- high ceiling keeps identical dropped items together without making
        -- the player or ordinary storage grids effectively unlimited.
        local definition = ItemRules.getDefinition(item)
        return math.max(9999, tonumber(definition.stackLimit) or 1)
    end
    if Capacity.isPlayerContainer(container) and ItemRules.isForagedItem(item) then
        return 5
    end
    if ItemRules.isMushroom(item) then
        return capCrateStack(container, ItemRules.isFoodStorageContainer(container) and 10 or 1)
    end
    if ItemRules.isForagedFood(item) and ItemRules.isFoodStorageContainer(container) then
        return capCrateStack(container, forageStorageStackLimit(item))
    end
    local definition = ItemRules.getDefinition(item)
    local profile = ItemRules.getStorageProfile(container)
    local category = string.lower(tostring(definition.category or ItemRules.getCategory(item)))
    local modFallback = unpatchedModStackLimit(item, definition)
    if modFallback then return modFallback end
    if profile == "logs" then
        return safeCall(item, "getFullType", "") == "Base.Log" and 25 or 1
    end
    if profile == "medical" and isMedicalSupply(item, definition) then
        if category == "container" or category == "moveable" then return 1 end
        return capCrateStack(container, medicalStackLimit(item, definition))
    end
    if not Capacity.isWorldStorageContainer(container) then return definition.stackLimit or 1 end

    local materialOverride = materialStorageStackLimits[fullType]
    if profile == "material" and materialOverride then return capCrateStack(container, materialOverride) end
    if isDurableNonStackable(item, definition) then return 1 end
    if profile == "food" then
        return capCrateStack(container, category == "food" and (definition.stackLimit or 1) or 1)
    elseif profile == "material" then
        return capCrateStack(container, isMaterialSupply(item, definition) and materialStackLimit(item, definition) or 1)
    end
    return 1
end

local function exactNumber(value)
    if value == nil then return "" end
    return string.format("%.5f", tonumber(value) or 0)
end

local function foodFreshnessKey(item)
    if safeCall(item, "isRotten", false) then return "rotten" end
    if safeCall(item, "isFresh", false) then return "fresh" end
    return "stale"
end

local function containedInventoryKey(item)
    local inventory = safeCall(item, "getInventory", nil)
    if not inventory then return "" end
    local items = safeCall(inventory, "getItems", nil)
    local count = safeCall(items, "size", 0)
    if count <= 0 then return "contents:empty" end

    -- Filled bags/key rings remain separate even on the floor.  Grouping them
    -- would hide distinct nested inventories behind one popup.  Their item IDs
    -- provide a stable per-save distinction without inspecting/modifying data.
    local ids = {}
    for index = 0, count - 1 do
        local child = safeCall(items, "get", nil, index)
        ids[#ids + 1] = tostring(safeCall(child, "getID", index))
    end
    table.sort(ids)
    return "contents:" .. table.concat(ids, ",")
end

function ItemRules.stackKey(item, container)
    if ItemRules.getStackLimit(item, container) <= 1 then return nil end

    local floorContainer = ItemRules.isFloorContainer(container)

    local ageKey = exactNumber(safeCall(item, "getAge", 0))
    if ItemRules.isForagedFood(item)
    and (ItemRules.isFoodStorageContainer(container) or Capacity.isPlayerContainer(container)) then
        ageKey = foodFreshnessKey(item)
    end

    local itemData = safeCall(item, "getModData", nil) or {}
    local fields = {
        safeCall(item, "getFullType", ""),
        tostring(safeCall(item, "getCondition", 0)),
        exactNumber(safeCall(item, "getUsedDelta", 0)),
        tostring(safeCall(item, "isCooked", false)),
        tostring(safeCall(item, "isBurnt", false)),
        tostring(safeCall(item, "isFrozen", false)),
        tostring(safeCall(item, "getPoisonPower", 0)),
        ageKey,
        tostring(safeCall(item, "getCurrentAmmoCount", -1)),
        tostring(safeCall(item, "isJammed", false)),
        tostring(safeCall(item, "isActivated", false)),
        tostring(safeCall(item, "isFavorite", false)),
        tostring(safeCall(item, "getKeyId", -1)),
        tostring(safeCall(item, "getMapID", "")),
        exactNumber(safeCall(item, "getWetness", 0)),
        exactNumber(safeCall(item, "getBloodLevel", 0)),
        exactNumber(safeCall(item, "getDirtyness", 0)),
        exactNumber(safeCall(item, "getR", 1)),
        exactNumber(safeCall(item, "getG", 1)),
        exactNumber(safeCall(item, "getB", 1)),
        tostring(ItemRules.isLocked(item)),
        tostring(itemData.WFI_identified == true),
        tostring(itemData.WFI_safe == true),
        tostring(itemData.WFI_originalHerbalistType or ""),
        containedInventoryKey(item),
    }

    local fluid = safeCall(item, "getFluidContainer", nil)
    if fluid and safeCall(fluid, "getAmount", 0) > 0 then
        local definition = ItemRules.getDefinition(item)
        local medicalFluid = ItemRules.getStorageProfile(container) == "medical" and isMedicalSupply(item, definition)
        if not medicalFluid and not floorContainer then return nil end
        local primary = safeCall(fluid, "getPrimaryFluid", nil)
        table.insert(fields, exactNumber(safeCall(fluid, "getAmount", 0)))
        table.insert(fields, exactNumber(safeCall(fluid, "getPrimaryFluidAmount", 0)))
        table.insert(fields, exactNumber(safeCall(fluid, "getPoisonRatio", 0)))
        table.insert(fields, tostring(safeCall(primary, "getFluidTypeString", "")))
    end
    if not floorContainer and (safeCall(item, "IsMap", false) or safeCall(item, "IsKeyRing", false)) then return nil end
    return table.concat(fields, "|")
end

function ItemRules.isLocked(item)
    if not item or not item.getModData then return false end
    return item:getModData().SIOLocked == true
end

function ItemRules.setLocked(item, locked)
    if item and item.getModData then item:getModData().SIOLocked = locked == true end
end

function ItemRules.canStack(a, b, container)
    if not a or not b then return false end
    local keyA = ItemRules.stackKey(a, container)
    return keyA ~= nil and keyA == ItemRules.stackKey(b, container)
end

-- Vanilla gives most InventoryItems a condition value, even when condition is
-- not meaningful to the player.  Restrict the condition UI to durable gear.
function ItemRules.getConditionFraction(item)
    if not item then return nil end
    local durable = (instanceof and instanceof(item, "HandWeapon"))
        or safeCall(item, "IsClothing", false)
        or safeCall(item, "IsInventoryContainer", false)
    if not durable then return nil end
    local maximum = safeCall(item, "getConditionMax", 0)
    if maximum <= 0 then return nil end
    return math.max(0, math.min(1, safeCall(item, "getCondition", maximum) / maximum))
end

-- Drainables and fluid containers use a usage bar, without a percentage label.
function ItemRules.getUsageFraction(item)
    if not item then return nil end
    local fluid = safeCall(item, "getFluidContainer", nil)
    if fluid then
        local capacity = safeCall(fluid, "getCapacity", 0)
        if capacity > 0 then
            return math.max(0, math.min(1, safeCall(fluid, "getAmount", 0) / capacity))
        end
    end
    if instanceof and instanceof(item, "DrainableComboItem") then
        return math.max(0, math.min(1, safeCall(item, "getUsedDelta", 1)))
    end
    return nil
end

return ItemRules
