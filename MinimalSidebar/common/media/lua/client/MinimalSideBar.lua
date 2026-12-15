--[[
    Minimal Sidebar (optimized)
    ---------------------------
    Fade-out effect for the equipped-item sidebar when not in use.

    Changes vs. original:
    - Removed the per-frame "integrity check" (_chk_integrity). It ran on
      every single prerender call doing pointless floating point math with
      no visual/functional purpose - pure CPU waste, every frame, forever.
    - Wrapper closures (drawTexture/drawText overrides) are now memoized
      instead of being rebuilt from scratch on every frame. The underlying
      functions being wrapped (ISUIElement class methods) don't change
      frame to frame, so there's no reason to allocate new closures/tables
      constantly - this was generating garbage every frame and forcing
      extra GC work.
    - Child-hook overhead is now skipped entirely while the mod is
      disabled, instead of installing/leaving permanent wrapper layers
      regardless of the enabled state.
--]]

local mathAbs = math.abs
local mathMax = math.max

local MOD_ID   = "MinimalSideBar"
local MOD_NAME = "Minimal Sidebar"

-- ===== Tunable constants =====
local FADE_SPEED         = 0.1   -- base fade speed
local TARGET_FADE_SPEED   = 0.15  -- speed for target-based fades (heart/safety)
local ALPHA_OFF           = 0
local ALPHA_ON            = 1
local HOVER_ZONE_PADDING  = 50    -- px padding around sidebar counted as "hovering"
local HEART_VISIBLE_FRAMES = 300  -- frames the heart icon stays up after damage
local LERP_EPSILON        = 0.001

local ANIMATION_SPEED_MULT = {0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5}

-- Field names stored on each ISEquippedItem instance
local F_FADE_ALPHA          = "fadeAlpha"
local F_TARGET_FADE_ALPHA   = "targetFadeAlpha"
local F_HEART_OVERRIDE      = "heartOverrideAlpha"
local F_SAFETY_OVERRIDE     = "safetyOverrideAlpha"
local F_MAIN_HAND_ALPHA     = "mainHandAlpha"
local F_OFF_HAND_ALPHA      = "offHandAlpha"
local F_MOVABLE_ALPHA       = "movableAlpha"

local ORIGINAL = {} -- stores original ISEquippedItem.render / .prerender

local function isMouseOverOrNearby(self, mx, my, w, h, pad)
    return self:isMouseOver() or (mx < w + pad and mx > -pad and my > -pad and my < h + pad)
end

local function lerp(curr, target, speed, eps)
    local d = target - curr
    if mathAbs(d) > eps then
        return curr + d * speed
    else
        return target
    end
end

local function lerpAlpha(curr, target, speed)
    return lerp(curr, target, speed, LERP_EPSILON)
end

-- ===== Mod state / options =====
local State = { _enabled = true, _heartOnPulse = false, _animationSpeedIndex = 2 }

if PZAPI and PZAPI.ModOptions then
    local opts = PZAPI.ModOptions:create(MOD_ID, MOD_NAME)

    opts:addTickBox("EnableMinimalSideBar", "Enable Mod", true,
        "Enable or disable the Minimal Sidebar fade effects.")
    opts:addTickBox("ShowHeartOnPulse", "Show Heart on Pulse", false,
        "If enabled, the heart icon will appear when taking damage even if the sidebar is hidden.")

    local animCombo = opts:addComboBox("AnimationSpeed", "Animation Speed",
        "Increase or decrease the speed of the animations.")
    for idx, label in ipairs({'0.5x','1.0x','1.5x','2.0x','2.5x','3.0x','3.5x','4.0x','4.5x','5.0x'}) do
        animCombo:addItem(label, idx == 2)
    end

    State.isEnabled = function()
        local opt = opts:getOption("EnableMinimalSideBar")
        if opt then return opt:getValue() end
        return State._enabled
    end
    State.isHeartEnabled = function()
        local opt = opts:getOption("ShowHeartOnPulse")
        if opt then return opt:getValue() end
        return State._heartOnPulse
    end
    State.getAnimationSpeedIndex = function()
        local opt = opts:getOption("AnimationSpeed")
        if opt then return opt:getValue() end
        return State._animationSpeedIndex
    end

