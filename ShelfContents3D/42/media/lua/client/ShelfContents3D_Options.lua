-- Options > Mods > Shelf Contents 3D. The values go to Java (ShelfContents3D_* globals, from the mod's jar).

local Options = {}
Options.OPEN_KEY = 0    -- unbound by default: 86 ("<" key) has no key name in PZ and breaks Options (MainOptions.onKeyboardLayoutChanged)

local function value(id)
    local o = Options.menu
    local option = o ~= nil and o:getOption(id) or nil
    if option == nil then return nil end
    return option:getValue()
end

local function send()
    if Options.menu == nil then return end
    if type(ShelfContents3D_setStayOpen) == "function" then pcall(ShelfContents3D_setStayOpen, value("stayOpen") == true) end
    -- 0.6.2: "Keep furniture open" only holds things open while the open / close key is bound; with no key there
    -- would be no way to close them, so they close as they did before 0.6.1.
    local keyBound = (tonumber(value("openKey")) or Options.OPEN_KEY) ~= 0
    if type(ShelfContents3D_setKeepOpen) == "function" then pcall(ShelfContents3D_setKeepOpen, value("keepOpen") == true and keyBound) end
    if type(ShelfContents3D_setKeyOnly) == "function" then pcall(ShelfContents3D_setKeyOnly, value("keyOnly") == true) end
    if type(ShelfContents3D_setWithInventory) == "function" then pcall(ShelfContents3D_setWithInventory, value("withInventory") ~= false) end
    if type(ShelfContents3D_setFridgeLight) == "function" then pcall(ShelfContents3D_setFridgeLight, value("fridgeLight") ~= false) end
    if type(ShelfContents3D_setBottomUp) == "function" then pcall(ShelfContents3D_setBottomUp, value("bottomUp") ~= false) end
    if type(ShelfContents3D_setVolume) == "function" then pcall(ShelfContents3D_setVolume, tonumber(value("volume")) or 100) end
end

function Options.build()
    if PZAPI == nil or PZAPI.ModOptions == nil or type(PZAPI.ModOptions.create) ~= "function" then return nil end
    if Options.menu ~= nil then return Options.menu end
    local o = PZAPI.ModOptions:create("ShelfContents3D", "Shelf Contents 3D")
    o:addTickBox("stayOpen", "Drawers and doors stay open", false,
        "On: a drawer or door you open stays open until you walk away from the furniture. Off: it closes as soon as you look away.")
    o:addTickBox("keepOpen", "Keep furniture open", false,
        "On: what you open stays open, also when you walk away, until you close it with the open / close key (or reload the game). Needs that key bound; without a key it does nothing.")
    -- plain English label on purpose: Options > Mods finds a key binding by its shown label
    if type(o.addKeyBind) == "function" then
        o:addKeyBind("openKey", "Open / close what you look at", Options.OPEN_KEY,
            "Opens or closes the drawer or door you look at. It stays that way until you press again or walk away.")
    end
    o:addTickBox("keyOnly", "Open only with the key", false,
        "On: drawers and doors no longer open just by looking at them, only with the key above.")
    o:addTickBox("withInventory", "Open with the inventory window", true,
        "On: furniture you open in the loot window (the inventory panel) opens its door, drawer or lid in 3D while the window shows it.")
    o:addTickBox("fridgeLight", "Fridge light and freezer frost", true,
        "On: a running fridge lights up cool white inside when you open it, and a running freezer is lined with frost and ice.")
    o:addTickBox("bottomUp", "Spread items evenly over the shelves", true,
        "On: items are shared out between the top and bottom shelves, each kind on the emptiest one. Off: kinds spread over the shelves from the top down.")
    if type(o.addSlider) == "function" then
        -- no "%" in the label: Options > Mods passes it through getText, a Java formatter (UnknownFormatConversionException)
        o:addSlider("volume", "Sound volume", 0, 100, 5, 100,
            "Volume of the drawer, door, fridge and locker sounds of this mod. 0 turns them off.")
    end
    o.apply = function(self) send() end
    Options.menu = o
    return o
end

Options.build()

local function onKey(key)
    local want = tonumber(value("openKey")) or Options.OPEN_KEY
    if want == 0 or key ~= want or type(ShelfContents3D_toggle) ~= "function" then return end
    local p = getSpecificPlayer and getSpecificPlayer(0) or nil
    if p == nil or p:isDead() then return end
    pcall(ShelfContents3D_toggle)
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function()
        if Options.build() ~= nil and PZAPI.ModOptions.load ~= nil then pcall(PZAPI.ModOptions.load, PZAPI.ModOptions) end
        send()
    end)
end
if Events ~= nil and Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(onKey) end
