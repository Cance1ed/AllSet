local _, G = ...
local Workshop = G.Workshop

-------------------------------------------------------------------------------
--  Config.lua
--  Character settings for All Set's Workshop module
-------------------------------------------------------------------------------
local configFrame
local controls = {}
local recordingKey, poisonKeyButton

local BACKDROP_WIN = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

local IGNORED_KEYS = {
    LSHIFT = true, RSHIFT = true,
    LCTRL = true,  RCTRL = true,
    LALT = true,   RALT = true,
    UNKNOWN = true,
    LeftButton = true, RightButton = true,
}

local function MakeSectionTitle(parent, text, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 18, y)
    fs:SetText("|cff38d9a9" .. text .. "|r")

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 18, y - 16)
    line:SetPoint("TOPRIGHT", -18, y - 16)
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.1)
    return y - 24
end

local function MakeCheckbox(parent, label, key, y)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 16, y)

    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)

    cb:SetScript("OnClick", function(self)
        Workshop.db[key] = self:GetChecked() and true or false
        if Workshop.OnConfigChanged then Workshop:OnConfigChanged() end
    end)

    controls[key] = function()
        cb:SetChecked(Workshop.db[key] and true or false)
    end
    return y - 26
end

local function MakePillButton(parent, width, height, text, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop(BACKDROP_WIN)
    btn:SetBackdropColor(0.14, 0.16, 0.22, 1)
    btn:SetBackdropBorderColor(0.32, 0.36, 0.44, 1)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    btn.label = fs

    btn:SetScript("OnClick", onClick)
    btn.SetSelected = function(self, active)
        if active then
            self:SetBackdropColor(0.22, 0.85, 0.66, 0.28)
            self:SetBackdropBorderColor(0.22, 0.85, 0.66, 0.95)
            self.label:SetTextColor(1, 1, 1)
        else
            self:SetBackdropColor(0.14, 0.16, 0.22, 1)
            self:SetBackdropBorderColor(0.32, 0.36, 0.44, 0.8)
            self.label:SetTextColor(0.75, 0.78, 0.82)
        end
    end
    return btn
end

-- Both recorders use the same input rules, but store independent keys.
local function StopRecording()
    local btn = recordingKey
    if not btn then return end
    recordingKey = nil
    if not InCombatLockdown() then btn:SetPropagateKeyboardInput(true) end
    btn:EnableKeyboard(false)
    btn:SetScript("OnKeyDown", nil)
    controls[btn.setting]()
    if Workshop.RefreshPoisonBatch then Workshop:RefreshPoisonBatch() end
end

local function StartRecording(btn)
    if InCombatLockdown() then Workshop:Print(Workshop.L.ERR_IN_COMBAT) return end
    StopRecording()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus then focus:ClearFocus() end
    recordingKey = btn
    controls[btn.setting]()
    if Workshop.RefreshPoisonBatch then Workshop:RefreshPoisonBatch() end
    btn:EnableKeyboard(true)
    btn:SetPropagateKeyboardInput(false)
    btn:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then StopRecording() return end
        if IGNORED_KEYS[key] then return end
        local prefix = ""
        if IsAltKeyDown() then prefix = prefix .. "ALT-" end
        if IsControlKeyDown() then prefix = prefix .. "CTRL-" end
        if IsShiftKeyDown() then prefix = prefix .. "SHIFT-" end
        Workshop.db[self.setting] = prefix .. key
        StopRecording()
        Workshop:OnConfigChanged()
    end)
end

