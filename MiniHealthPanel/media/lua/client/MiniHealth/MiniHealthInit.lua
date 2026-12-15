mhpHandle = nil

local mhpEnabled = true

function onCreatePlayer(idx,player)
	if mhpHandle == nil then
		mhpHandle = ISMiniHealth:new(idx,player,mhpEnabled)
		-- mhpHandle = ISMiniHealth:new()
		mhpHandle:initialize()
		mhpHandle:instantiate()
		mhpHandle:createChildren()
		if mhpEnabled then
			mhpHandle:addToUIManager()
		end
		mhpHandle:initConfig()
		mhpHandle:checkNewResolution()
		mhpHandle:addSettingsPanel()
	elseif mhpHandle:getPlayerIsDead() == true then
		mhpHandle:setPlayer(idx,player)
	end
end

local function onPlayerDeath(player)
	if mhpHandle ~= nil and player == mhpHandle:getPlayer() then
		mhpHandle:setPlayerIsDead(true);
	end
end

local function onSave()
	if mhpHandle ~= nil then
		mhpHandle:writeConfig()
	end
end

local function onResolutionChange()
	if mhpHandle ~= nil then
		mhpHandle:checkNewResolution()
	end
end

Events.OnCreatePlayer.Add(onCreatePlayer)
Events.OnPlayerDeath.Add(onPlayerDeath);
Events.OnSave.Add(onSave);
Events.OnResolutionChange.Add(onResolutionChange)

-- ===== Mod options integration

if ModOptions and ModOptions.getInstance then

	local function onModOptionsApply(optionValues)
		local value = optionValues.settings.options.enable_mini_health
		mhpEnabled = value

		if mhpHandle ~= nil then
			mhpHandle:onModOptionsApply(value)
		end
	end

	local SETTINGS = {

		options_data = {
			enable_mini_health = {
				name = "UI_MiniHealth_Enable",
				default = true,
				OnApplyMainMenu = onModOptionsApply,
				OnApplyInGame = onModOptionsApply,
			}
		},

		mod_id = 'MiniHealth',
		mod_shortname = 'Mini Health Panel',
		mod_fullname = 'Mini Health Panel'
	}

	local optionsInstance = ModOptions:getInstance(SETTINGS)
	ModOptions:loadFile()

	Events.OnPreMapLoad.Add(function() onModOptionsApply({ settings = SETTINGS }) end)

end

-- ===== Native Mod Options integration (PZAPI.ModOptions, built into the
-- game since B41 - no external "ModOptions" framework mod required).
--
-- This exists mainly as a way BACK IN: the "Enable mod" checkbox inside the
-- panel's own settings dropdown removes the whole panel from the UI, gear
-- button included, so there is otherwise no way to re-enable it from
-- inside the game. This entry in the native Options -> Mods menu is always
-- reachable regardless of whether the panel itself is currently visible.
--
-- Both toggles drive the exact same self.enabled / Mini_health_conf.ini
-- state (via mhpHandle:onModOptionsApply), so there is a single source of
-- truth - this is just a second way to flip it.
if PZAPI and PZAPI.ModOptions then

	local nativeOptions = PZAPI.ModOptions:create("MiniHealth", "Mini Health Panel")
	nativeOptions:addTickBox(
		"EnableMiniHealth",
		"Enable mod",
		mhpEnabled,
		"Turn the Mini Health Panel on or off. You can also toggle this from the panel's own settings dropdown (gear icon) while it's visible."
	)

	nativeOptions.apply = function(self)
		local opt = self:getOption("EnableMiniHealth")
		local value = opt and opt:getValue()
		if value == nil then value = true end

		mhpEnabled = value

		if mhpHandle ~= nil then
			mhpHandle:onModOptionsApply(value)
		end
	end

	Events.OnGameStart.Add(function() nativeOptions:apply() end)
	Events.OnMainMenuEnter.Add(function() nativeOptions:apply() end)

end
