local _, G = ...
local Workshop = G.Workshop

-------------------------------------------------------------------------------
--  TradeUnlock.lua
--  1) Rogue Trade Helper: detects locked boxes in slot 7 ("Will not be traded")
--     for ANY player (no friend-only restriction), displays a sleek docked
--     panel next to TradeFrame with a one-click SecureActionButtonTemplate AND
--     an optional temporary override hotkey (cleared immediately on close or
--     combat). Also warns if the partner accidentally placed a lockbox in
--     slots 1-6, and highlights the native Trade button once unlocked.
--  2) Customer Helper: when trading a Rogue, displays a compact one-click
--     button to place the next locked box from bags directly into slot 7.
-------------------------------------------------------------------------------

local panel
local rogueBox
local unlockBtn      -- SecureActionButtonTemplate (named for SetOverrideBindingClick)
local whisperBtn
local customerBox
local placeBtn
local tradeHighlight -- Non-interactive highlight around TradeFrameTradeButton
local eventFrame
local hookedTradeFrame
local refreshID = 0

local isCastingPickLock = false
local lockedItem
local sawOwnLockedInSlot7 = false
local lastAlertKey = nil
local lastUnlockedKey = nil
local lastCustUnlockedKey = nil
local whisperedMisplaced = false
local whisperedDone = false

local BACKDROP_DARK = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function GetPartnerWhisperTarget()
    local name = GetUnitName("npc", true)
    if name and name ~= "" and not Workshop.IsSecret(name) then
        return name
    end
    local fallback = UnitName("npc")
    if fallback and fallback ~= "" and not Workshop.IsSecret(fallback) then
        return fallback
    end
    return nil
end

local function IsPartnerRogue()
    if not UnitExists("npc") then return false end
    local _, classFile = UnitClass("npc")
    if Workshop.IsSecret(classFile) then return false end
    return classFile == "ROGUE"
end

local function ClearTempHotkey()
    if panel and not InCombatLockdown() then
        ClearOverrideBindings(panel)
    end
end

local function ApplyTempHotkey()
    if not panel or InCombatLockdown() then return end
    ClearOverrideBindings(panel)
    if Workshop:IsRecordingHotkey() then return end
    local key = Workshop.db and Workshop.db.tradeHotkey
    if key and key ~= "" and key ~= "NONE" and unlockBtn and unlockBtn:IsShown() then
        SetOverrideBindingClick(panel, true, key, unlockBtn:GetName(), "LeftButton")
    end
end

local function SetTradeButtonHighlight(show)
    if not TradeFrameTradeButton or (not show and not tradeHighlight) then return end
    if not tradeHighlight then
        tradeHighlight = CreateFrame("Frame", nil, TradeFrame, "BackdropTemplate")
        tradeHighlight:EnableMouse(false)
        tradeHighlight:SetFrameStrata("DIALOG")
        tradeHighlight:SetPoint("TOPLEFT", TradeFrameTradeButton, "TOPLEFT", -3, 3)
        tradeHighlight:SetPoint("BOTTOMRIGHT", TradeFrameTradeButton, "BOTTOMRIGHT", 3, -3)
        tradeHighlight:SetBackdrop({
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 2,
        })
        tradeHighlight:SetBackdropBorderColor(0.22, 0.92, 0.56, 1)

        local glow = tradeHighlight:CreateTexture(nil, "BACKGROUND")
        glow:SetAllPoints()
        glow:SetColorTexture(0.22, 0.92, 0.56, 0.14)

        local ag = tradeHighlight:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(0.45)
        a:SetToAlpha(1.0)
        a:SetDuration(0.55)
        a:SetSmoothing("IN_OUT")
        tradeHighlight.anim = ag
    end

    if show then
        tradeHighlight:Show()
        if not tradeHighlight.anim:IsPlaying() then
            tradeHighlight.anim:Play()
        end
    else
        if tradeHighlight.anim:IsPlaying() then
            tradeHighlight.anim:Stop()
        end
        tradeHighlight:Hide()
    end
end