local function MakeHotkeyRecorder(f, y, setting, caption, hint)
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 20, y - 4)
    label:SetText(caption)
    local btn = MakePillButton(f, 185, 22, "", nil)
    btn.setting = setting
    btn:SetPoint("TOPRIGHT", -20, y)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:EnableKeyboard(false)
    controls[setting] = function()
        local key = Workshop.db[setting]
        local active = key and key ~= "" and key ~= "NONE"
        if recordingKey == btn then
            btn.label:SetText(Workshop.L.CFG_HOTKEY_WAIT)
            btn:SetSelected(true)
        else
            btn.label:SetText(active and key or Workshop.L.CFG_HOTKEY_NONE)
            btn:SetSelected(active)
        end
    end
    btn:SetScript("OnClick", function(self, mouseBtn)
        if mouseBtn == "RightButton" then
            StopRecording()
            Workshop.db[setting] = "NONE"
            Workshop:OnConfigChanged()
        elseif recordingKey == self then
            StopRecording()
        else
            StartRecording(self)
        end
    end)
    local help = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    help:SetPoint("TOPLEFT", 20, y - 26)
    help:SetPoint("RIGHT", -18, 0)
    help:SetJustifyH("LEFT")
    help:SetText(hint)
    return y - 54, btn
end

function Workshop:IsRecordingHotkey()
    return recordingKey ~= nil
end

function Workshop:RecordPoisonKey()
    if not (configFrame and configFrame:IsShown()) then self:ToggleConfig() end
    StartRecording(poisonKeyButton)
end

