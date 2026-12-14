local _, G = ...
local Workshop, UI = G.Workshop, G.UI
local L = Workshop.L
local content, recording, resetPending, resetDone
local controls = {}
-- The bag modifier belongs to both modules. Other controls have one owner.
local owner = {
    bagDisenchant = "professionsActive", disenchantModifier = "professionsActive",
    tradeEnchant = "professionsActive", tradeEnabled = "classesActive",
    tradeHotkey = "classesActive", tradeMacroMode = "classesActive",
    customerHelper = "classesActive", poisonHotkey = "classesActive",
    soundEnabled = "classesActive", autoWhisperMisplaced = "classesActive",
    autoWhisperDone = "classesActive", tradeGifts = "classesActive",
}
local IGNORE = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
    LALT = true, RALT = true, UNKNOWN = true, LeftButton = true, RightButton = true,
}

-- Buttons, fonts, surfaces and separators all participate in UI.RefreshTheme.
local function Text(parent, size, value, muted)
    local label
    if muted then
        label = UI.MakeLabel(parent, size, 0.72, 0.78, 0.84)
    else
        label = UI.MakeLabel(parent, size, 1, 1, 1)
    end
    label:SetText(value)
    label:SetJustifyH("LEFT")
    return label
end

local function Button(parent, width, caption, action)
    local b = UI.MakeButton(parent, width, 28, caption, "default")
    b:SetScript("OnClick", action)
    return b
end

-- All Set keeps at least 972 x 524 logical units for its body, including
-- beside the auction house. Anchor the column split to the body midpoint.
local function Section(right, y, height, title)
    local card = UI.MakeGlassCard(content)
    card:SetPoint("TOPLEFT", content, right and "TOP" or "TOPLEFT", right and 5 or 0, -y)
    if height then
        card:SetPoint("BOTTOMRIGHT", content, right and "TOPRIGHT" or "TOP", right and 0 or -5, -y - height)
    else
        card:SetPoint("BOTTOMRIGHT", content, right and "BOTTOMRIGHT" or "BOTTOM", right and 0 or -5, 0)
    end
    UI.MakeSectionTitle(card, 18, -13, title)
    local rule = UI.MakeGlowRule(card, 100, 0.55)
    rule:SetPoint("TOPLEFT", 18, -35)
    rule:SetPoint("TOPRIGHT", -18, -35)
    local status = Text(card, 12, "", true)
    status:SetPoint("TOPRIGHT", -18, -13)
    card.status = status
    return card
end

local function Row(parent, key, y, label, hint, reserved, dependency)
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, -y)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, -y)
    row:SetHeight(46)
    local name = Text(row, 13, label)
    name:SetPoint("TOPLEFT", 0, hint and -4 or -15)
    name:SetPoint("TOPRIGHT", -reserved, hint and -4 or -15)
    name:SetWordWrap(false)
    if hint then
        local note = Text(row, 12, hint, true)
        note:SetPoint("TOPLEFT", 0, -22)
        note:SetPoint("TOPRIGHT", -reserved, -22)
        note:SetWordWrap(true)
        row.note = note
    end
    row.dependency = dependency
    controls[key] = row
    return row
end

local function RefreshBindings()
    if Workshop.classesActive then Workshop:RefreshPoisonBatch() end
    if TradeFrame and TradeFrame:IsShown() then Workshop:RefreshTradeUI() end
end

local function StopRecording()
    if not recording then return end
    local b = recording
    recording = nil
    if not InCombatLockdown() then b:SetPropagateKeyboardInput(true) end
    b:EnableKeyboard(false)
    b:SetScript("OnKeyDown", nil)
    Workshop:RefreshConfigUI()
    RefreshBindings()
end

local function Save(key, value)
    if not Workshop.active or (owner[key] and not Workshop[owner[key]]) then return end
    StopRecording()
    resetPending, resetDone = false, false
    Workshop.db[key] = value
    Workshop:OnConfigChanged()
end

