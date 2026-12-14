local addonName, M = ...
local G = AllSetCore
local Workshop = G.Workshop
local L = Workshop.L
local TS = C_TradeSkillUI
local POISONS = 40
local PRESETS = { 10, 20, 40 }
local page, bar, input, submit, status, minus, plus
local presets = {}
local recipeID, pending
local bindingOwner, boundKey
local yield, made = 1, 0
local BUTTON_BG, BUTTON_EDGE = 0.08, 0.57

-- Keep this override separate from trade lockpicking and the saved bindings.
-- The secure owner can release it even if combat closes the profession page.
local function SyncHotkey(active)
    if InCombatLockdown() then
        boundKey = nil
        return
    end
    local key = active and Workshop.db.poisonHotkey or nil
    if key == "NONE" or key == "" or Workshop:IsRecordingHotkey() or input:HasFocus() then
        key = nil
    end
    if key == boundKey then return end
    if not bindingOwner then
        bindingOwner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        bindingOwner:SetAttribute("_onstate-combat", [[
            if newstate == "on" then self:ClearBindings() end
        ]])
        RegisterStateDriver(bindingOwner, "combat", "[combat] on; off")
    end
    ClearOverrideBindings(bindingOwner)
    if key then
        SetOverrideBindingClick(bindingOwner, false, key, submit:GetName(), "LeftButton")
    end
    boundKey = key
end

-- Read the actual selection again on click. The shared crafting page also
-- hosts other professions, linked recipes, and the guild crafting list.
local function Selection()
    if not Workshop.classesActive or not page:IsVisible() or not page.CreateButton:IsShown() then return end
    local prof = TS.GetBaseProfessionInfo()
    if not prof or prof.professionID ~= POISONS then return end
    if TS.IsTradeSkillLinked() or TS.IsTradeSkillGuild() or TS.IsNPCCrafting() then return end
    local info = page.SchematicForm:GetRecipeInfo()
    if info and info.recipeID and info.learned and not info.isDummyRecipe and not info.isRecraft
        and page.SchematicForm:GetTransaction() then
        return info
    end
end

local function SetQuantity(n)
    input:ClearFocus()
    made = 0
    input:SetText(tostring(n))
end

local function Target()
    return tonumber(input:GetText()) or 0
end

local function Update()
    local info = Selection()
    if not info then
        bar:Hide()
        return
    end
    if recipeID ~= info.recipeID then
        recipeID, pending, made = info.recipeID, nil, 0
        local schematic = page.SchematicForm:GetTransaction():GetRecipeSchematic()
        yield = math.max(1, schematic and schematic.quantityMin or 1)
        SetQuantity(PRESETS[1] * yield)
        for i, btn in ipairs(presets) do
            btn:SetText(tostring(PRESETS[i] * yield))
        end
    end

    -- Reserve the native spinner and Create All row whenever it is visible.
    local above = page.CreateAllButton:IsShown() or page.CreateMultipleInputBox:IsShown()
        or page.isOverrideCastBarActive
    if not bar:IsShown() or bar.above ~= above then
        bar.above = above
        bar:ClearAllPoints()
        if above then
            bar:SetPoint("BOTTOMRIGHT", page.CreateButton, "TOPRIGHT", 0, 7)
        else
            bar:SetPoint("RIGHT", page.CreateButton, "LEFT", -6, 0)
        end
        bar:Show()
    end

    local target = Target()
    local remaining = target - made
    local free = TS.HasNoReagentCost(recipeID)
    local limit = not free and page:GetCraftableCount() * yield
    local busy = pending ~= nil or TS.GetRemainingRecasts() > 0
    local valid, message = true, ""
    if target < 1 or target > 999 then
        valid, message = false, L.BATCH_INVALID
    elseif target % yield ~= 0 then
        valid, message = false, L.BATCH_MULTIPLE:format(yield, yield)
    elseif remaining <= 0 then
        valid = false
        message = "|cff38d9a9" .. L.BATCH_DONE:format(made) .. "|r"
    elseif InCombatLockdown() then
        valid, message = false, L.ERR_IN_COMBAT
    elseif limit and remaining > limit and not busy then
        valid, message = false, L.BATCH_LIMIT:format(limit)
    elseif free or made > 0 or pending then
        message = L.BATCH_PROGRESS:format(made, target)
    elseif yield > 1 then
        message = L.BATCH_MULTIPLE:format(yield, yield)
    elseif limit then
        message = L.BATCH_LIMIT:format(limit)
    end
    status:SetText(message)
    if not valid and (target < 1 or remaining > 0) then
        status:SetTextColor(1, 0.5, 0.35)
    else
        status:SetTextColor(0.89, 0.84, 0.73)
    end
    input:SetEnabled(not busy)
    minus:SetEnabled(not busy and target > yield)
    plus:SetEnabled(not busy and target + yield <= 999)
    for i, btn in ipairs(presets) do
        btn:SetEnabled(not busy)
        local shade = target == PRESETS[i] * yield and 0.125 or BUTTON_BG
        btn:SetBackdropColor(shade, shade, shade, 0.92)
    end
    submit:SetText(not free and made > 0 and remaining > 0 and L.BATCH_CONTINUE or L.BATCH_CREATE)
    local ready = valid and page.CreateButton:IsEnabled()
    submit:SetEnabled(ready and not busy)
    -- Keep repeated inputs from falling through to the original action
    -- during a cast. Release the override as soon as this target is met.
    SyncHotkey(valid and (ready or pending ~= nil))
    if submit:IsEnabled() then
        -- Reagent Economy accepts one cast per user input. For normal
        -- recipes the game handles the remaining casts as a native batch.
        return free and 1 or remaining / yield
    end
