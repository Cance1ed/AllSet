local _, G = ...
local Workshop, UI = G.Workshop, G.UI
local NARROW_WIDTH = 292
local INSET = 10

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
local watchingTrade = false
local tradeCasts = {"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_SUCCEEDED"}
local lockedItem
local sawOwnLockedInSlot7 = false
local lastAlertKey = nil
local lastUnlockedKey = nil
local lastCustUnlockedKey = nil
local whisperedMisplaced = false
local whisperedDone = false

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
        tradeHighlight = CreateFrame("Frame", nil, TradeFrame)
        tradeHighlight:EnableMouse(false)
        tradeHighlight:SetFrameStrata("DIALOG")
        tradeHighlight:SetPoint("TOPLEFT", TradeFrameTradeButton, "TOPLEFT", -3, 3)
        tradeHighlight:SetPoint("BOTTOMRIGHT", TradeFrameTradeButton, "BOTTOMRIGHT", 3, -3)
        for _, edge in ipairs(UI.AddBorder(tradeHighlight, nil, nil, nil, nil, 2)) do
            UI.PaintAccent(edge, 1)
        end
        local glow = tradeHighlight:CreateTexture(nil, "BACKGROUND")
        glow:SetAllPoints()
        UI.PaintAccent(glow, 0.14)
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

local function CardButton(card, kind, existing)
    local b = UI.MakeButton(card, NARROW_WIDTH - 4 * INSET, 28, "", kind, existing)
    b:SetPoint("BOTTOMLEFT", INSET, INSET)
    b:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    return b
end

-- Trade addons use both TradeFrame children and independent UIParent windows.
-- Read their bounds in our panel's units, but never anchor to another addon.
local GAP, TOP_OFFSET, EDGE_TOLERANCE = 8, -18, 24
-- Leave room for a wide trade popup or several adjacent side panels, but
-- never follow a HUD container or a chain of windows across a wide screen.
local MAX_POPUP_WIDTH, MAX_DOCK_SPAN = 2 * NARROW_WIDTH, 3 * NARROW_WIDTH
local function DockRect(frame, scale)
    local x, y, w, h = frame:GetRect()
    if Workshop.IsSecret(x) or Workshop.IsSecret(y) or Workshop.IsSecret(w) or Workshop.IsSecret(h)
        or not (x and y and w and h) or w <= 0 or h <= 0 then return end
    local ratio = frame:GetEffectiveScale() / scale
    return {l = x * ratio, r = (x + w) * ratio, b = y * ratio, t = (y + h) * ratio}
end

local function NeighbourRect(f, child, scale, trade, screen)
    if f == panel or f == TradeFrame or f == GameTooltip or (f.IsForbidden and f:IsForbidden())
        or not f:IsVisible() or f:GetFrameStrata() == "TOOLTIP" or f:GetEffectiveAlpha() == 0 then return end
    local attached = child
    if not attached then
        for i = 1, f:GetNumPoints() do
            local _, relative = f:GetPoint(i)
            if relative == panel then return end
            if relative == TradeFrame then attached = true end
        end
    end
    local box = DockRect(f, scale)
    if not box or box.r - box.l < 24 or box.t - box.b < 24 or box.r - box.l > MAX_POPUP_WIDTH then return end
    if box.l >= trade.l - GAP and box.r <= trade.r + GAP and box.b >= trade.b - GAP and box.t <= trade.t + GAP then return end
    if box.r - box.l >= screen.r - screen.l - GAP and box.t - box.b >= screen.t - screen.b - GAP then return end
    -- Fixed popups can use absolute coordinates or anchor to a different addon.
    -- Only consider these if they actually sit on the growing trade column.
    if not attached and not (f.IsMouseEnabled and f:IsMouseEnabled() and (f:IsMovable() or f:IsToplevel())) then
        if box.l < trade.r - EDGE_TOLERANCE then return end
        box.edgeOnly = true
    end
    return box
end

local function LeftToRight(a, b) return a.l < b.l end