local function MakeStyledButton(name, parent, template, w, h, r, g, b)
    local btn = CreateFrame("Button", name, parent, template)
    btn:SetSize(w, h)
    btn:SetBackdrop(BACKDROP_DARK)
    btn:SetBackdropColor(r, g, b, 0.25)
    btn:SetBackdropBorderColor(r, g, b, 0.85)

    local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("CENTER")
    text:SetJustifyH("CENTER")
    btn.label = text

    btn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(r, g, b, 0.42)
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(r, g, b, 0.25)
    end)
    return btn
end

local function BuildTradePanel()
    if panel then return end
    panel = CreateFrame("Frame", "AllSetWorkshopTradePanel", TradeFrame, "SecureHandlerStateTemplate,BackdropTemplate")
    panel:SetWidth(236)
    panel:SetClampedToScreen(true)
    panel:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 6, -18)
    panel:SetFrameStrata("HIGH")
    panel:SetBackdrop(BACKDROP_DARK)
    panel:SetBackdropColor(0.07, 0.08, 0.11, 0.94)
    panel:SetBackdropBorderColor(0.22, 0.85, 0.66, 0.55)
    panel:Hide()
    -- Secure actions and override bindings cannot be changed from a Lua
    -- combat event. Disarm them here, then re-evaluate on leaving combat.
    panel:SetAttribute("_onstate-combat", [[
        if newstate == "on" then
            self:ClearBindings()
            self:Hide()
        end
    ]])
    RegisterStateDriver(panel, "combat", "[combat] on; off")

    -- Header bar
    local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", 10, -9)
    header:SetText("|cff38d9a9" .. Workshop.L.ADDON_TITLE .. "|r")
    panel.header = header

    local cfgLink = CreateFrame("Button", nil, panel)
    cfgLink:SetSize(36, 16)
    cfgLink:SetPoint("TOPRIGHT", -8, -8)
    local cfgText = cfgLink:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cfgText:SetPoint("RIGHT")
    cfgText:SetText(GetLocale():match("^zh") and "设置" or "Edit")
    cfgLink:SetScript("OnClick", function()
        Workshop:OpenSettings()
    end)
    cfgLink:SetScript("OnEnter", function() cfgText:SetTextColor(0.22, 0.85, 0.66) end)
    cfgLink:SetScript("OnLeave", function() cfgText:SetTextColor(0.55, 0.55, 0.55) end)

    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 8, -26)
    divider:SetPoint("TOPRIGHT", -8, -26)
    divider:SetHeight(1)
    divider:SetColorTexture(1, 1, 1, 0.1)

    ---------------------------------------------------------------------------
    --  Section 1: Rogue Unlock Section
    ---------------------------------------------------------------------------
    rogueBox = CreateFrame("Frame", nil, panel)
    rogueBox:SetPoint("TOPLEFT", 10, -32)
    rogueBox:SetPoint("TOPRIGHT", -10, -32)
    rogueBox:SetHeight(98)

    local icon = rogueBox:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("TOPLEFT", 0, -2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    rogueBox.icon = icon

    local itemName = rogueBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    itemName:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    itemName:SetPoint("RIGHT", rogueBox, "RIGHT", 0, 0)
    itemName:SetJustifyH("LEFT")
    itemName:SetWordWrap(false)
    rogueBox.itemName = itemName

    local status = rogueBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -17)
    status:SetPoint("RIGHT", rogueBox, "RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    rogueBox.status = status

    -- Secure One-Click / Hotkey Unlock Button
    unlockBtn = MakeStyledButton(
        "AllSetWorkshopTradeUnlockBtn",
        rogueBox,
        "SecureActionButtonTemplate,BackdropTemplate",
        216, 32,
        0.22, 0.85, 0.66
    )
    unlockBtn:SetPoint("BOTTOMLEFT", rogueBox, "BOTTOMLEFT", 0, 4)
    unlockBtn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    unlockBtn:SetAttribute("type", "macro")
    unlockBtn:Hide()

    -- Non-secure Whisper Helper Button (used for misplaced slot 1-6 or low skill)
    whisperBtn = MakeStyledButton(
        nil,
        rogueBox,
        "BackdropTemplate",
        216, 28,
        0.95, 0.72, 0.22
    )
    whisperBtn:SetPoint("BOTTOMLEFT", rogueBox, "BOTTOMLEFT", 0, 4)
    whisperBtn:Hide()
    whisperBtn:SetScript("OnClick", function(self)
        local target = GetPartnerWhisperTarget()
        if target and self._whisperMsg then
            Workshop:SendWhisper(target, self._whisperMsg)
        end
    end)

    ---------------------------------------------------------------------------
    --  Section 2: Customer ("Place Lockbox") Section
    ---------------------------------------------------------------------------
    customerBox = CreateFrame("Frame", nil, panel)
    customerBox:SetPoint("TOPLEFT", 10, -32)
    customerBox:SetPoint("TOPRIGHT", -10, -32)
    customerBox:SetHeight(62)

    local custStatus = customerBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    custStatus:SetPoint("TOPLEFT", 0, -2)
    custStatus:SetPoint("RIGHT", 0, 0)
    custStatus:SetJustifyH("LEFT")
    customerBox.status = custStatus

    placeBtn = MakeStyledButton(
        nil,
        customerBox,
        "BackdropTemplate",
        216, 30,
        0.35, 0.68, 0.98
    )
    placeBtn:SetPoint("BOTTOMLEFT", customerBox, "BOTTOMLEFT", 0, 2)
    placeBtn:SetScript("OnClick", function()
        if InCombatLockdown() then
            Workshop:Print(Workshop.L.ERR_IN_COMBAT)
            return
        end
        local boxes = Workshop:GetLockedBagItems()
        for _, box in ipairs(boxes) do
            if not box.containerLocked then
                ClearCursor()
                C_Container.PickupContainerItem(box.bag, box.slot)
                ClickTradeButton(7)
                ClearCursor()
                sawOwnLockedInSlot7 = true
                Workshop:ScheduleTradeRefresh()
                return
            end
        end
        Workshop:Print(Workshop.L.ERR_NO_LOCKBOX)
    end)
end

local function FindMisplacedLockedBox()
    for i = 1, 6 do
        local info = Workshop:InspectTradeTargetSlot(i)
        if info and info.isLocked then
            return info
        end
    end
    return nil
end

function Workshop:CleanupTradeSession()
    refreshID = refreshID + 1
    self:ResetTradeEnchant()
    isCastingPickLock = false
    lockedItem = nil
    sawOwnLockedInSlot7 = false
    lastAlertKey = nil
    lastUnlockedKey = nil
    lastCustUnlockedKey = nil
    whisperedMisplaced = false
    whisperedDone = false
    eventFrame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    eventFrame:UnregisterEvent("SPELL_DATA_LOAD_RESULT")
    ClearTempHotkey()
    SetTradeButtonHighlight(false)
    if unlockBtn and not InCombatLockdown() then
        unlockBtn:Hide()
    end
    if panel and not InCombatLockdown() then
        panel:Hide()
    end
end

-- TRADE_SHOW can precede TradeFrame:Show(). Slot names, the tooltip and
-- its lock line can also arrive separately. Never poll a closed trade.
function Workshop:ScheduleTradeRefresh()
    if not self.active then return end
    refreshID = refreshID + 1
    local id = refreshID
    local function refresh()
        if Workshop.active and id == refreshID and TradeFrame and TradeFrame:IsShown() then
            Workshop:RefreshTradeUI()
        end
    end
    if TradeFrame and TradeFrame:IsShown() then
        refresh()
    else
        C_Timer.After(0, refresh)
    end
    C_Timer.After(0.18, refresh)
    C_Timer.After(0.65, refresh)
end

local function HookTradeFrame()
    if not TradeFrame or hookedTradeFrame == TradeFrame then return end
    hookedTradeFrame = TradeFrame
    -- Defer the hook so TRADE_SHOW can reset the previous session first.
    TradeFrame:HookScript("OnShow", function()
        local id = refreshID
        C_Timer.After(0, function()
            if Workshop.active and id == refreshID and TradeFrame:IsShown() then Workshop:ScheduleTradeRefresh() end
        end)
    end)
    TradeFrame:HookScript("OnHide", function() Workshop:CleanupTradeSession() end)
end

function Workshop:RefreshTradeUI()
    if not self.active then return end
    if not (TradeFrame and TradeFrame:IsShown()) then
        self:CleanupTradeSession()
        return
    end
    if InCombatLockdown() then return end
    eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    eventFrame:RegisterEvent("SPELL_DATA_LOAD_RESULT")
    if not panel then
        BuildTradePanel()
    end

    local showRogue = false
    local showCustomer = false
    local highlightTradeBtn = false

    ---------------------------------------------------------------------------
    --  1) Rogue Side Evaluation
    ---------------------------------------------------------------------------
    local canPick = self:CanPickLock()
    local enchanter = self.db.tradeEnchant and self:HasEnchanting()
    local slot7 = (self.db.tradeEnabled and canPick or enchanter) and self:InspectTradeTargetSlot(7)
    local showEnchant = enchanter and not (slot7 and slot7.isLocked)
    if self.db.tradeEnabled and canPick then
        local item = slot7 and (slot7.itemID or slot7.name)
        if item ~= lockedItem then
            lockedItem = nil
            lastAlertKey = nil
            lastUnlockedKey = nil
        end
        if slot7 and slot7.isLocked then lockedItem = item end

        if slot7 and slot7.enchantment and lockedItem then
            -- Unlocked! Prompt player to click native Trade button
            showRogue = true
            highlightTradeBtn = true
            ClearTempHotkey()
            unlockBtn:Hide()
            whisperBtn:Hide()

            rogueBox.icon:SetTexture(slot7.texture or self:GetSpellTexture(self.SPELL_PICK_LOCK))
            rogueBox.itemName:SetText(slot7.link or slot7.name)
            rogueBox.status:SetText("|cff38d9a9" .. self.L.STATUS_UNLOCKED .. "|r")

            local key = (slot7.link or slot7.name or "") .. ":" .. tostring(slot7.enchantment)
            if lastUnlockedKey ~= key then
                lastUnlockedKey = key
                self:PlayAlertSound("done")
                if self.db.autoWhisperDone and not whisperedDone then
                    whisperedDone = true
                    local target = GetPartnerWhisperTarget()
                    if target then
                        self:SendWhisper(target, self.L.WHISPER_DONE)
                    end
                end
            end
        elseif slot7 and slot7.isLocked then
            showRogue = true
            rogueBox.icon:SetTexture(slot7.texture or self:GetSpellTexture(self.SPELL_PICK_LOCK))
            rogueBox.itemName:SetText(slot7.link or slot7.name)

            if slot7.skillTooLow then
                ClearTempHotkey()
                unlockBtn:Hide()
                rogueBox.status:SetText("|cffff6b6b" .. self.L.STATUS_SKILL_LOW .. "|r")
                whisperBtn.label:SetText(self.L.BTN_WHISPER_SKILL)
                whisperBtn._whisperMsg = string.format(self.L.WHISPER_SKILL_LOW, slot7.reqText or "")
                whisperBtn:Show()
            else
                whisperBtn:Hide()
                unlockBtn:SetAttribute("type", "macro")
                unlockBtn:SetAttribute("macrotext", self:BuildTradeUnlockMacro())

                local hk = self.db.tradeHotkey
                if hk and hk ~= "" and hk ~= "NONE" then
                    unlockBtn.label:SetText(string.format(self.L.BTN_UNLOCK_KEY, hk))
                else
                    unlockBtn.label:SetText(self.L.BTN_UNLOCK)
                end

                if isCastingPickLock then
                    rogueBox.status:SetText("|cffffd43b" .. self.L.STATUS_CASTING .. "|r")
                else
                    rogueBox.status:SetText("|cff38d9a9" .. self.L.STATUS_READY .. "|r")
                end

                unlockBtn:Show()
                ApplyTempHotkey()

                local alertKey = slot7.link or slot7.name
                if lastAlertKey ~= alertKey then
                    lastAlertKey = alertKey
                    self:PlayAlertSound("ready")
                end
            end
        else
            -- Slot 7 has no locked box: check if partner put a locked box in slots 1-6
            ClearTempHotkey()
            unlockBtn:Hide()

            local misplaced = FindMisplacedLockedBox()
            if misplaced then
                showRogue = true
                rogueBox.icon:SetTexture(misplaced.texture or self:GetSpellTexture(self.SPELL_PICK_LOCK))
                rogueBox.itemName:SetText(misplaced.link or misplaced.name)
                rogueBox.status:SetText("|cffffa94d" .. self.L.STATUS_MISPLACED .. "|r")
                whisperBtn.label:SetText(self.L.BTN_WHISPER_SLOT7)
                whisperBtn._whisperMsg = self.L.WHISPER_SLOT7
                whisperBtn:Show()

                if self.db.autoWhisperMisplaced and not whisperedMisplaced then
                    whisperedMisplaced = true
                    local target = GetPartnerWhisperTarget()
                    if target then
                        self:SendWhisper(target, self.L.WHISPER_SLOT7)
                    end
                end
            else
                whisperBtn:Hide()
            end
        end
    else
        ClearTempHotkey()
        unlockBtn:Hide()
        whisperBtn:Hide()
    end

    -- Keep the panel visible from the moment the trade opens. Never bind
    -- the key or offer to cast until we have actually seen a locked item.
    if self.db.tradeEnabled and not showRogue and not (showEnchant and slot7)
        and (canPick or select(2, UnitClass("player")) == "ROGUE") then
        showRogue = true
        local waiting = self.L.STATUS_WAIT_BOX
        if not canPick then
            waiting = self.L.STATUS_NO_PICK
        elseif slot7 then
            waiting = self.L.STATUS_NOT_LOCKED
        end
        rogueBox.icon:SetTexture(self:GetSpellTexture(self.SPELL_PICK_LOCK))
        rogueBox.itemName:SetText(self.L.TRADE_TITLE_ROGUE)
        rogueBox.status:SetText("|cffadb5bd" .. waiting .. "|r")
    end

    ---------------------------------------------------------------------------
    --  2) Customer ("Place Lockbox") Side Evaluation (when trading a Rogue)
    ---------------------------------------------------------------------------
    if self.db.customerHelper and IsPartnerRogue() then
        -- Forever returns the player's modification in slot 5, the partner's in 6.
        local pName, _, _, _, pEnch = GetTradePlayerItemInfo(7)
        local bagBoxes = self:GetLockedBagItems()
        local count = #bagBoxes

        if not pName then
            sawOwnLockedInSlot7 = false
        elseif not pEnch then
            if C_TooltipInfo and C_TooltipInfo.GetTradePlayerItem then
                local pTip = C_TooltipInfo.GetTradePlayerItem(7)
                local pLocked = self:AnalyzeTooltipLines(pTip and pTip.lines)
                if pLocked then
                    sawOwnLockedInSlot7 = true
                end
            else
                sawOwnLockedInSlot7 = true
            end
        end

        if pName and pEnch and sawOwnLockedInSlot7 then
            showCustomer = true
            highlightTradeBtn = true
            customerBox.status:SetText("|cff38d9a9" .. self.L.STATUS_CUST_UNLOCKED .. "|r")
            placeBtn:Hide()

            local cKey = tostring(pName) .. ":" .. tostring(pEnch)
            if lastCustUnlockedKey ~= cKey then
                lastCustUnlockedKey = cKey
                self:PlayAlertSound("done")
            end
        elseif not pName and count > 0 then
            showCustomer = true
            customerBox.status:SetText("|cffadb5bd" .. self.L.TRADE_TITLE_CUSTOMER .. "|r")
            placeBtn.label:SetText(string.format(self.L.BTN_PUT_LOCKBOX, count))
            placeBtn:Show()
        elseif pName and not pEnch and sawOwnLockedInSlot7 then
            showCustomer = true
            customerBox.status:SetText("|cffffd43b" .. string.format(self.L.STATUS_WAIT_ROGUE, count) .. "|r")
            placeBtn:Hide()
        end
    end

    ---------------------------------------------------------------------------
    --  3) Layout Panel
    ---------------------------------------------------------------------------
    SetTradeButtonHighlight(highlightTradeBtn)

    if showRogue and lockedItem and slot7 and slot7.enchantment then showEnchant = false end
    if not showEnchant then self:ResetTradeEnchant() end
    if not showRogue and not showCustomer and not showEnchant then
        panel:Hide()
        return
    end

    panel:SetWidth(showEnchant and 328 or 236)
    local yOffset = -32
    if showRogue then
        rogueBox:ClearAllPoints()
        rogueBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, yOffset)
        rogueBox:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, yOffset)
        local h = (unlockBtn:IsShown() or whisperBtn:IsShown()) and 90 or 50
        rogueBox:SetHeight(h)
        rogueBox:Show()
        yOffset = yOffset - h - 8
    else
        rogueBox:Hide()
    end

    if showCustomer then
        customerBox:ClearAllPoints()
        customerBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, yOffset)
        customerBox:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, yOffset)
        local h = placeBtn:IsShown() and 58 or 28
        customerBox:SetHeight(h)
        customerBox:Show()
        yOffset = yOffset - h - 8
    else
        customerBox:Hide()
    end

    if showEnchant then
        yOffset = yOffset - self:LayoutTradeEnchant(panel, slot7, yOffset) - 4
    end
    panel:SetHeight(math.abs(yOffset) + 4)
    panel:Show()