end

function Workshop:RefreshPoisonBatch()
    if bar and page:IsVisible() then Update() end
end

local function ReleaseIfIdle(request)
    if pending == request and TS.GetRemainingRecasts() == 0 and not UnitCastingInfo("player") then
        pending = nil
        Update()
    end
end

-- Button, wheel and temporary key share one request. Only successful casts
-- advance the target, even when multiple inputs arrive during the same cast.
local function StartBatch()
    if not Workshop.classesActive or pending or not bar:IsVisible() or not submit:IsEnabled()
        or InCombatLockdown() or Workshop:IsRecordingHotkey() then return end
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus and focus ~= input then return end
    input:ClearFocus()
    local selected = recipeID
    local count = Update()
    if not count or selected ~= recipeID or UnitCastingInfo("player")
        or (UnitChannelInfo and UnitChannelInfo("player")) then return end
    if GameTooltip and GameTooltip:IsOwned(submit) then GameTooltip:Hide() end
    local request = { count = count, castsLeft = count }
    pending = request
    local ok, result = pcall(TS.CraftRecipe, recipeID, count)
    if not ok or result == false then
        pending = nil
        Workshop:Print(L.BATCH_FAILED)
    else
        -- A rejected request (e.g. no bag space) may emit no cast event.
        C_Timer.After(2, function()
            if pending == request and request.castsLeft == request.count then
                ReleaseIfIdle(request)
            end
        end)
    end
    Update()
end

local function OnEvent(_, event, unit, _, spellID)
    if event == "PLAYER_REGEN_DISABLED" then boundKey = nil end
    if not bar:IsVisible() then return end
    if event == "UPDATE_TRADESKILL_CAST_STOPPED" and pending then
        -- STOPPED can precede the final success in the same frame.
        local request = pending
        C_Timer.After(0.15, function() ReleaseIfIdle(request) end)
    elseif event:find("^UNIT_SPELLCAST_") then
        if not pending or Workshop.IsSecret(spellID) or spellID ~= recipeID then return end
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            made = made + yield
            pending.castsLeft = pending.castsLeft - 1
            if pending.castsLeft == 0 then
                pending = nil
            elseif TS.GetRemainingRecasts() == 0 then
                -- Some clients stop after a single cast with no STOPPED
                -- event. Wait for a possible next cast before re-enabling.
                local request, left = pending, pending.castsLeft
                C_Timer.After(0.35, function()
                    if pending == request and request.castsLeft == left then
                        ReleaseIfIdle(request)
                    end
                end)
            end
        else
            pending = nil
        end
    end
    Update()
end

local EDGE = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1,
}

-- EllesmereUI skins Blizzard's named profession controls but leaves addon
-- templates red. Use the same flat fill, thin border and native label fonts.
local function StyleControl(control, x, width)
    control:SetPoint("LEFT", bar, "LEFT", x, 0)
    control:SetSize(width, bar:GetHeight())
    control:SetBackdrop(EDGE)
    control:SetBackdropBorderColor(BUTTON_EDGE, BUTTON_EDGE, BUTTON_EDGE, 0.25)
end

local function MakeButton(name, x, width, text)
    local native = page.CreateButton
    local btn = CreateFrame("Button", name, bar, "BackdropTemplate")
    StyleControl(btn, x, width)
    btn:SetBackdropColor(BUTTON_BG, BUTTON_BG, BUTTON_BG, 0.92)
    btn:SetNormalFontObject(native:GetNormalFontObject() or "GameFontNormal")
    btn:SetHighlightFontObject(native:GetHighlightFontObject() or "GameFontHighlight")
    btn:SetDisabledFontObject(native:GetDisabledFontObject() or "GameFontDisable")
    btn:SetPushedTextOffset(0, -1)
    btn:SetText(text)
    local hover = btn:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(btn)
    hover:SetColorTexture(1, 1, 1, 0.05)
    return btn
end