local rootChildren
local function TradeDockOffset(w, h)
    local scale = panel:GetEffectiveScale()
    local trade, screen = DockRect(TradeFrame, scale), DockRect(UIParent, scale)
    if not trade or not screen then return GAP, TOP_OFFSET end
    local candidates = {}
    local function collect(children, child)
        for _, f in ipairs(children) do
            -- A restricted or custom frame must never break the trade actions.
            local ok, box = pcall(NeighbourRect, f, child, scale, trade, screen)
            if ok and box then candidates[#candidates + 1] = box end
        end
    end
    -- Cache membership only. A hidden popup can become visible or move at any time.
    if not panel:IsShown() or not rootChildren or #rootChildren ~= UIParent:GetNumChildren() then
        rootChildren = {UIParent:GetChildren()}
    end
    collect({TradeFrame:GetChildren()}, true)
    collect(rootChildren, false)

    local min, max = math.min, math.max
    local function overlap(box, x, y)
        return max(0, min(x + w, box.r + GAP) - max(x, box.l - GAP))
             * max(0, min(y, box.t + GAP) - max(y - h, box.b - GAP))
    end
    local function clampTop(y)
        return min(screen.t - GAP, max(y, screen.b + GAP + h))
    end
    -- Sweep from the trade edge to the first gap wide enough for the panel.
    -- Sorting by position handles overlapping columns and arbitrary creation order.
    local right, left, top = max(screen.l, trade.r) + GAP, trade.l - GAP - w, clampTop(trade.t + TOP_OFFSET)
    local maxX = min(screen.r - GAP - w, right + MAX_DOCK_SPAN)
    local column, neighbours = right, {}
    table.sort(candidates, LeftToRight)
    for _, box in ipairs(candidates) do
        -- A detached movable window can obstruct a position, but only a
        -- contiguous neighbour is allowed to extend the row to the right.
        local adjacent = box.l <= column - GAP + EDGE_TOLERANCE
        if adjacent or not box.edgeOnly then
            neighbours[#neighbours + 1] = box
            if adjacent and overlap(box, column, top) > 0 then column = box.r + GAP end
        end
    end

    -- Keep the native trade slots clear first. In a crowded UI choose the
    -- smallest remaining overlap, using the preferred dock order to break ties.
    local bestX, bestY, tradeArea, otherArea
    local function try(x, y)
        x = max(screen.l + GAP, min(x, maxX))
        y = clampTop(y)
        local native, other = overlap(trade, x, y), 0
        for _, box in ipairs(neighbours) do other = other + overlap(box, x, y) end
        if not tradeArea or native < tradeArea or (native == tradeArea and other < otherArea) then
            bestX, bestY, tradeArea, otherArea = x - trade.r, y - trade.t, native, other
        end
        return native == 0 and other == 0
    end
    -- Clear a floating bar above/below the dock without losing the column.
    if column <= maxX then
        if try(column, top) then return bestX, bestY end
        for _, box in ipairs(neighbours) do
            if overlap(box, column, top) > 0
                and (try(column, box.b - GAP) or try(column, box.t + GAP + h)) then return bestX, bestY end
        end
    end
    if try(right, top) or try(left, top) then return bestX, bestY end
    for _, box in ipairs(neighbours) do
        if box.r > right - GAP and box.l < right + w + GAP
            and (try(right, box.b - GAP) or try(right, box.t + GAP + h)) then return bestX, bestY end
        if box.r > left - GAP and box.l < left + w + GAP
            and (try(left, box.b - GAP) or try(left, box.t + GAP + h)) then return bestX, bestY end
    end
    if try(trade.l, trade.b - GAP) or try(trade.l, trade.t + GAP + h) then return bestX, bestY end
    for _, box in ipairs(neighbours) do
        if box.t > top - h - GAP and box.b < top + GAP
            and (try(box.r + GAP, top) or try(box.l - GAP - w, top)) then break end
    end
    return bestX, bestY
end

local dockX, dockY, dockElapsed = GAP, TOP_OFFSET, 0
local function DockTradePanel()
    if InCombatLockdown() or (panel:IsShown() and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton"))) then return end
    local x, y = TradeDockOffset(panel:GetWidth(), panel:GetHeight())
    if math.abs(x - dockX) < 0.5 and math.abs(y - dockY) < 0.5 then return end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", x, y)
    dockX, dockY = x, y
end

local function BuildTradePanel()
    if panel then return end
    panel = CreateFrame("Frame", "AllSetWorkshopTradePanel", TradeFrame, "SecureHandlerStateTemplate")
    panel:SetWidth(NARROW_WIDTH)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", dockX, dockY)
    panel:SetFrameStrata("HIGH")
    panel:Hide()
    panel:HookScript("OnHide", function() rootChildren, dockElapsed = nil, 0 end)
    -- Only ticks while visible. A neighbour can open or close without a trade event.
    panel:SetScript("OnUpdate", function(_, elapsed)
        dockElapsed = dockElapsed + elapsed
        if dockElapsed < 0.4 then return end
        dockElapsed = 0
        DockTradePanel()
    end)
    panel.bg = UI.Crisp(panel:CreateTexture(nil, "BACKGROUND"))
    panel.bg:SetAllPoints()
    UI.AddBorder(panel)
    UI.RegisterSurface(panel, "compact", { usePop = true })
    UI.AddTopWash(panel, 52, 0.14)
    -- Secure actions and override bindings cannot be changed from a Lua
    -- combat event. Disarm them here, then re-evaluate on leaving combat.
    panel:SetAttribute("_onstate-combat", [[
        if newstate == "on" then
            self:ClearBindings()
            self:Hide()
        end
    ]])
    RegisterStateDriver(panel, "combat", "[combat] on; off")

    local logo = UI.MakeIconBox(panel, 24)
    logo:SetPoint("TOPLEFT", 12, -9)
    logo:EnableMouse(false)
    logo.tex:SetTexture(G.LOGO_ICON)
    UI.RegisterSurface(logo, "emblem", { bgTex = logo.bg })
    panel.header = UI.RegisterTitle(UI.MakeLabel(panel, 14))
    panel.header:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    panel.header:SetText(Workshop.L.ADDON_TITLE)

    local settings = UI.MakeButton(panel, 62, 24, GetLocale():match("^zh") and "设置" or "Settings", "subtle")
    settings:SetPoint("TOPRIGHT", -10, -9)
    settings:SetScript("OnClick", function() Workshop:OpenSettings() end)
    local divider = UI.MakeGlowRule(panel, 125, 0.72)
    divider:SetPoint("TOPLEFT", 10, -41)
    divider:SetPoint("TOPRIGHT", -10, -41)

    rogueBox = UI.MakeGlassCard(panel)
    local icon = UI.MakeIconBox(rogueBox, 36)
    icon:SetPoint("TOPLEFT", INSET, -10)
    icon:EnableMouse(false)
    UI.RegisterSurface(icon, "emblem", { bgTex = icon.bg })
    rogueBox.icon = icon.tex
    local itemName = UI.RegisterTitle(UI.MakeLabel(rogueBox, 13))
    itemName:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
    itemName:SetPoint("TOPRIGHT", rogueBox, "TOPRIGHT", -INSET, -11)
    itemName:SetJustifyH("LEFT")
    itemName:SetWordWrap(false)
    rogueBox.itemName = itemName
    local status = UI.RegisterTitle(UI.MakeLabel(rogueBox, 12), true)
    status:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -20)
    status:SetPoint("TOPRIGHT", rogueBox, "TOPRIGHT", -INSET, -30)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    rogueBox.status = status

    local secure = CreateFrame("Button", "AllSetWorkshopTradeUnlockBtn", rogueBox, "SecureActionButtonTemplate")
    unlockBtn = CardButton(rogueBox, "primary", secure)
    unlockBtn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    unlockBtn:SetAttribute("type", "macro")
    unlockBtn:Hide()
    whisperBtn = CardButton(rogueBox, "default")
    whisperBtn:Hide()
    whisperBtn:SetScript("OnClick", function(self)
        if not Workshop.classesActive then return end
        local target = GetPartnerWhisperTarget()
        if target and self._whisperMsg then
            Workshop:SendWhisper(target, self._whisperMsg)
        end
    end)

    ---------------------------------------------------------------------------
    --  Customer ("Place Lockbox") Section
    ---------------------------------------------------------------------------
    customerBox = UI.MakeGlassCard(panel)
    customerBox.status = UI.MakeSectionTitle(customerBox, 12, -13, "")
    placeBtn = CardButton(customerBox, "primary")
    placeBtn:SetScript("OnClick", function()
        if not Workshop.classesActive then return end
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
    if self.Gifts then self.Gifts.ResetTrade() end
    if self.professionsActive then self:ResetTradeEnchant() end
    isCastingPickLock = false
    lockedItem = nil
    sawOwnLockedInSlot7 = false
    lastAlertKey = nil
    lastUnlockedKey = nil
    lastCustUnlockedKey = nil
    whisperedMisplaced = false
    whisperedDone = false
    if watchingTrade then
        watchingTrade = false
        for _, event in ipairs(tradeCasts) do eventFrame:UnregisterEvent(event) end
        eventFrame:UnregisterEvent("BAG_UPDATE_DELAYED")
    end
    -- If combat closed a previously built panel, finish secure cleanup on exit.
    if not (panel and InCombatLockdown()) then eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    eventFrame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    eventFrame:UnregisterEvent("SPELL_DATA_LOAD_RESULT")
    eventFrame:UnregisterEvent("PLAYER_TARGET_CHANGED")
    eventFrame:UnregisterEvent("SPELLS_CHANGED")
    eventFrame:UnregisterEvent("UNIT_LEVEL")
    ClearTempHotkey()
    SetTradeButtonHighlight(false)
    if unlockBtn and not InCombatLockdown() then
        unlockBtn:SetAttribute("type", nil)
        unlockBtn:SetAttribute("macrotext", nil)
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
    if not watchingTrade then
        watchingTrade = true
        eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
        eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        if self.professionsActive then eventFrame:RegisterEvent("SPELL_DATA_LOAD_RESULT") end
        if self.classesActive then
            for _, event in ipairs(tradeCasts) do eventFrame:RegisterUnitEvent(event, "player") end
        end
    end
    if InCombatLockdown() then return end
    if not panel then
        BuildTradePanel()
    end

    local showRogue = false
    local showCustomer = false
    local highlightTradeBtn = false

    ---------------------------------------------------------------------------
    --  1) Rogue Side Evaluation
    ---------------------------------------------------------------------------
    local canPick = self.classesActive and self:CanPickLock()
    local enchanter = self.professionsActive and self.db.tradeEnchant and self:HasEnchanting()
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
            rogueBox.status:SetText("|c" .. UI.HEX.up .. self.L.STATUS_UNLOCKED .. "|r")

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
                rogueBox.status:SetText("|c" .. UI.HEX.bad .. self.L.STATUS_SKILL_LOW .. "|r")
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
                    rogueBox.status:SetText("|c" .. UI.HEX.gold .. self.L.STATUS_CASTING .. "|r")
                else
                    rogueBox.status:SetText("|c" .. UI.HEX.up .. self.L.STATUS_READY .. "|r")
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
                rogueBox.status:SetText("|c" .. UI.HEX.warn .. self.L.STATUS_MISPLACED .. "|r")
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
    if self.classesActive and self.db.tradeEnabled and not showRogue and not (showEnchant and slot7)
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
        rogueBox.status:SetText(waiting)
    end

    ---------------------------------------------------------------------------
    --  2) Customer ("Place Lockbox") Side Evaluation (when trading a Rogue)
    ---------------------------------------------------------------------------
    if self.classesActive and self.db.customerHelper and IsPartnerRogue() then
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
            customerBox.status:SetText("|c" .. UI.HEX.up .. self.L.STATUS_CUST_UNLOCKED .. "|r")
            placeBtn:Hide()

            local cKey = tostring(pName) .. ":" .. tostring(pEnch)
            if lastCustUnlockedKey ~= cKey then
                lastCustUnlockedKey = cKey
                self:PlayAlertSound("done")
            end
        elseif not pName and count > 0 then
            showCustomer = true
            customerBox.status:SetText(self.L.TRADE_TITLE_CUSTOMER)
            placeBtn.label:SetText(string.format(self.L.BTN_PUT_LOCKBOX, count))
            placeBtn:Show()
        elseif pName and not pEnch and sawOwnLockedInSlot7 then
            showCustomer = true
            customerBox.status:SetText("|c" .. UI.HEX.gold .. string.format(self.L.STATUS_WAIT_ROGUE, count) .. "|r")
            placeBtn:Hide()
        end
    end

    ---------------------------------------------------------------------------
    --  3) Layout Panel
    ---------------------------------------------------------------------------
    SetTradeButtonHighlight(highlightTradeBtn)

    if showRogue and lockedItem and slot7 and slot7.enchantment then showEnchant = false end
    if self.professionsActive and not showEnchant then self:ResetTradeEnchant() end
    local gifts = self.classesActive and self.Gifts.TradeCard(panel)
    if gifts then
        eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
        eventFrame:RegisterEvent("SPELLS_CHANGED")
        eventFrame:RegisterEvent("UNIT_LEVEL")
    end
    if not showRogue and not showCustomer and not showEnchant and not gifts then
        panel:Hide()
        return
    end

    local oldWidth, oldHeight = panel:GetWidth(), panel:GetHeight()
    panel:SetWidth(showEnchant and self.TRADE_ENCHANT_WIDTH or NARROW_WIDTH)
    local yOffset = -50
    local function LayoutCard(card, visible, height)
        card:SetShown(visible)
        if not visible then return end
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, yOffset)
        card:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -INSET, yOffset)
        card:SetHeight(height)
        yOffset = yOffset - height - 8
    end
    LayoutCard(rogueBox, showRogue, (unlockBtn:IsShown() or whisperBtn:IsShown()) and 94 or 56)
    LayoutCard(customerBox, showCustomer, placeBtn:IsShown() and 74 or 38)
    if gifts then LayoutCard(gifts, true, 90) end
    if showEnchant then
        yOffset = yOffset - self:LayoutTradeEnchant(panel, slot7, yOffset) - 8
    end
    panel:SetHeight(-yOffset + INSET - 8)
    if not panel:IsShown() or oldWidth ~= panel:GetWidth() or oldHeight ~= panel:GetHeight() then
        DockTradePanel()
    end
    panel:Show()
