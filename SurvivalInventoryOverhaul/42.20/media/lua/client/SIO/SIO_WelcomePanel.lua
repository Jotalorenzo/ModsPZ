require("ISUI/ISPanel")
require("ISUI/ISButton")
require("ISUI/ISRichTextPanel")

local SIO = require("SIO/SIO_Core")

local WelcomePanel = ISPanel:derive("SIOWelcomePanel")
local pending = {}
local instances = {}

local COLORS = {
    background = { r = 0.035, g = 0.040, b = 0.045, a = 0.98 },
    header = { r = 0.075, g = 0.080, b = 0.085, a = 0.98 },
    border = { r = 0.73, g = 0.43, b = 0.14, a = 0.92 },
    green = { r = 0.30, g = 0.82, b = 0.38, a = 1.0 },
}

local function guideText(tab)
    if tab == "changes" then
        return SIO.formatText(
            "UI_SIO_GuideChangesText",
            "<H1>Version %s<LINE><TEXT>Changes since Workshop version 0.7.5<LINE><LINE><H2>Inventory and equipment<LINE><TEXT>- Player and world grids now use seven columns.<LINE>- Added search, Shift+R sorting, Quick Store and nine Quick Slots.<LINE>- Improved dragging between grids, gear, attachments and the floor.<LINE>- Key rings hold 15 tiles and automatically collect loose keys.<LINE>- Added equipment-layer controls for clothing hidden underneath.<LINE>- Locked items are skipped by bulk actions but remain usable.<LINE>- Added this controls and update guide.<LINE>- Added individual SIO shortcuts to rotating loading-screen tips.<LINE><LINE><H2>Storage and stacking<LINE><TEXT>- World storage uses vanilla capacity rounded to complete rows.<LINE>- Only vehicle storage keeps a weight limit.<LINE>- Corpses reserve enough room for generated clothing.<LINE>- Added sensible food, forage, medical, material and floor stacks.<LINE>- Seeds stack to 25 and cigarettes stack to 20 everywhere.<LINE>- Player forage stacks to 5; log storage stacks logs to 25.<LINE>- Ordinary crates cap compatible stacks at 5.<LINE>- Safe unpatched modded supplies can stack to 5.<LINE><LINE><H2>Balance and compatibility<LINE><TEXT>- Pack Mule gives 25%% carry capacity, not Strength or bulk.<LINE>- Organized and Disorganized affect only the player grid.<LINE>- Added Russian translation and Mod Options support.<LINE>- Added Proximity, Safehouse and Smarter Storage support.<LINE>- Wilderness QoL unknown food shows ? and known poison shows a skull.<LINE><LINE><H2>Important fixes<LINE><TEXT>- Existing overflow remains in temporary red recovery tiles.<LINE>- The floor is now only a last-resort overflow fallback.<LINE>- Fixed large-grid scrolling and misplaced item sprites.<LINE>- Fixed major lag with storage mods and equipped bags.<LINE>- Fixed logs and tall items sometimes being uncarryable.<LINE>- Fixed unnecessary layout movement after equipment changes.<LINE>- Fixed false lock warnings when using locked items.<LINE>- Fixed repeated translation warnings growing console.txt.",
            SIO.RELEASE_VERSION
        )
    end
    return SIO.getText(
        "UI_SIO_GuideFeaturesText",
        "<H1>Inventory controls<LINE><LINE><H2>Move and arrange<LINE><TEXT><RGB:0.96,0.82,0.25>Drag<RGB:0.86,0.88,0.90>: move an item or selection.<LINE><RGB:0.96,0.82,0.25>R<RGB:0.86,0.88,0.90>: rotate the hovered or carried item.<LINE><RGB:0.96,0.82,0.25>Shift + R<RGB:0.86,0.88,0.90>: compact the current grid.<LINE><RGB:0.96,0.82,0.25>Ctrl + drag<RGB:0.86,0.88,0.90>: split one item from a stack.<LINE><RGB:0.96,0.82,0.25>Ctrl + right-click<RGB:0.86,0.88,0.90>: lock or unlock an item.<LINE><LINE><H2>Fast actions<LINE><TEXT><RGB:0.96,0.82,0.25>Double-click<RGB:0.86,0.88,0.90>: transfer or open a container.<LINE><RGB:0.96,0.82,0.25>Shift + click/hover<RGB:0.86,0.88,0.90>: quick move.<LINE><RGB:0.96,0.82,0.25>Alt + click/hover<RGB:0.86,0.88,0.90>: quick equip.<LINE><RGB:0.96,0.82,0.25>Ctrl + click/hover<RGB:0.86,0.88,0.90>: quick consume.<LINE><RGB:0.96,0.82,0.25>Ctrl + F<RGB:0.86,0.88,0.90>: search the open inventory.<LINE><LINE><H2>Useful tools<LINE><TEXT><RGB:0.96,0.82,0.25>Quick Slots 1-9<RGB:0.86,0.88,0.90>: assign from an item's right-click menu.<LINE>Quick Slot keys can be changed in Project Zomboid's Key Bindings.<LINE>Gear opens the equipment doll. Auto configures Auto Loot.<LINE>Quick Store sends items to suitable nearby storage.<LINE><LINE><RGB:0.95,0.28,0.20>Red recovery tiles are temporary overflow.<LINE>Use, equip, drop, or transfer those items to clear the red rows."
    )
end