local function StartRecording(b)
    if InCombatLockdown() then Workshop:Print(L.ERR_IN_COMBAT) return end
    if not b:IsVisible() or not b:IsEnabled() then return end
    StopRecording()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus then focus:ClearFocus() end
    resetPending, resetDone, recording = false, false, b
    Workshop:RefreshConfigUI()
    RefreshBindings()
    b:EnableKeyboard(true)
    b:SetPropagateKeyboardInput(false)
    b:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then StopRecording() return end
        if IGNORE[key] then return end
        local prefix = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
            .. (IsShiftKeyDown() and "SHIFT-" or "")
        Save(self.setting, prefix .. key)
    end)
end

local function Toggle(parent, key, y, label, hint, dependency)
    local row = Row(parent, key, y, label, hint, 48, dependency)
    local sw = UI.MakeSwitch(row, function(value) Save(key, value) end)
    sw:SetPoint("RIGHT", 0, 0)
    row:SetScript("OnClick", function() sw:Click() end)
    row.update = function(value, enabled)
        sw:SetEnabled(enabled)
        if sw._checked ~= value then sw:SetChecked(value, false) end
    end
end

local function Choices(parent, key, y, label, hint, choices, dependency)
    local row = Row(parent, key, y, label, hint, 204, dependency)
    local width = (194 - (#choices - 1) * 4) / #choices
    local buttons = {}
    for i, option in ipairs(choices) do
        local value = option[1]
        local b = Button(row, width, option[2], function() Save(key, value) end)
        b:SetPoint("RIGHT", row, "RIGHT", (i - #choices) * (width + 4), 0)
        buttons[value] = b
    end
    row.update = function(value, enabled)
        for id, b in pairs(buttons) do
            b:SetEnabled(enabled)
            b:SetKind(id == value and "primary" or "default")
        end
    end
end

local function Hotkey(parent, key, y, label, hint, dependency)
    local row = Row(parent, key, y, label, hint, 204, dependency)
    local clear = Button(row, 50, L.CFG_CLEAR, function() Save(key, "NONE") end)
    clear:SetPoint("RIGHT", 0, 0)
    local b = Button(row, 138, "", function(self, mouse)
        if mouse == "RightButton" then Save(key, "NONE")
        elseif recording == self then StopRecording()
        else StartRecording(self) end
    end)
    b:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:EnableKeyboard(false)
    b.setting, b._tipTitle, b._tipBody = key, label, L.CFG_HOTKEY_TIP
    row.binding = b
    row.update = function(value, enabled)
        local bound = value and value ~= "" and value ~= "NONE"
        row.note:SetText(recording == b and L.CFG_HOTKEY_RECORD or hint)
        b.label:SetText(recording == b and L.CFG_HOTKEY_WAIT or bound and value or L.CFG_HOTKEY_NONE)
        b:SetKind(recording == b and "primary" or "default")
        b:SetEnabled(enabled)
        clear:SetEnabled(enabled and bound)
    end
end

local function Header(back)
    local previous = Button(content, 112, L.CFG_BACK, back)
    previous:SetPoint("TOPLEFT", 0, -6)
    local title = Text(content, 16, L.CFG_TITLE)
    UI.RegisterTitle(title, false)
    title:SetPoint("LEFT", previous, "RIGHT", 16, 0)
    local note = Text(content, 12, L.CFG_SAVE, true)
    note:SetPoint("LEFT", title, "RIGHT", 12, 0)

    local reset = Button(content, 120, L.CFG_RESET, function()
        StopRecording()
        if resetPending then
            resetPending, resetDone = false, true
            Workshop:ResetDB()
        else
            resetPending, resetDone = true, false
            Workshop:RefreshConfigUI()
        end
    end)
    reset:SetPoint("TOPRIGHT", 0, -6)
    local check = Button(content, 164, Workshop.ConflictText.check, function()
        if InCombatLockdown() then Workshop:Print(L.ERR_IN_COMBAT) return end
        Workshop:CheckConflicts(true)
    end)
    check:SetPoint("RIGHT", reset, "LEFT", -8, 0)
    check._tipAnchor = "ANCHOR_BOTTOM"
    check._tooltipFn = function(tooltip) Workshop:ShowConflictReport(tooltip) end
    Workshop.conflictButton = check
    local cancel = Button(content, 76, L.CFG_CANCEL, function()
        resetPending = false
        Workshop:RefreshConfigUI()
    end)
    cancel:SetPoint("RIGHT", reset, "LEFT", -6, 0)
    local question = Text(content, 13, L.CFG_RESET_ASK)
    question:SetPoint("RIGHT", cancel, "LEFT", -12, 0)
    content.updateHeader = function()
        check:SetShown(not resetPending)
        cancel:SetShown(resetPending == true)
        question:SetShown(resetPending == true)
        note:SetText(resetDone and L.CFG_RESET_DONE or L.CFG_SAVE)
        note:SetShown(not resetPending)
        reset:SetKind(resetPending and "danger" or "subtle")
        reset.label:SetText(resetPending and L.CFG_RESET_YES or L.CFG_RESET)
    end
end

function Workshop:BuildSettings(page, back)
    content = CreateFrame("Frame", nil, page)
    content:SetAllPoints()
    content:RegisterEvent("PLAYER_REGEN_DISABLED")
    content:SetScript("OnEvent", StopRecording)
    content:SetScript("OnHide", function()
        resetPending, resetDone = false, false
        StopRecording()
    end)
    Header(back)

    local bag = Section(false, 46, 240, L.CFG_SEC_BAG)
    Toggle(bag, "bagEnabled", 41, L.CFG_BAG_ENABLED, L.CFG_BAG_HINT)
    Choices(bag, "bagModifier", 89, L.CFG_BAG_MODIFIER, L.CFG_MOD_HINT,
        { {"ALT", L.MOD_ALT}, {"CTRL", L.MOD_CTRL}, {"SHIFT", L.MOD_SHIFT} }, "bagEnabled")
    Toggle(bag, "bagDisenchant", 137, L.CFG_BAG_DE, L.CFG_BAG_DE_HINT, "bagEnabled")
    Choices(bag, "disenchantModifier", 185, L.CFG_DE_KEY, L.CFG_DE_FOLLOW,
        { {"FOLLOW", L.CFG_FOLLOW}, {"ALT", L.MOD_ALT}, {"CTRL", L.MOD_CTRL}, {"SHIFT", L.MOD_SHIFT} },
        "bagDisenchant")

    local trade = Section(true, 46, 240, L.CFG_SEC_TRADE)
    Toggle(trade, "tradeEnabled", 41, L.CFG_TRADE_ENABLED, L.CFG_TRADE_HINT)
    Hotkey(trade, "tradeHotkey", 89, L.CFG_TRADE_HOTKEY, L.CFG_HOTKEY_HINT, "tradeEnabled")
    Choices(trade, "tradeMacroMode", 137, L.CFG_MACRO_MODE, L.CFG_MACRO_HINT,
        { {"CLICKFUNC", L.CFG_MACRO_M1}, {"CLICKBTN", L.CFG_MACRO_M2} }, "tradeEnabled")
    Toggle(trade, "customerHelper", 185, L.CFG_CUSTOMER_HELPER, L.CFG_CUSTOMER_HINT)

    local ench = Section(false, 296, 109, L.CFG_SEC_ENCHANT)
    Toggle(ench, "tradeEnchant", 48, L.CFG_TRADE_ENCHANT, L.CFG_ENCHANT_HINT)
    local role = select(2, UnitClass("player"))
    local gifts = role == "MAGE" or role == "WARLOCK"
    local zh = GetLocale():match("^zh")
    local title = role == "MAGE" and (zh and "法师补给" or "Mage water") or (zh and "术士补给" or "Healthstones")
    local poison = Section(false, 415, nil, gifts and title or L.CFG_SEC_POISON)
    Hotkey(poison, "poisonHotkey", 48, L.CFG_POISON_HOTKEY, L.CFG_POISON_HINT)
    local giftLabel = role == "MAGE" and (zh and "交易发水" or "Offer water") or (zh and "交易发糖" or "Offer stones")
    local tip = zh and "按对方等级选档，点击后放入交易栏。" or "Choose the best usable rank for the recipient."
    Toggle(poison, "tradeGifts", 48, giftLabel, tip)
    controls.tradeGifts:SetShown(gifts)
    controls.poisonHotkey:SetShown(not gifts)
    if gifts then
        local prep = Button(poison, 98, zh and "提前制作" or "Prepare", function()
            if Workshop.classesActive then Workshop.Gifts.OpenPrep() end
        end)
        prep:SetPoint("TOPRIGHT", -14, -4)
        prep._tipTitle = role == "MAGE" and "/prep water" or "/prep stone"
        prep._tipBody = zh and "选择友方玩家可按其等级制作，无目标时按自己等级制作。" or "Target a friendly player or prepare for yourself."
        content.prep = prep
    end

    local alerts = Section(true, 296, nil, L.CFG_SEC_ALERTS)
    Toggle(alerts, "soundEnabled", 48, L.CFG_TRADE_SOUND, L.CFG_SOUND_HINT)
    Toggle(alerts, "autoWhisperMisplaced", 108, L.CFG_AUTO_WHISPER_MIS, L.CFG_MIS_HINT, "tradeEnabled")
    Toggle(alerts, "autoWhisperDone", 168, L.CFG_AUTO_WHISPER_DON, L.CFG_DONE_HINT, "tradeEnabled")
    content.trade, content.enchant, content.poison, content.alerts = trade, ench, poison, alerts
    return content
end

function Workshop:RefreshConfigUI()
    if not content or not content:IsShown() then return end
    if recording and not self.classesActive then StopRecording() end
    content.updateHeader()
    self:CheckConflicts()
    local classes, professions = self.classesActive, self.professionsActive
    controls.bagEnabled.note:SetText(not classes and L.CFG_PROFESSION_BAG
        or not professions and L.CFG_CLASS_BAG or L.CFG_BAG_HINT)
    controls.bagDisenchant.note:SetText(professions and L.CFG_BAG_DE_HINT or L.CFG_PROFESSIONS_OFF)
    controls.bagModifier.note:SetText(L.CFG_MOD_HINT:format(self:GetModifierLabel()))
    local hint = self.db.disenchantModifier == "FOLLOW" and L.CFG_DE_FOLLOW or L.CFG_DE_HINT
    controls.disenchantModifier.note:SetText(hint:format(self:GetModifierLabel(self.SPELL_DISENCHANT)))
    content.trade.status:SetText(not classes and L.CFG_CLASSES_OFF
        or self:CanPickLock() and L.CFG_ROLE_ROGUE or L.CFG_ROLE_OTHER)
    content.poison.status:SetText(classes and "" or L.CFG_CLASSES_OFF)
    if content.prep then content.prep:SetShown(classes) end
    content.alerts.status:SetText(classes and "" or L.CFG_CLASSES_OFF)
    local book = AllSetDB.workshopBook
    local status = professions and L.CFG_NO_ENCHANT or L.CFG_PROFESSIONS_OFF
    if professions and book and self:HasEnchanting() then
        local count = 0
        for _ in pairs(book.learned) do count = count + 1 end
        status = book.synced and L.CFG_ENCHANTER:format(count) or L.CFG_NEED_SYNC
    end
    content.enchant.status:SetText(status)
    for key, row in pairs(controls) do
        local enabled = (not owner[key] or self[owner[key]]) and (not row.dependency or self.db[row.dependency])
        if key == "disenchantModifier" and not self.db.bagEnabled then enabled = false end
        row:SetEnabled(enabled)
        row:SetAlpha(enabled and 1 or 0.45)
        row.update(self.db[key], enabled)
    end
end

function Workshop:OnConfigChanged()
    self:RefreshConfigUI()
    if not content or not content:IsShown() then self:CheckConflicts() end
    self:ResetBagTarget()
    RefreshBindings()
end

function Workshop:IsRecordingHotkey()
    return recording ~= nil
end

function Workshop:RecordPoisonKey()
    if self.classesActive and self:OpenSettings() then StartRecording(controls.poisonHotkey.binding) end
end