end

function Workshop:InitTradeUnlock()
    watchingTrade = false
    if eventFrame then eventFrame:UnregisterAllEvents() end
    if not self.active then return end
    eventFrame = eventFrame or CreateFrame("Frame")
    HookTradeFrame()
    eventFrame:RegisterEvent("TRADE_SHOW")
    eventFrame:RegisterEvent("TRADE_UPDATE")
    eventFrame:RegisterEvent("TRADE_CLOSED")
    eventFrame:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
    eventFrame:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
    eventFrame:RegisterEvent("TRADE_ACCEPT_UPDATE")
    eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
        if not Workshop.active then return end
        if event == "TRADE_SHOW" then
            if Workshop.Gifts then Workshop.Gifts.HidePrep() end
            Workshop:CleanupTradeSession()
            HookTradeFrame()
            Workshop:ScheduleTradeRefresh()
        elseif event == "TRADE_CLOSED" then
            Workshop:CleanupTradeSession()
        elseif event == "SPELL_DATA_LOAD_RESULT" then
            if Workshop.professionsActive and TradeFrame and TradeFrame:IsShown()
                and not Workshop.IsSecret(arg1) and Workshop.EnchantRecipes[arg1] then
                Workshop:RefreshTradeUI()
            end
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            -- Cached item data can arrive well after the short initial retries.
            if TradeFrame and TradeFrame:IsShown() and not Workshop.IsSecret(arg1) and arg1 then
                if Workshop.professionsActive and not Workshop.IsSecret(arg2) and arg2 ~= false then
                    Workshop:EnchantItemLoaded(arg1)
                end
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
        elseif event == "BAG_UPDATE_DELAYED" or event == "TRADE_ACCEPT_UPDATE"
            or event == "PLAYER_TARGET_CHANGED" or event == "SPELLS_CHANGED" or event == "UNIT_LEVEL" then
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
