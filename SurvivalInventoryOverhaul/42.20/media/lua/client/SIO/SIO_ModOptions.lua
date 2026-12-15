require "PZAPI/ModOptions"

local SIO = require("SIO/SIO_Core")

if not PZAPI or not PZAPI.ModOptions or not PZAPI.ModOptions.create then return end

local options = PZAPI.ModOptions:getOptions("SurvivalInventoryOverhaul")
if not options then
    options = PZAPI.ModOptions:create("SurvivalInventoryOverhaul", "UI_SIO_ModOptionsName")
    options:addDescription("UI_SIO_ModOptionsClientOnly")

    local tileScale = options:addComboBox(
        "TileScalePreset",
        "UI_SIO_ModOptionTileScale",
        "UI_SIO_ModOptionTileScaleTooltip"
    )
    local selectedScale = SIO.Settings.tileScalePreset()
    tileScale:addItem("UI_SIO_ModOptionTileScaleSmall", selectedScale == 1)
    tileScale:addItem("UI_SIO_ModOptionTileScaleMedium", selectedScale == 2)
    tileScale:addItem("UI_SIO_ModOptionTileScaleLarge", selectedScale == 3)

    options:addTickBox(
        "UseCategoryColors",
        "UI_SIO_ModOptionCategoryColors",
        SIO.Settings.useCategoryColors(),
        "UI_SIO_ModOptionCategoryColorsTooltip"
    )
    options:addTickBox(
        "ShowConditionPercent",
        "UI_SIO_ModOptionConditionPercent",
        SIO.Settings.showConditionPercent(),
        "UI_SIO_ModOptionConditionPercentTooltip"
    )
    options:addSlider(
        "EquipmentPanelWidth",
        "UI_SIO_ModOptionEquipmentWidth",
        370, 460, 10,
        SIO.Settings.equipmentPanelWidth(),
        "UI_SIO_ModOptionEquipmentWidthTooltip"
    )
    options:addTickBox(
        "AutoSwap",
        "UI_SIO_ModOptionAutoSwap",
        SIO.Settings.autoSwap(),
        "UI_SIO_ModOptionAutoSwapTooltip"
    )
    options:addTickBox(
        "InventoryOnRight",
        "UI_SIO_ModOptionInventoryOnRight",
        SIO.Settings.inventoryOnRight(),
        "UI_SIO_ModOptionInventoryOnRightTooltip"
    )
    options:addTickBox(
        "ShowEquipmentPanel",
        "UI_SIO_ModOptionShowEquipment",
        SIO.Settings.showEquipmentPanel(),
        "UI_SIO_ModOptionShowEquipmentTooltip"
    )
    options:addTickBox(
        "AllowLockedManualDrag",
        "UI_SIO_ModOptionLockedManualDrag",
        SIO.Settings.allowLockedManualDrag(),
        "UI_SIO_ModOptionLockedManualDragTooltip"
    )
    options:addTickBox(
        "ShowWelcomeGuide",
        "UI_SIO_ModOptionWelcomeGuide",
        SIO.Settings.showWelcomeGuide(),
        "UI_SIO_ModOptionWelcomeGuideTooltip"
    )
end

local function applyPreferences()
    local function value(id, fallback)
        local option = options:getOption(id)
        if not option then return fallback end
        local result = option:getValue()
        if result == nil then return fallback end
        return result
    end

    SIO.ClientSettings.TileScalePreset = value("TileScalePreset", SIO.Settings.tileScalePreset())
    SIO.ClientSettings.UseCategoryColors = value("UseCategoryColors", SIO.Settings.useCategoryColors())
    SIO.ClientSettings.ShowConditionPercent = value("ShowConditionPercent", SIO.Settings.showConditionPercent())
    SIO.ClientSettings.EquipmentPanelWidth = value("EquipmentPanelWidth", SIO.Settings.equipmentPanelWidth())
    SIO.ClientSettings.AutoSwap = value("AutoSwap", SIO.Settings.autoSwap())
    SIO.ClientSettings.InventoryOnRight = value("InventoryOnRight", SIO.Settings.inventoryOnRight())
    SIO.ClientSettings.ShowEquipmentPanel = value("ShowEquipmentPanel", SIO.Settings.showEquipmentPanel())
    SIO.ClientSettings.AllowLockedManualDrag = value("AllowLockedManualDrag", SIO.Settings.allowLockedManualDrag())
    SIO.ClientSettings.ShowWelcomeGuide = value("ShowWelcomeGuide", SIO.Settings.showWelcomeGuide())

    for _, panel in ipairs(SIO.panels or {}) do
        panel.dirty = true
        if panel.setYScroll then panel:setYScroll(0) end
    end
    for _, panel in ipairs(SIO.equipmentPanels or {}) do
        if panel.syncWithInventory then panel:syncWithInventory() end
    end
end

options.apply = applyPreferences
SIO.ModOptions = options

applyPreferences()
if Events and Events.OnGameStart then Events.OnGameStart.Add(applyPreferences) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(applyPreferences) end

return options
