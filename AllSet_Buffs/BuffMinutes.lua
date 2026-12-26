local G = AllSetCore
local enabled = false
local function weakKeys() return setmetatable({}, {__mode="k"}) end
local hooked = weakKeys()

local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Only the stock player's buff buttons. Let Blizzard handle the font, color,
-- visibility and expiry animation, then replace an actual hour label.
local function stockDuration(button, seconds)
    if not enabled then return end
    if type(seconds)=="nil" then seconds=button.timeLeft end
    seconds = readable(seconds)
    if type(seconds) ~= "number" or seconds < 3600 or button.isExample
        or readable(button.auraType) ~= "Buff" then return end
    local label = button.Duration
    if not label:IsShown() then return end
    local text = readable(label:GetText())
    if type(text) ~= "string" then return end
    local state = hooked[button]
    local remaining = math.ceil(seconds/60)
    if text == state.rendered then text = state.original end
    if state.original == text and state.remaining == remaining then
        label:SetText(state.rendered)
        return
    end
    local unit = text:match("^%s*%d+%s*(%S+)%s*$")
    if unit ~= "h" and unit ~= "H" and unit ~= "小时" and unit ~= "小時" then return end
    state.original, state.remaining, state.rendered = text, remaining, remaining.."m"
    label:SetText(state.rendered)
end

local function applyStock(onlyNew)
    local buttons=BuffFrame and BuffFrame.auraFrames
    if not buttons then return end
    for _,button in pairs(buttons) do
        if (not onlyNew or not hooked[button]) and type(button)=="table"
            and not (button.IsForbidden and button:IsForbidden())
            and button.Duration and type(button.UpdateDuration) == "function" then
            if enabled and not hooked[button] then
                hooksecurefunc(button, "UpdateDuration", stockDuration)
                hooked[button] = {}
            end
            local state = hooked[button]
            if state and state.rendered and readable(button.Duration:GetText()) == state.rendered then
                button.Duration:SetText(state.original)
            end
            if enabled then stockDuration(button,button.timeLeft) end
        end
    end
end