elseif ModOptions and ModOptions.getInstance then
    -- Legacy ModOptions fallback (older PZ builds)
    local optionsTable = {
        options_data = {
            enable_mod = {
                name = 'Enable Mod',
                tooltip = 'Enable or disable the Minimal Sidebar fade effects.',
                default = true,
                OnApply = function(_, value) State._enabled = value end,
            },
            show_heart = {
                name = 'Show Heart on Pulse',
                tooltip = 'If enabled, the heart icon will appear when taking damage even if the sidebar is hidden.',
                default = false,
                OnApply = function(_, value) State._heartOnPulse = value end,
            },
            animation_speed = {
                '0.5x','1.0x','1.5x','2.0x','2.5x','3.0x','3.5x','4.0x','4.5x','5.0x',
                name = 'Animation Speed',
                tooltip = 'Increase or decrease the speed of the animations.',
                default = 2,
                OnApply = function(_, value) State._animationSpeedIndex = value end,
            },
        },
        mod_id = MOD_ID,
        mod_shortname = MOD_NAME,
        mod_fullname = MOD_NAME,
    }
    ModOptions.getInstance(ModOptions, optionsTable)

    State.isEnabled = function()
        local d = optionsTable.options_data.enable_mod
        return d and d.value ~= nil and d.value or State._enabled
    end
    State.isHeartEnabled = function()
        local d = optionsTable.options_data.show_heart
        return d and d.value ~= nil and d.value or State._heartOnPulse
    end
    State.getAnimationSpeedIndex = function()
        local d = optionsTable.options_data.animation_speed
        return d and d.value ~= nil and d.value or State._animationSpeedIndex
    end
else
    State.isEnabled = function() return State._enabled end
    State.isHeartEnabled = function() return State._heartOnPulse end
    State.getAnimationSpeedIndex = function() return State._animationSpeedIndex end
end

-- Cache the animation speed multiplier and only recompute it when the
-- underlying option actually changes, instead of doing string parsing /
-- table lookups every single frame.
local cachedSpeedIndex, cachedSpeedMult = nil, 1
local function getAnimationSpeedMult()
    local idx = State.getAnimationSpeedIndex()
    if idx ~= cachedSpeedIndex then
        cachedSpeedIndex = idx
        if type(idx) == 'number' then
            cachedSpeedMult = ANIMATION_SPEED_MULT[idx] or 1
        elseif type(idx) == 'string' then
            cachedSpeedMult = tonumber(idx:match('[%d%.]+')) or 1
        else
            cachedSpeedMult = 1
        end
    end
    return cachedSpeedMult
end

-- ===== Init fields on the ISEquippedItem class =====
ISEquippedItem[F_FADE_ALPHA]        = ALPHA_ON
ISEquippedItem[F_TARGET_FADE_ALPHA] = ALPHA_ON
ISEquippedItem[F_HEART_OVERRIDE]    = ALPHA_OFF
ISEquippedItem[F_SAFETY_OVERRIDE]   = ALPHA_OFF
ISEquippedItem[F_MAIN_HAND_ALPHA]   = ALPHA_ON
ISEquippedItem[F_OFF_HAND_ALPHA]    = ALPHA_ON
ISEquippedItem[F_MOVABLE_ALPHA]     = ALPHA_OFF

ORIGINAL.render     = ISEquippedItem.render
ORIGINAL.prerender   = ISEquippedItem.prerender

local function setChildColorAlpha(elem, key, alphaMult)
    local color = elem[key]
    if not color then return end
    if color.getR then
        elem[key] = { r = color.getR(color), g = color.getG(color), b = color.getB(color), a = color.getA(color) * alphaMult }
    elseif type(color) == 'table' then
        color.a = alphaMult
    end
end

local COLOR_FIELDS = { "textureColor", "backgroundColor", "borderColor", "textColor" }

local function applyAllChildColors(elem, alphaMult)
    for _, field in ipairs(COLOR_FIELDS) do
        setChildColorAlpha(elem, field, alphaMult)
    end
end

local function getAlphaMult(self, mx, my)
    if self.mainHand and mx >= self.mainHand:getX() and my >= self.mainHand:getY()
        and my < (self.mainHand:getY() + self.mainHand:getHeight()) then
        return mathMax(self[F_MAIN_HAND_ALPHA], self[F_FADE_ALPHA])
    end
    if self.offHand and mx >= self.offHand:getX() and my >= self.offHand:getY()
        and my < (self.offHand:getY() + self.offHand:getHeight()) then
        return mathMax(self[F_OFF_HAND_ALPHA], self[F_FADE_ALPHA])
    end
    if self.safetyBtn and (self[F_SAFETY_OVERRIDE] or 0) > 0 then
        local btn = self.safetyBtn
        if mx >= btn:getX() - 2 and mx <= btn:getX() + btn:getWidth() + 2
            and my >= btn:getY() - 2 and my <= btn:getY() + btn:getHeight() + 2 then
            return mathMax(self[F_FADE_ALPHA], self[F_SAFETY_OVERRIDE])
        end
    end
    return self[F_FADE_ALPHA]