local function SmallButton(x, width, text, onClick)
    local btn = MakeButton(nil, x, width, text)
    btn:SetScript("OnClick", function()
        SetQuantity(onClick())
        Update()
    end)
    return btn
end

local function WatchCasts()
    bar:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    bar:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    bar:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    bar:RegisterEvent("UPDATE_TRADESKILL_CAST_STOPPED")
    bar:RegisterEvent("PLAYER_REGEN_ENABLED")
    bar:RegisterEvent("PLAYER_REGEN_DISABLED")
end

local function Attach()
    if not Workshop.classesActive or bar or not (ProfessionsFrame and ProfessionsFrame.CraftingPage) then return end
    page = ProfessionsFrame.CraftingPage
    if not (page.CreateButton and page.SchematicForm and page.ValidateControls) then return end
    bar = CreateFrame("Frame", "AllSetWorkshopPoisonBatch", page)
    -- The skin draws its one-pixel border outside Blizzard's hit rectangle.
    local border = EllesmereUI and 2 or 0
    local buttonWidth = math.max(80, page.CreateButton:GetWidth()) + border
    bar:SetSize(182 + buttonWidth, math.max(28, page.CreateButton:GetHeight()) + border)
    bar:SetFrameLevel(page.CreateButton:GetFrameLevel() + 2)
    bar:Hide()
    status = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 6)

    for i, count in ipairs(PRESETS) do
        presets[i] = SmallButton((i - 1) * 31, 28, "", function() return count * yield end)
    end
    minus = SmallButton(96, 20, "-", function() return math.max(yield, Target() - yield) end)
    plus = SmallButton(156, 20, "+", function() return math.min(999, Target() + yield) end)

    input = CreateFrame("EditBox", "AllSetWorkshopPoisonQuantity", bar, "BackdropTemplate")
    StyleControl(input, 117, 38)
    input:SetBackdropColor(0.02, 0.02, 0.02, 1)
    input:SetAutoFocus(false)
    input:SetNumeric(true)
    input:SetMaxLetters(3)
    input:SetJustifyH("CENTER")
    input:SetFontObject("GameFontHighlight")
    input:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
        SyncHotkey(false)
    end)
    input:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        if bar:IsVisible() then Update() end
    end)
    input:SetScript("OnEnterPressed", input.ClearFocus)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    input:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            made = 0
            Update()
        end
    end)
    input:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.BATCH_QUANTITY .. " (1–999)")
        GameTooltip:Show()
    end)
    input:SetScript("OnLeave", function() GameTooltip:Hide() end)

    submit = MakeButton("AllSetWorkshopPoisonCreate", 182, buttonWidth, L.BATCH_CREATE)
    submit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    submit:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            input:ClearFocus()
            Workshop:RecordPoisonKey()
        else
            StartBatch()
        end
    end)
    -- Receive the wheel on this button alone, including the very first tick.
    submit:EnableMouseWheel(true)
    submit:SetScript("OnMouseWheel", function(self, delta)
        if delta ~= 0 and self:IsMouseOver() then StartBatch() end
    end)
    submit:SetScript("OnEnter", function(self)
        if not recipeID then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(boundKey and L.BATCH_KEY:format(boundKey) or L.BATCH_CREATE)
        GameTooltip:AddLine(L.BATCH_WHEEL, 1, 1, 1)
        if TS.HasNoReagentCost(recipeID) then
            GameTooltip:AddLine(L.BATCH_MANUAL:format(yield), 0.8, 0.8, 0.8)
        end
        GameTooltip:Show()
    end)
    submit:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)

    bar:SetScript("OnShow", WatchCasts)
    bar:SetScript("OnHide", function()
        bar:UnregisterAllEvents()
        SyncHotkey(false)
        input:ClearFocus()
        recipeID, pending, made = nil, nil, 0
    end)
    bar:SetScript("OnEvent", OnEvent)
    hooksecurefunc(page, "ValidateControls", Update)
    page:HookScript("OnShow", Update)
    Update()
end

local loader
function Workshop:ApplyPoisonBatch()
    if not self.classesActive then
        if loader then loader:UnregisterAllEvents() end
        if bar then
            bar:Hide()
            bar:UnregisterAllEvents()
        end
        return
    end
    if not (TS and TS.CraftRecipe) then return end
    if bar then
        self:RefreshPoisonBatch()
        return
    end
    Attach()
    if bar then return end
    loader = loader or CreateFrame("Frame")
    loader:RegisterEvent("ADDON_LOADED")
    loader:RegisterEvent("TRADE_SKILL_SHOW")
    loader:SetScript("OnEvent", function(self, event, name)
        if event == "ADDON_LOADED" and name ~= "Blizzard_Professions" then return end
        Attach()
        if bar then self:UnregisterAllEvents() end
    end)
end

G.RegisterModule("classes", addonName)
