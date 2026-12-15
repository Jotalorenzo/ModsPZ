-- [[ PZ Mod Studio: media/lua/client/TacHold_Options.lua combined from 2 mods so every version takes effect (in load order) ]]

-- [[ From Gael Tactical Hold - High Ready Rework (GaelTacHoldHighReady) ]]
do
TacHold.options = {
    PoseNormal = nil,
    PoseHighReady = nil,
    PoseLowReady = nil,
    PoseGunResting = nil,
    PoseVanilla = nil,
    AutoPose = nil,
    AutoHighReadyRun = nil,
    AutoHighReadySprint = nil,
    KateIdle = nil,
    CycleKey = nil
}

TacHold.initOptions = function()
    local options = PZAPI.ModOptions:create("TacHold", "TacHold")

    -- the 5 stances: the ones ticked here are cycled with the key
    TacHold.options.PoseNormal =
        options:addTickBox("Tactical hold", "Tactical hold", true)

    TacHold.options.PoseHighReady =
        options:addTickBox("HighReady", "HighReady", false)

    TacHold.options.PoseLowReady =
        options:addTickBox("LowReady", "LowReady", false)

    TacHold.options.PoseGunResting =
        options:addTickBox("GunResting", "GunResting", false)

    TacHold.options.PoseVanilla =
        options:addTickBox("Vanilla", "Vanilla", false)

    -- automatic stance by situation (uses any of the 5 stances, ticked or not; the key pauses it for 12 s)
    TacHold.options.AutoPose =
        options:addTickBox("AutoPose", "Auto pose", true,
            "Changes the stance by situation: fence (1 tile) -> HighReady, indoors -> LowReady, "
            .. "zombie close or a shot -> Tactical hold, standing still 7 s -> GunResting, tired -> Vanilla, sleepy / hurt -> GunResting. "
            .. "Running / sprinting: the two options below. The cycle key pauses it for 12 s.")

    -- running: work with or without the Auto pose; with it on they decide what happens while running
    TacHold.options.AutoHighReadyRun =
        options:addTickBox("AutoHighReadyRun", "Run -> HighReady", false,
            "Normal run (not sprint) raises HighReady. Works with the Auto pose on or off.")

    TacHold.options.AutoHighReadySprint =
        options:addTickBox("AutoHighReadySprint", "Sprint -> HighReady", true,
            "Sprint raises HighReady at once. Works with the Auto pose on or off.")

    -- the Kate standing idle (female characters); unticked = the game's own standing idle
    TacHold.options.KateIdle =
        options:addTickBox("KateIdle", "Kate idle (female)", true,
            "Female characters stand in the Kate idle. Untick for the game's own standing idle.")

    TacHold.options.CycleKey =
        options:addKeyBind(
            "Cycle animation Key",
            "Cycle animation Key",
            Keyboard.KEY_U
        )
end

TacHold.initOptions()
end

-- [[ From Tactical Hold Complete [Fork] (TacHoldFork) ]]
do
TacHold = TacHold or {}

local options = PZAPI.ModOptions:create("TacHold", "Tactical hold primary weapon")

TacHold.optionPoseNormal = options:addTickBox("PoseNormal", "Normal Pose", true, "Enable the normal tactical hold pose")
TacHold.optionPoseHighReady = options:addTickBox("PoseHighReady", "High Ready Pose", false, "Enable the high ready tactical hold pose")
TacHold.optionPoseLowReady = options:addTickBox("PoseLowReady", "Low Ready Pose", false, "Enable the low ready tactical hold pose")
TacHold.optionPoseGunResting = options:addTickBox("PoseGunResting", "Gun Resting Pose", false, "Enable the gun resting pose")
TacHold.optionPoseVanilla = options:addTickBox("PoseVanilla", "Vanilla Pose", false, "Enable the vanilla pose")

TacHold.optionCycleKey = options:addKeyBind("TacHoldCycle", "Cycle Tac Hold Pose", Keyboard.KEY_U, "Cycle between the enabled tactical hold poses, for primary and secondary weapons")

TacHold.optionsObject = options
end