local function BuildConfigFrame()
    if configFrame then return end
    local L = Workshop.L

    local f = CreateFrame("Frame", "AllSetWorkshopConfigFrame", UIParent, "BackdropTemplate")
    f:SetSize(430, 666)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop(BACKDROP_WIN)
    f:SetBackdropColor(0.07, 0.08, 0.11, 0.96)
    f:SetBackdropBorderColor(0.22, 0.85, 0.66, 0.6)
    f:Hide()
    table.insert(UISpecialFrames, "AllSetWorkshopConfigFrame")

    -- Title & close
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -14)
    title:SetText("|cff38d9a9" .. L.ADDON_TITLE .. "|r |cff868e96v" .. Workshop.VERSION .. "|r")

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", -4, -4)

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subtitle:SetPoint("TOPLEFT", 18, -36)
    subtitle:SetText(L.CFG_SUBTITLE)

    local roleText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    roleText:SetPoint("TOPLEFT", 18, -54)
    controls._role = function()
        if Workshop:HasEnchanting() then
            local count = 0
            for _ in pairs(AllSetDB.workshopBook.learned) do count = count + 1 end
            roleText:SetText(AllSetDB.workshopBook.synced and L.CFG_ENCHANTER:format(count) or L.CFG_NEED_SYNC)
        elseif Workshop:CanPickLock() then
            roleText:SetText(string.format(L.CFG_ROLE_ROGUE, Workshop:GetSpellName(Workshop.SPELL_PICK_LOCK) or "Pick Lock"))
        else
            roleText:SetText(L.CFG_ROLE_OTHER)
        end
    end

    local y = -80

    -- Section: Bag Quick Unlock
    y = MakeSectionTitle(f, L.CFG_SEC_BAG, y)
    y = MakeCheckbox(f, L.CFG_BAG_ENABLED, "bagEnabled", y)

    local modLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    modLabel:SetPoint("TOPLEFT", 20, y - 4)
    modLabel:SetText(L.CFG_BAG_MODIFIER)

    local modBtns = {}
    local mods = {
        { id = "ALT",   label = L.MOD_ALT },
        { id = "CTRL",  label = L.MOD_CTRL },
        { id = "SHIFT", label = L.MOD_SHIFT },
    }
    for i, m in ipairs(mods) do
        local b = MakePillButton(f, 56, 22, m.label, function()
            Workshop.db.bagModifier = m.id
            if Workshop.OnConfigChanged then Workshop:OnConfigChanged() end
        end)
        b:SetPoint("LEFT", modLabel, "RIGHT", 8 + (i - 1) * 62, 0)
        modBtns[m.id] = b
    end
    controls.bagModifier = function()
        for id, b in pairs(modBtns) do
            b:SetSelected(Workshop.db.bagModifier == id)
        end
    end
    y = y - 30

    y = MakeCheckbox(f, L.CFG_BAG_DE, "bagDisenchant", y)
    y = MakeCheckbox(f, L.CFG_BAG_COMPREHEND, "bagComprehend", y)

    y = y - 8

    -- Section: Trade Window Lockpicking
    y = MakeSectionTitle(f, L.CFG_SEC_TRADE, y)
    y = MakeCheckbox(f, L.CFG_TRADE_ENABLED, "tradeEnabled", y)

    f:HookScript("OnHide", StopRecording)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", StopRecording)
    y = MakeHotkeyRecorder(f, y, "tradeHotkey", L.CFG_TRADE_HOTKEY, L.CFG_HOTKEY_HINT)

    y = MakeCheckbox(f, L.CFG_TRADE_SOUND, "soundEnabled", y)
    y = MakeCheckbox(f, L.CFG_AUTO_WHISPER_MIS, "autoWhisperMisplaced", y)
    y = MakeCheckbox(f, L.CFG_AUTO_WHISPER_DON, "autoWhisperDone", y)
    y = MakeCheckbox(f, L.CFG_CUSTOMER_HELPER, "customerHelper", y)
    y = MakeCheckbox(f, L.CFG_TRADE_ENCHANT, "tradeEnchant", y)

    -- Trade slot 7 macro mode toggle
    local modeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    modeLabel:SetPoint("TOPLEFT", 20, y - 4)
    modeLabel:SetText(L.CFG_MACRO_MODE)
    y = y - 24

    local m1Btn = MakePillButton(f, 392, 22, L.CFG_MACRO_M1, function()
        Workshop.db.tradeMacroMode = "CLICKFUNC"
        if Workshop.OnConfigChanged then Workshop:OnConfigChanged() end
    end)
    m1Btn:SetPoint("TOPLEFT", 18, y)
    y = y - 26

    local m2Btn = MakePillButton(f, 392, 22, L.CFG_MACRO_M2, function()
        Workshop.db.tradeMacroMode = "CLICKBTN"
        if Workshop.OnConfigChanged then Workshop:OnConfigChanged() end
    end)
    m2Btn:SetPoint("TOPLEFT", 18, y)

    controls.tradeMacroMode = function()
        m1Btn:SetSelected(Workshop.db.tradeMacroMode ~= "CLICKBTN")
        m2Btn:SetSelected(Workshop.db.tradeMacroMode == "CLICKBTN")
    end

    y = MakeSectionTitle(f, L.CFG_SEC_POISON, y - 34)
    y, poisonKeyButton = MakeHotkeyRecorder(f, y, "poisonHotkey", L.CFG_POISON_HOTKEY, L.CFG_POISON_HINT)

    -- Bottom action buttons
    local resetBtn = MakePillButton(f, 96, 26, L.CFG_RESET, function()
        StopRecording()
        Workshop:ResetDB()
        Workshop:Print(L.CFG_RESET_DONE)
    end)
    resetBtn:SetPoint("BOTTOMLEFT", 18, 14)

    local closeBtn = MakePillButton(f, 84, 26, L.CFG_CLOSE, function()
        f:Hide()
    end)
    closeBtn:SetPoint("BOTTOMRIGHT", -18, 14)
    closeBtn:SetSelected(true)

    configFrame = f
end

function Workshop:RefreshConfigUI()
    if not configFrame then return end
    for _, fn in pairs(controls) do
        fn()
    end
end

function Workshop:OnConfigChanged()
    self:RefreshConfigUI()
    if self.RefreshPoisonBatch then self:RefreshPoisonBatch() end
    if self.HideBagOverlay then self:HideBagOverlay() end
    if TradeFrame and TradeFrame:IsShown() and self.RefreshTradeUI then
        self:RefreshTradeUI()
    end
end

function Workshop:ToggleConfig()
    if not self.active then return end
    if not configFrame then BuildConfigFrame() end
    if configFrame:IsShown() then
        configFrame:Hide()
    else
        self:RefreshConfigUI()
        configFrame:Show()
    end
end