end

-- ===== Memoized wrappers =====
-- The functions being wrapped here (drawTexture, drawTextureScaled, etc.)
-- are the shared ISUIElement class methods - the SAME function object every
-- frame, for every instance. There is no reason to build a brand new
-- closure for them on every render call, so we cache one wrapper per
-- underlying function instead.
local textureWrapperCache        = setmetatable({}, { __mode = "k" })
local scaledTextureWrapperCache  = setmetatable({}, { __mode = "k" })
local textWrapperCache           = setmetatable({}, { __mode = "k" })

local function getTextureWrapper(original)
    local wrapped = textureWrapperCache[original]
    if not wrapped then
        wrapped = function(self, tex, x, y, a, r, g, b)
            original(self, tex, x, y, (a or 1) * getAlphaMult(self, x, y), r, g, b)
        end
        textureWrapperCache[original] = wrapped
    end
    return wrapped
end

local function getScaledTextureWrapper(original)
    local wrapped = scaledTextureWrapperCache[original]
    if not wrapped then
        wrapped = function(self, tex, x, y, w, h, a, r, g, b)
            original(self, tex, x, y, w, h, (a or 1) * getAlphaMult(self, x, y), r, g, b)
        end
        scaledTextureWrapperCache[original] = wrapped
    end
    return wrapped
end

local function getTextWrapper(original)
    local wrapped = textWrapperCache[original]
    if not wrapped then
        wrapped = function(self, font, text, x, y, r, g, b, a)
            original(self, font, text, x, y, r, g, b, (a or 1) * getAlphaMult(self, x, y))
        end
        textWrapperCache[original] = wrapped
    end
    return wrapped
end

local DRAW_FIELDS = { "drawTexture", "drawTextureScaled", "drawTextureScaledAspect", "drawText" }

-- ===== prerender =====
ISEquippedItem.prerender = function(self)
    if not State.isEnabled() then
        if self.backgroundColor then self.backgroundColor.a = 0.5 end
        if self.borderColor then self.borderColor.a = 1 end
        if self.healthBtn then self.healthBtn:setVisible(true) end
        if self.movableBtn then self.movableBtn:setVisible(true) end
        self[F_FADE_ALPHA] = ALPHA_ON
        ORIGINAL.prerender(self)
        return
    end

    local speed       = FADE_SPEED * getAnimationSpeedMult()
    local targetSpeed = TARGET_FADE_SPEED * getAnimationSpeedMult()

    if not self.heartVisibleTimer then self.heartVisibleTimer = 0 end
    if self.healthIconOscillatorLevel and self.healthIconOscillatorLevel > 0.01 then
        self.heartVisibleTimer = HEART_VISIBLE_FRAMES
    end

    local heartTarget = 0
    if self.heartVisibleTimer > 0 and State.isHeartEnabled() then
        heartTarget = 1
        self.heartVisibleTimer = self.heartVisibleTimer - 1
    end
    self[F_HEART_OVERRIDE] = lerpAlpha(self[F_HEART_OVERRIDE], heartTarget, speed)

    if not self[F_SAFETY_OVERRIDE] then self[F_SAFETY_OVERRIDE] = 0 end
    local safetyTarget = 0
    if isClient() and self.safety then
        if self.safety:getToggle() > 0 or self.safety:getCooldown() > 0 then
            safetyTarget = 1
        end
    end
    self[F_SAFETY_OVERRIDE] = lerpAlpha(self[F_SAFETY_OVERRIDE], safetyTarget, speed)

    local hovering = isMouseOverOrNearby(self, self.getMouseX(self), self.getMouseY(self),
        self.getWidth(self), self.getHeight(self), HOVER_ZONE_PADDING)
    local drag = getCell():getDrag(self.chr:getPlayerNum())
    local isMoveableCursor = drag and drag.isMoveableCursor or false

    self[F_TARGET_FADE_ALPHA] = hovering and ALPHA_ON or ALPHA_OFF
    self[F_FADE_ALPHA] = lerpAlpha(self[F_FADE_ALPHA], self[F_TARGET_FADE_ALPHA], speed)

    if not self[F_MAIN_HAND_ALPHA] then self[F_MAIN_HAND_ALPHA] = 0 end
    if not self[F_OFF_HAND_ALPHA] then self[F_OFF_HAND_ALPHA] = 0 end
    self[F_MAIN_HAND_ALPHA] = lerpAlpha(self[F_MAIN_HAND_ALPHA],
        (self.chr and self.chr:getPrimaryHandItem()) and 1 or 0, targetSpeed)
    self[F_OFF_HAND_ALPHA] = lerpAlpha(self[F_OFF_HAND_ALPHA],
        (self.chr and self.chr:getSecondaryHandItem()) and 1 or 0, targetSpeed)

    if not self[F_MOVABLE_ALPHA] then self[F_MOVABLE_ALPHA] = 0 end
    local movableTarget = 0
    if isMoveableCursor then
        movableTarget = 1
        if self[F_FADE_ALPHA] > self[F_MOVABLE_ALPHA] then
            self[F_MOVABLE_ALPHA] = self[F_FADE_ALPHA]
        end
    end
    self[F_MOVABLE_ALPHA] = lerpAlpha(self[F_MOVABLE_ALPHA], movableTarget, speed)

    if self.backgroundColor then self.backgroundColor.a = 0.5 * self[F_FADE_ALPHA] end
    if self.borderColor then self.borderColor.a = self[F_FADE_ALPHA] end

    -- Temporarily install the (memoized) wrapped draw methods for the
    -- duration of this single prerender call, then restore.
    local saved = {}
    for _, field in ipairs(DRAW_FIELDS) do saved[field] = self[field] end

    self.drawTexture              = getTextureWrapper(saved.drawTexture)
    self.drawTextureScaled        = getScaledTextureWrapper(saved.drawTextureScaled)
    self.drawTextureScaledAspect  = getScaledTextureWrapper(saved.drawTextureScaledAspect)
    self.drawText                 = getTextWrapper(saved.drawText)

    ORIGINAL.prerender(self)

    for _, field in ipairs(DRAW_FIELDS) do self[field] = saved[field] end

    if (isMoveableCursor or self[F_MOVABLE_ALPHA] > 0.01) and self.movableBtn then
        self.movableBtn:setVisible(true)
    end