function WelcomePanel:createChildren()
    local buttonHeight = 28
    self.featuresButton = ISButton:new(14, 54, 178, buttonHeight, SIO.getText("UI_SIO_GuideFeaturesTab", "Controls & Features"), self, WelcomePanel.showFeatures)
    self.featuresButton:initialise()
    self.featuresButton.borderColor = COLORS.border
    self:addChild(self.featuresButton)

    self.changesButton = ISButton:new(198, 54, 150, buttonHeight, SIO.getText("UI_SIO_GuideChangesTab", "What's New"), self, WelcomePanel.showChanges)
    self.changesButton:initialise()
    self.changesButton.borderColor = COLORS.border
    self:addChild(self.changesButton)

    self.content = ISRichTextPanel:new(14, 90, self.width - 28, self.height - 148)
    self.content.background = true
    self.content.backgroundColor = { r = 0.025, g = 0.028, b = 0.032, a = 0.94 }
    self.content.borderColor = { r = 0.25, g = 0.27, b = 0.29, a = 0.80 }
    self.content.autosetheight = false
    self.content.clip = true
    self.content.marginLeft = 18
    self.content.marginRight = 18
    self.content:initialise()
    self.content:instantiate()
    self.content:addScrollBars()
    self:addChild(self.content)

    self.neverButton = ISButton:new(14, self.height - 44, 190, 30, SIO.getText("UI_SIO_GuideNever", "Never show this again"), self, WelcomePanel.disableForever)
    self.neverButton:initialise()
    self.neverButton.borderColor = { r = 0.48, g = 0.18, b = 0.14, a = 0.95 }
    self:addChild(self.neverButton)

    self.closeButton = ISButton:new(self.width - 114, self.height - 44, 100, 30, SIO.getText("UI_SIO_GuideClose", "Close"), self, WelcomePanel.close)
    self.closeButton:initialise()
    self.closeButton.borderColor = COLORS.border
    self:addChild(self.closeButton)

    self:setTab("features")
end

function WelcomePanel:setTab(tab)
    self.activeTab = tab
    self.content:setYScroll(0)
    self.content:setText(guideText(tab))
    self.content:paginate()
    self.featuresButton.backgroundColor = tab == "features"
        and { r = 0.28, g = 0.17, b = 0.07, a = 0.98 }
        or { r = 0.10, g = 0.105, b = 0.11, a = 0.95 }
    self.changesButton.backgroundColor = tab == "changes"
        and { r = 0.28, g = 0.17, b = 0.07, a = 0.98 }
        or { r = 0.10, g = 0.105, b = 0.11, a = 0.95 }
end

function WelcomePanel:showFeatures() self:setTab("features") end
function WelcomePanel:showChanges() self:setTab("changes") end

function WelcomePanel:close()
    instances[self.playerNum] = nil
    self:setVisible(false)
    self:removeFromUIManager()
end

function WelcomePanel:disableForever()
    SIO.ClientSettings.ShowWelcomeGuide = false
    local options = SIO.ModOptions
    local option = options and options.getOption and options:getOption("ShowWelcomeGuide") or nil
    if option and option.setValue then option:setValue(false) end
    if options and options.apply then options:apply() end
    if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then PZAPI.ModOptions:save() end
    self:close()
end

function WelcomePanel:prerender()
    self:drawRect(0, 0, self.width, self.height, COLORS.background.a, COLORS.background.r, COLORS.background.g, COLORS.background.b)
    self:drawRect(0, 0, self.width, 48, COLORS.header.a, COLORS.header.r, COLORS.header.g, COLORS.header.b)
    self:drawRectBorder(0, 0, self.width, self.height, COLORS.border.a, COLORS.border.r, COLORS.border.g, COLORS.border.b)
    self:drawText(SIO.getText("UI_SIO_GuideTitle", "Survival Inventory Overhaul Guide"), 14, 12, 0.96, 0.96, 0.96, 1, UIFont.Medium)
    self:drawTextRight("v" .. SIO.RELEASE_VERSION, self.width - 14, 15, COLORS.green.r, COLORS.green.g, COLORS.green.b, 1, UIFont.Small)
end

function WelcomePanel:new(playerNum)
    local screenWidth, screenHeight = getCore():getScreenWidth(), getCore():getScreenHeight()
    local width = math.min(760, screenWidth - 60)
    local height = math.min(590, screenHeight - 60)
    local object = ISPanel:new(math.floor((screenWidth - width) / 2), math.floor((screenHeight - height) / 2), width, height)
    setmetatable(object, self)
    self.__index = self
    object.playerNum = playerNum or 0
    object.backgroundColor = COLORS.background
    object.borderColor = COLORS.border
    object.moveWithMouse = true
    return object
end

function WelcomePanel.show(playerNum)
    if instances[playerNum] then
        instances[playerNum]:bringToTop()
        return instances[playerNum]
    end
    local panel = WelcomePanel:new(playerNum)
    panel:initialise()
    panel:instantiate()
    panel:addToUIManager()
    if panel.setAlwaysOnTop then panel:setAlwaysOnTop(true) end
    instances[playerNum] = panel
    return panel
end

local function onCreatePlayer(playerNum, player)
    if not player or not SIO.Settings.showWelcomeGuide() then return end
    local data = player:getModData()
    data.SIO = data.SIO or {}
    if data.SIO.guideSeenRelease == SIO.RELEASE_VERSION then return end
    if pending[playerNum] then return end
    pending[playerNum] = 60
end

local function onTick()
    for playerNum, ticks in pairs(pending) do
        ticks = ticks - 1
        if ticks <= 0 then
            pending[playerNum] = nil
            local player = getSpecificPlayer and getSpecificPlayer(playerNum) or nil
            if player and SIO.Settings.showWelcomeGuide() then
                local data = player:getModData()
                data.SIO = data.SIO or {}
                data.SIO.guideSeenRelease = SIO.RELEASE_VERSION
                WelcomePanel.show(playerNum)
            end
        else
            pending[playerNum] = ticks
        end
    end
end

Events.OnCreatePlayer.Add(onCreatePlayer)
Events.OnTick.Add(onTick)

return WelcomePanel