end

function Workshop:InitTradeUnlock()
    eventFrame = CreateFrame("Frame")
    HookTradeFrame()
    eventFrame:RegisterEvent("TRADE_SHOW")
    eventFrame:RegisterEvent("TRADE_UPDATE")
    eventFrame:RegisterEvent("TRADE_CLOSED")
    eventFrame:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
    eventFrame:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
    eventFrame:RegisterEvent("TRADE_ACCEPT_UPDATE")
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")

    eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
        if not Workshop.active then return end
        if event == "TRADE_SHOW" then
            Workshop:CleanupTradeSession()
            HookTradeFrame()
            Workshop:ScheduleTradeRefresh()
        elseif event == "TRADE_CLOSED" then
            Workshop:CleanupTradeSession()
        elseif event == "SPELL_DATA_LOAD_RESULT" then
            if TradeFrame and TradeFrame:IsShown() and not Workshop.IsSecret(arg1) and Workshop.EnchantRecipes[arg1] then
                Workshop:RefreshTradeUI()
            end
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            -- Cached item data can arrive well after the short initial retries.
            if TradeFrame and TradeFrame:IsShown() and not Workshop.IsSecret(arg1) and arg1 then
                if not Workshop.IsSecret(arg2) and arg2 ~= false then Workshop:EnchantItemLoaded(arg1) end
                for slot = 1, 7 do
                    if select(7, GetTradeTargetItemInfo(slot)) == arg1 then
                        Workshop:RefreshTradeUI()
                        break
                    end
                end
            end
        elseif event == "TRADE_UPDATE"
            or event == "TRADE_TARGET_ITEM_CHANGED"
            or event == "TRADE_PLAYER_ITEM_CHANGED"
        then
            HookTradeFrame()
            Workshop:ScheduleTradeRefresh()
        elseif event == "PLAYER_REGEN_ENABLED" then
            Workshop:RefreshTradeUI()
        elseif event == "BAG_UPDATE_DELAYED" or event == "TRADE_ACCEPT_UPDATE" then
            if TradeFrame and TradeFrame:IsShown() then
                Workshop:RefreshTradeUI()
            end
        elseif event == "UNIT_SPELLCAST_START" then
            if not Workshop.IsSecret(arg1) and arg1 == "player" and not Workshop.IsSecret(arg3) and arg3 == Workshop.SPELL_PICK_LOCK then
                isCastingPickLock = true
                if TradeFrame and TradeFrame:IsShown() then
                    Workshop:RefreshTradeUI()
                end
            end
        elseif event == "UNIT_SPELLCAST_STOP"
            or event == "UNIT_SPELLCAST_INTERRUPTED"
            or event == "UNIT_SPELLCAST_FAILED"
            or event == "UNIT_SPELLCAST_SUCCEEDED"
        then
            if not Workshop.IsSecret(arg1) and arg1 == "player" and not Workshop.IsSecret(arg3) and arg3 == Workshop.SPELL_PICK_LOCK then
                isCastingPickLock = false
                if TradeFrame and TradeFrame:IsShown() then
                    Workshop:ScheduleTradeRefresh()
                end
            end
        end
    end)
end