-- EUI delegates the countdown to WoW. Use a private formatter for the default
-- buff bar, never alter the formatter shared with other bars and unit frames.
local formats = {}
local function minuteFormat(style)
    local rounding = Enum.NumericRuleFormatRounding
    local floorSeconds = EllesmereUIDB and EllesmereUIDB.timerSecondsDown == true
    local suffix = style.durationShowSeconds and "s" or ""
    local function threshold(value, cap)
        return math.min(cap,math.max(0,math.floor((tonumber(value) or 0)+.5)))
    end
    local clock = threshold(style.durationPrecisionThreshold,5400)
    local decimal = threshold(style.durationDecimalThreshold,59)
    local key = ("%s:%d:%d:%s"):format(suffix,clock,decimal,tostring(floorSeconds))
    if formats[key] then return formats[key] end
    local rules = {}
    if decimal > 0 then
        rules[1] = {threshold=0,format="%.1f"..suffix,rounding=rounding.Nearest}
    end
    local round = floorSeconds and rounding.Down or rounding.Up
    rules[#rules+1] = {threshold=decimal,format="%d"..suffix,step=1,rounding=round}
    if clock > 60 then
        rules[#rules+1] = {threshold=60,format="%d:%02d",step=1,rounding=round,
            components={{div=60},{mod=60}}}
    end
    -- Extend the minute band up to the existing 36-hour day boundary.
    rules[#rules+1] = {threshold=clock > 60 and clock+1 or 90,format="%dm",
        step=60,rounding=rounding.Up,components={{div=60}}}
    rules[#rules+1] = {threshold=36*3600+1,format="%dd",
        step=86400,rounding=rounding.Up,components={{div=86400}}}
    local fmt = C_StringUtil.CreateNumericRuleFormatter()
    fmt:SetBreakpoints(rules)
    formats[key] = fmt
    return fmt
end

local watched, changed, creating = weakKeys(), weakKeys(), weakKeys()
local kit
local function buffStyle(key)
    return type(key)=="string" and (key=="playerAuraBars_buffs" or key:match("^playerAuraBars_buffs:sz%d+$"))
end

local function bind(button,d,style)
    if not kit.CanTouchButton(button) then
        kit.DeferRestyle(d.styleKey)
        return
    end
    local fmt
    if enabled then
        fmt = minuteFormat(style)
    else
        fmt = style.durationFormatter or kit.GetDurationFormatter(style.durationShowSeconds,
            style.durationPrecisionThreshold,style.durationDecimalThreshold)
    end
    local opts = kit.BuildDurationTextOpts(fmt,style.durationColorCurve,style.durationUpdateInterval)
    button:SetDurationText(d.duration,opts)
    changed[button] = enabled or nil
end

local function styled(button,d,style)
    if not enabled and not changed[button] then return end
    if not d.akGroup or not d.duration or not buffStyle(d.styleKey) then return end
    -- At creation, EUI registers the original duration *after* applying the
    -- style. On later style changes the original registration has already run.
    if d.durationFmtS == nil then
        creating[button] = d
    else
        pcall(bind,button,d,style)
    end
end

local function watchStyle(key)
    if not buffStyle(key) or (not enabled and not next(changed)) then return end
    local style = kit.styles[key]
    if style and not watched[style] and type(style.applyExtra)=="function" then
        hooksecurefunc(style,"applyExtra",styled)
        watched[style] = true
    end
end

local function applyEUI()
    local ak = EllesmereUI and EllesmereUI.AuraKit
    if not (ak and ak.styles and ak.RestyleSoon and ak.MakeInitializer and ak.SetDurationTextSafe
        and ak.BuildDurationTextOpts and ak.GetDurationFormatter and ak.CanTouchButton and ak.DeferRestyle
        and C_StringUtil and C_StringUtil.CreateNumericRuleFormatter and Enum and Enum.NumericRuleFormatRounding) then return end
    if kit ~= ak then
        if not enabled then return end
        kit = ak
        hooksecurefunc(ak,"MakeInitializer",watchStyle)
        hooksecurefunc(ak,"RestyleSoon",watchStyle)
        hooksecurefunc(ak,"SetDurationTextSafe",function(button)
            local d = creating[button]
            if not d then return end
            creating[button] = nil
            if enabled then pcall(bind,button,d,ak.styles[d.styleKey]) end
        end)
    end
    for key in pairs(ak.styles) do
        if buffStyle(key) then
            watchStyle(key)
            ak.RestyleSoon(key)
        end
    end
end

-- Stock aura buttons may be allocated after login. Coalesce bursts, skip
-- already hooked buttons, and rebind EUI only on load/world transitions.
local watcher,pending,needStyles
local function catchUp()
    pending=nil
    if not enabled then return end
    if InCombatLockdown and InCombatLockdown() then return end
    applyStock(true)
    if needStyles then needStyles=nil;applyEUI() end
end
local function onEvent(_,event,arg)
    if not enabled then return end
    if event=="ADDON_LOADED" and arg~="EllesmereUI" and arg~="EllesmereUIUnitFrames"
        and arg~="Blizzard_BuffFrame" and arg~="Blizzard_BuffFrameUI" then return end
    if event=="ADDON_LOADED" or event=="PLAYER_ENTERING_WORLD" then needStyles=true end
    if pending or (InCombatLockdown and InCombatLockdown()) then return end
    pending=true
    if C_Timer and C_Timer.After then C_Timer.After(.12,catchUp) else catchUp() end
end

function G.ApplyBuffMinutes()
    local on = AllSetDB and AllSetDB.buffMinutes == true and (not G.IsModuleEnabled or G.IsModuleEnabled("buffs"))
    if not on and not enabled then return end
    enabled = on
    if not watcher then
        watcher=CreateFrame("Frame")
        watcher:SetScript("OnEvent",onEvent)
    end
    watcher:UnregisterAllEvents()
    needStyles=nil
    if enabled then
        watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
        watcher:RegisterEvent("ADDON_LOADED")
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        watcher:RegisterUnitEvent("UNIT_AURA","player")
    end
    applyStock()
    applyEUI()
end
