-- Game Options > MODS > Viewpoint Blood FX. Values are saved by the game (ModOptions.ini) and pushed to the Java side
-- (BloodFX.set, exposed by the mod's jar) on Accept/Apply and when a game starts.
if not PZAPI or not PZAPI.ModOptions then return end

local options = PZAPI.ModOptions:create("ViewpointBloodFX", "Viewpoint Blood FX")

-- id = the Java field it drives
local SLIDERS = {
    { "minDamage", "Minimum damage", 0, 1, 0.05, 0.15, "Hits below this bleed nothing (shoves do almost no damage)." },
    { "burstsPerHit", "Bursts per hit", 0, 20, 1, 6, "Spray groups thrown on a hit of damage 1; scales with damage." },
    { "dropsPerGiblet", "Droplets per burst", 0, 30, 1, 9, "Drops in each spray group (also used for the game's own blood particles)." },
    { "speed", "Spray speed", 0.5, 10, 0.1, 3.0, "Tiles per second." },
    { "spread", "Spray spread", 0.05, 1.5, 0.05, 0.55, "Width of the spray cone." },
    { "backSpatter", "Back spatter", 0, 0.6, 0.02, 0.18, "Share of drops thrown back toward the attacker." },
    { "size", "Droplet size", 0.3, 3, 0.1, 1.0, nil },
    { "gravity", "Gravity", 2, 20, 0.5, 9.0, "Tiles per second squared." },
    { "streak", "Motion streak", 0, 0.06, 0.002, 0.009, "Seconds of motion blur on each drop." },
    { "mistPerGiblet", "Mist", 0, 5, 0.1, 1.2, "Mist puffs per spray group." },
    { "splatScale", "Splat size", 0.3, 3, 0.1, 1.0, "Size of the splats where drops land." },
    { "dryTime", "Dry time (s)", 2, 120, 1, 40, "Seconds for a splat to dry from red to brown." },
    { "lightGain", "Brightness", 0.05, 3, 0.05, 0.9, "Multiplies the lighting on the blood." },
    { "deathPool", "Death pool size", 0, 3, 0.1, 1.0, "A pool spreads under zombies that die (0 = off)." },
    { "timeScale", "Time scale", 0.05, 1, 0.05, 1.0, "Slow motion for the blood only." },
}
local TICKS = {
    { "enabled", "Enabled", true, nil },
    { "wallRuns", "Drips run down walls", true, nil },
    { "debug", "Log blood particles to console.txt", false, nil },
}

-- Presets: picking one moves the sliders (visible at once); Accept/Apply saves and applies them like any change.
local PRESETS = {
    { name = "Custom" },
    { name = "Realistic", v = { minDamage = 0.3, burstsPerHit = 2, dropsPerGiblet = 6, speed = 2.2, spread = 0.45, backSpatter = 0.08,
        size = 0.8, gravity = 9, streak = 0.006, mistPerGiblet = 0.4, splatScale = 0.8, dryTime = 60, lightGain = 0.9, ["piece.fleshGain"] = 0.9, deathPool = 0.7, wallRuns = true,
        ["gore.enabled"] = true, ["gore.chance"] = 0.1, ["gore.minDamage"] = 1.0, ["gore.spurtTime"] = 2.0, ["gore.spurtStrength"] = 0.6, ["gore.chunks"] = 5, ["fluid.amount"] = 0.8, ["slowmo.chance"] = 0 } },
    { name = "Cinematic", v = { minDamage = 0.2, burstsPerHit = 4, dropsPerGiblet = 8, speed = 3.0, spread = 0.55, backSpatter = 0.15,
        size = 1.0, gravity = 9, streak = 0.009, mistPerGiblet = 1.0, splatScale = 1.0, dryTime = 40, lightGain = 0.9, ["piece.fleshGain"] = 0.9, deathPool = 1.0, wallRuns = true,
        ["gore.enabled"] = true, ["gore.chance"] = 0.3, ["gore.minDamage"] = 0.6, ["gore.spurtTime"] = 3.5, ["gore.spurtStrength"] = 1.0, ["gore.chunks"] = 7, ["fluid.amount"] = 1.0, ["slowmo.chance"] = 0.15 } },
    { name = "Brutal", v = { minDamage = 0.15, burstsPerHit = 8, dropsPerGiblet = 12, speed = 4.0, spread = 0.7, backSpatter = 0.22,
        size = 1.3, gravity = 9, streak = 0.012, mistPerGiblet = 2.0, splatScale = 1.3, dryTime = 45, lightGain = 0.9, ["piece.fleshGain"] = 0.9, deathPool = 1.6, wallRuns = true,
        ["gore.enabled"] = true, ["gore.chance"] = 0.55, ["gore.minDamage"] = 0.4, ["gore.spurtTime"] = 4.5, ["gore.spurtStrength"] = 1.4, ["gore.chunks"] = 9, ["fluid.amount"] = 1.4, ["slowmo.chance"] = 0.3 } },
    { name = "Epic gore", v = { minDamage = 0.05, burstsPerHit = 16, dropsPerGiblet = 20, speed = 6.0, spread = 0.9, backSpatter = 0.3,
        size = 1.8, gravity = 8, streak = 0.02, mistPerGiblet = 4.0, splatScale = 1.9, dryTime = 60, lightGain = 0.9, ["piece.fleshGain"] = 0.9, deathPool = 2.6, wallRuns = true,
        ["gore.enabled"] = true, ["gore.chance"] = 0.9, ["gore.minDamage"] = 0.2, ["gore.spurtTime"] = 6.0, ["gore.spurtStrength"] = 2.0, ["gore.chunks"] = 12, ["fluid.amount"] = 2.0, ["slowmo.chance"] = 0.6 } },
}
local preset = options:addComboBox("preset", "Preset", "From barely-there realism to a slaughterhouse. Moves the sliders below; Accept to keep.")
for i, p in ipairs(PRESETS) do preset:addItem(p.name, i == 3) end
preset.onChange = function(self, index)
    local p = PRESETS[index]
    if not p or not p.v then return end
    for id, value in pairs(p.v) do
        local o = options:getOption(id)
        if o and o.setValue then
            o:setValue(value)
            if o.type == "slider" and o.element and o.element.label then o.element.label:setName(tostring(value)) end
        end
    end
end
options:addSeparator()

options:addTitle("Blood")
for _, t in ipairs(TICKS) do options:addTickBox(t[1], t[2], t[3], t[4]) end
options:addSeparator()
options:addTitle("Spray")
for _, s in ipairs(SLIDERS) do options:addSlider(s[1], s[2], s[3], s[4], s[5], s[6], s[7]) end
options:addSeparator()

local function javaReady() return BloodFX ~= nil and BloodFX.set ~= nil end

-- Dismemberment (Java fields in Gore / GoreGpu, addressed as "gore.x" / "piece.x")
local GORE_SLIDERS = {
    { "gore.chance", "Dismemberment chance", 0, 1, 0.05, 0.3, "Chance that a qualifying hit cuts something off (a third of that on hits that don't kill)." },
    { "gore.minDamage", "Dismemberment minimum damage", 0, 3, 0.05, 0.6, nil },
    { "gore.spurtTime", "Stump bleeding (s)", 0, 10, 0.5, 3.5, "How long a stump spurts." },
    { "gore.spurtStrength", "Stump spurt strength", 0, 3, 0.1, 1.0, nil },
    { "gore.pieceLife", "Severed parts stay (s)", 10, 900, 10, 240, nil },
    { "gore.pieceScale", "Severed part size", 0.5, 2.5, 0.05, 1.2, "Size of cut-off parts relative to the body." },
    { "gore.chunks", "Chunks per burst part", 3, 12, 1, 7, "How many pieces a part bursts into, plus a few loose bits of meat." },
    { "piece.fleshGain", "Severed part brightness", 0.05, 3, 0.05, 0.9, nil },
}
-- Fluid and physics (Java fields in BloodField "fluid.x", Colliders "collide.x", GoreGpu "piece.x")
local FLUID_TICKS = {
    { "fluid.enabled", "Blood flows and pools", true, "Blood on the ground spreads, runs downhill and down stairs, joins nearby pools, stops at walls and drips over edges." },
    { "collide.enabled", "Blood and body parts hit people", true, "Drops stop on (or run down) whoever they hit; zombies and you push and kick severed parts." },
}
local FLUID_SLIDERS = {
    { "fluid.amount", "Pool size", 0.2, 3, 0.1, 1.0, "How much blood a body and each landing drop add to the pools." },
    { "fluid.flow", "Flow speed", 0.2, 2, 0.1, 1.6, nil },
    { "piece.collideTime", "Parts bump into people for (s)", 0, 30, 1, 10, "After this a severed part lies still for good (keeps hordes cheap)." },
}
local SLOWMO_SLIDERS = {
    { "slowmo.chance", "Slow motion chance", 0, 1, 0.05, 0.15, "Chance of slow motion on a kill that cuts something off (single player only)." },
    { "slowmo.scale", "Slow motion speed", 0.1, 0.6, 0.05, 0.25, "How slow the world gets (0.25 = quarter speed)." },
    { "slowmo.hold", "Slow motion duration (s)", 0.3, 4, 0.1, 1.2, "Real seconds at full slow motion." },
    { "slowmo.cooldown", "Slow motion cooldown (s)", 0, 60, 1, 8, "Minimum real seconds between two slow motions." },
    { "slowmo.pitchLow", "Slow motion sound pitch", 0.3, 1, 0.05, 0.6, nil },
}
local SLOWMO_TICKS = {
    { "slowmo.enabled", "Slow motion on dismembering kills", true, nil },
    { "slowmo.pitch", "Pitch the sound down in slow motion", true, nil },
}
local GORE_TICKS = {
    { "gore.enabled", "Dismemberment", true, "Heads, forearms and lower legs can be cut off or burst." },
    { "gore.sharpOnly", "Only axes and blades cut", true, nil },
    { "gore.burst", "Blunt weapons and shotguns burst parts", true, "Bats, hammers, pipes and shotguns blow the part into meat chunks instead of cutting it off." },
    { "gore.aimed", "Aim decides the cut part", true, "The part under your crosshair comes off: heads and lower legs only on the killing blow, nothing on torso hits. Off: a random part." },
    { "piece.flipV", "Flip severed part texture", false, "Tick if severed parts look mis-textured." },
}
options:addTitle("Dismemberment")
for _, t in ipairs(GORE_TICKS) do options:addTickBox(t[1], t[2], t[3], t[4]) end
for _, s in ipairs(GORE_SLIDERS) do options:addSlider(s[1], s[2], s[3], s[4], s[5], s[6], s[7]) end
options:addSeparator()

options:addTitle("Fluid and physics")
for _, t in ipairs(FLUID_TICKS) do options:addTickBox(t[1], t[2], t[3], t[4]) end
for _, s in ipairs(FLUID_SLIDERS) do options:addSlider(s[1], s[2], s[3], s[4], s[5], s[6], s[7]) end
options:addSeparator()

options:addTitle("Slow motion")
for _, t in ipairs(SLOWMO_TICKS) do options:addTickBox(t[1], t[2], t[3], t[4]) end
for _, s in ipairs(SLOWMO_SLIDERS) do options:addSlider(s[1], s[2], s[3], s[4], s[5], s[6], s[7]) end
options:addSeparator()

options:addButton("test", "Test burst in front of the player", "Needs a loaded game with Viewpoint on.", function()
    if javaReady() then print("[BloodFX] " .. tostring(BloodFX.test())) end
end)
options:addButton("clear", "Clean all 3D blood", nil, function()
    if javaReady() then BloodFX.clear() end
end)

function options:apply()
    if not javaReady() then return end
    for _, t in ipairs(TICKS) do BloodFX.set(t[1], self:getOption(t[1]):getValue() and 1 or 0) end
    for _, s in ipairs(SLIDERS) do BloodFX.set(s[1], self:getOption(s[1]):getValue()) end
    for _, t in ipairs(GORE_TICKS) do BloodFX.set(t[1], self:getOption(t[1]):getValue() and 1 or 0) end
    for _, s in ipairs(GORE_SLIDERS) do BloodFX.set(s[1], self:getOption(s[1]):getValue()) end
    for _, t in ipairs(FLUID_TICKS) do BloodFX.set(t[1], self:getOption(t[1]):getValue() and 1 or 0) end
    for _, s in ipairs(FLUID_SLIDERS) do BloodFX.set(s[1], self:getOption(s[1]):getValue()) end
    for _, t in ipairs(SLOWMO_TICKS) do BloodFX.set(t[1], self:getOption(t[1]):getValue() and 1 or 0) end
    for _, s in ipairs(SLOWMO_SLIDERS) do BloodFX.set(s[1], self:getOption(s[1]):getValue()) end
end

Events.OnGameStart.Add(function() options:apply() end)
Events.OnMainMenuEnter.Add(function() options:apply() end)