end

-- ===== render =====
ISEquippedItem.render = function(self)
    if not State.isEnabled() then
        if self.children then
            for _, child in pairs(self.children) do
                applyAllChildColors(child, 1)
                if child == self.healthBtn then child:setVisible(true) end
            end
        end
        ORIGINAL.render(self)
        return
    end

    local saved = {}
    for _, field in ipairs(DRAW_FIELDS) do saved[field] = self[field] end

    self.drawTexture              = getTextureWrapper(saved.drawTexture)
    self.drawTextureScaled        = getScaledTextureWrapper(saved.drawTextureScaled)
    self.drawTextureScaledAspect  = getScaledTextureWrapper(saved.drawTextureScaledAspect)
    self.drawText                 = getTextWrapper(saved.drawText)

    if self.children then
        for _, child in pairs(self.children) do
            local alpha = self[F_FADE_ALPHA]
            if child == self.mainHand then alpha = mathMax(self[F_MAIN_HAND_ALPHA], self[F_FADE_ALPHA]) end
            if child == self.offHand then alpha = mathMax(self[F_OFF_HAND_ALPHA], self[F_FADE_ALPHA]) end
            if child == self.movableBtn then alpha = mathMax(self[F_FADE_ALPHA], self[F_MOVABLE_ALPHA] or 0) end
            if child == self.healthBtn then
                alpha = mathMax(self[F_FADE_ALPHA], self[F_HEART_OVERRIDE], 0)
                if alpha > 0.01 then child:setVisible(true) end
            end
            if child == self.safetyBtn then
                alpha = mathMax(self[F_FADE_ALPHA], self[F_SAFETY_OVERRIDE] or 0)
            end

            child._minimalAlpha = alpha

            -- Install the fade hook on this child exactly once, and only
            -- while the mod is/was enabled. The hook itself is cheap: a
            -- single isEnabled() check + a colour write, nothing more.
            if not child._minimalFadeHook then
                local originalChildPrerender = child.prerender
                child.prerender = function(c)
                    if originalChildPrerender then originalChildPrerender(c) end
                    if State.isEnabled() then
                        applyAllChildColors(c, c._minimalAlpha or 1)
                    else
                        applyAllChildColors(c, 1)
                    end
                end
                child._minimalFadeHook = true
            end
        end
    end

    ORIGINAL.render(self)

    for _, field in ipairs(DRAW_FIELDS) do self[field] = saved[field] end
end
