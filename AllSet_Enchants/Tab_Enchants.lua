local addonName = ...
local G = AllSetCore

-------------------------------------------------------------------------------
-- AllSet · Tab 1: 附魔体检 (C-Key PaperDoll + Optimal Enchants & Mats)
--   * Top glass bar: Auto + concise own-class specs + cross-class dropdown,
--     sliding switches (扣减库存 / 含P2+ / 仅缺附魔) + 清空筛选 button
--   * Left glass card (292px): Classic C-key Character Sheet (PaperDoll) layout
--       - Left 6 slots (头/颈/肩/披/胸/腕) + Right 6 slots (手/腰/腿/脚/戒1/戒2)
--       - Center live 3D PlayerModel (drag to rotate)
--       - Bottom 3 weapon slots (主手/副手/远程)
--       - Click slot to switch enchants; click same slot again (or button) to
--         return to global optimal overview; right-click slot to quick-check
--   * Right glass card: Default optimal enchants & full reagent breakdown for
--     all slots, or single-slot candidate enchant switcher
-------------------------------------------------------------------------------

local UI = G.UI
local M = {}
G.Tabs = G.Tabs or {}
G.Tabs.enchant = M

local ROW_H = 52
local MAX_ROWS = 13
local LEFT_W = 292

local selectedSlot = 0 -- 0 = global optimal overview, 1..12 = enchant slot index
local scrollOffset = 0
local ui = {}

local function ShowCandidates(slot)
    selectedSlot = slot.index
    scrollOffset = 0
    G.RefreshUI()
end

local function MakeEnchantButton(r)
    local button = UI.MakeButton(r, 50, 24, "附魔", "subtle")
    button._keepStyleWhenDisabled = true
    button.label:SetFontObject(UI.Font(11))
    button:SetPoint("RIGHT", -8, 0)
    if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
    button._tooltipFn = function(tip)
        if r._ench then G.ShowSelfEnchantTip(tip, r._slotRow, r._ench, r._recipe, r._mode) end
    end
    button:HookScript("OnMouseDown", function(self, mouse)
        self.pressed = nil
        if mouse == "LeftButton" and self:IsEnabled() then
            self.pressed = { slot = r._slotRow.invSlot, spell = r._cand.spell, guid = r._targetGUID,
                link = r._slotRow.equipped.link, mode = r._mode }
        end
    end)
    button:SetScript("OnClick", function(self, mouse)
        local press = self.pressed
        self.pressed = nil
        if mouse ~= "LeftButton" or not press or not self:IsEnabled() or not self:IsVisible()
            or not r._cand or press.spell ~= r._cand.spell or press.slot ~= r._slotRow.invSlot
            or press.guid ~= r._targetGUID or press.mode ~= r._mode
            or press.link ~= r._slotRow.equipped.link then return end
        GameTooltip:Hide()
        if r._sameEffect then
            if r._mode == "overview" then ShowCandidates(r._slotRow) end
            return
        end
        G.ApplySelfEnchant(r._slotRow, press.spell, press.guid)
    end)
    button:HookScript("OnHide", function(self)
        self.pressed = nil
        if GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return button
end

local function BindEnchantButton(r, enchanter, readRecipe)
    local slot, ench = r._slotRow, r._ench
    local button = r.enchantBtn
    if not enchanter or not ench or ench.kind ~= "enchant" or not slot.enchantable or not slot.equipped then
        if button and button:IsShown() then
            button:Hide()
            r.actBtn:ClearAllPoints()
            r.actBtn:SetPoint("RIGHT", -8, 0)
        end
        return
    end
    if not button then
        button = MakeEnchantButton(r)
        r.enchantBtn = button
    end
    local recipe = readRecipe and readRecipe(ench.spell)
    r._recipe = recipe
    r._targetGUID = recipe and G.SelfEnchantTarget(slot) or nil
    r._sameEffect = ench.effect == slot.equipped.enchantID
    local inCombat = InCombatLockdown()
    local canApply = recipe and recipe.supplied and recipe.learned ~= false
        and not r._sameEffect and not inCombat
    button:SetEnabled((r._sameEffect and r._mode == "overview") or canApply or false)
    -- Opening the picker or checking an uncached recipe isn't proof of readiness.
    local ready = recipe and recipe.ready and not inCombat and button:IsEnabled()
    button:SetKind(ready and "primary" or "subtle")
    button:Show()
    r.actBtn:ClearAllPoints()
    r.actBtn:SetPoint("RIGHT", button, "LEFT", -6, 0)
    if GameTooltip.IsOwned and GameTooltip:IsOwned(button) then
        button._tooltipFn(GameTooltip)
        GameTooltip:Show()
    end
end

local function FormatReagentsFull(ench, qty)
    if not ench then return "" end
    if ench.kind == "item" and ench.itemID then
        local m = G.GetPrepItemMeta(ench.itemID)
        return "拍卖成品：" .. (m and m.name or "")
    end
    if type(ench.reagents) == "table" and #ench.reagents > 0 then
        local parts = {}
        for i = 1, #ench.reagents do
            local rg = ench.reagents[i]
            local m = G.GetPrepItemMeta(rg.id)
            local nm = m and m.name or ("#" .. tostring(rg.id))
            parts[#parts + 1] = ("%s×%d%s"):format(nm, (rg.count or 1) * qty, rg.bop and "[拾绑]" or "")
        end
        if ench.questFee then table.insert(parts, 1, "任务费用 " .. UI.Money(ench.questFee * qty, true)) end
        return "材料：" .. table.concat(parts, " · ")
    end
    return ench.hint or "声望/任务兑换"
end

local function StatusTag(status)
    if status == "missing" then return ("|c%s未附魔|r"):format(UI.HEX.bad)
    elseif status == "alt" then return ("|c%s可升级|r"):format(UI.HEX.warn)
    elseif status == "ok" then return ("|c%s已达标|r"):format(UI.HEX.up)
    end
    return ("|c%s—|r"):format(UI.HEX.dim)
end

local function KindBadge(ench)
    if not ench then return "" end
    if ench.kind == "item" then return ("|c%sAH成品|r"):format(UI.HEX.up)
    elseif ench.kind == "quest" then return ("|c%s任务材料|r"):format(UI.HEX.warn)
    end
    return ("|c%s代工材料|r"):format(UI.AccentHex(0.24))
end

local function GetOwnClassSpecs()
    local _, cls = UnitClass("player")
    local list = {}
    for _, sp in ipairs(G.PREP_SPECS or {}) do
        if sp.class == cls then list[#list + 1] = sp end
    end
    return list
end

local function VisibleRowCount()
    local h = (ui.listHost and ui.listHost:GetHeight()) or 380
    return math.max(1, math.min(MAX_ROWS, math.floor(h / ROW_H)))
end

local function CreatePaperDollSlot(parent, spec, size)
    local b = UI.MakePlanSlot(parent, spec, size)
    b:SetScript("OnClick", function(self, btn)
        local row = self._rowData
        if not row then return end
        if btn == "RightButton" then
            if row.enchantable and row.selected then
                G.SetEnchantChecked(row.key, not row.checked)
                G.RefreshUI()
            end
        else
            -- Clicking the active slot again toggles right back to Global Overview!
            selectedSlot = (selectedSlot == row.index) and 0 or row.index
            scrollOffset = 0
            G.RefreshUI()
        end
    end)

    b:SetScript("OnEnter", function(self)
        local row = self._rowData
        if row and row.selected then
            G.ShowEnchantTooltip(self, row.selected.ench, row)
        else
            G.HideAllTooltips()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local link = GetInventoryItemLink("player", self._invSlot)
            if link then
                GameTooltip:SetInventoryItem("player", self._invSlot)
                GameTooltip:AddLine(" ")
            else
                GameTooltip:SetText(self._short, 1, 1, 1)
            end
            if not self._enchKey then
                GameTooltip:AddLine("该部位在无限服无可应用附魔", 0.62, 0.68, 0.78)
            elseif row and row.naReason then
                GameTooltip:AddLine(row.naReason, 0.68, 0.74, 0.84)
            end
            GameTooltip:Show()
        end
    end)

    b:SetScript("OnLeave", function()
        G.HideAllTooltips()
    end)

    return b
end

function M.Build(page)
    -- Normal bag and equipment changes already refresh the audit via Scan.lua.
    local events = { "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "TRADE_SKILL_LIST_UPDATE",
        "TRADE_SKILL_DATA_SOURCE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
    local pending
    local function watch()
        for _, event in ipairs(events) do page:RegisterEvent(event) end
    end
    page:HookScript("OnShow", watch)
    page:HookScript("OnHide", function()
        for _, event in ipairs(events) do page:UnregisterEvent(event) end
    end)
    if page:IsVisible() then watch() end
    page:SetScript("OnEvent", function(_, event)
        if pending or (not ui.enchanter and event ~= "SKILL_LINES_CHANGED") then return end
        pending = true
        C_Timer.After(0.1, function()
            pending = nil
            if page:IsVisible() then M.Refresh() end
        end)
    end)

    ---------------------------------------------------------------------------
    -- Top 36px Glass Spec, Filter & Reset Bar
    ---------------------------------------------------------------------------
    local bar = UI.MakeGlassCard(page)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight(36)
    ui.bar = bar

    local autoBtn = UI.MakeButton(bar, 64, 24, "自动天赋", "subtle")
    autoBtn:SetPoint("LEFT", 8, 0)
    autoBtn.label:SetFontObject(UI.Font(11))
    autoBtn:SetScript("OnClick", function()
        G.SetPrepSpecKey("auto")
        scrollOffset = 0
        G.RefreshUI()
    end)
    ui.autoBtn = autoBtn

    ui.specBtns = {}
    local ownSpecs = GetOwnClassSpecs()
    local sx = 77
    for i = 1, 4 do
        local sp = ownSpecs[i]
        local lbl = sp and (sp.short or sp.name) or ""
        local b = UI.MakeButton(bar, 50, 24, lbl, "subtle")
        b:SetPoint("LEFT", sx, 0)
        b.label:SetFontObject(UI.Font(11))
        b._specKey = sp and sp.key or nil
        if sp then
            local w = math.max(46, math.ceil(b.label:GetStringWidth() or 28) + 18)
            b:SetWidth(w)
            sx = sx + w + 4
            b:SetScript("OnClick", function(self)
                if self._specKey then
                    G.SetPrepSpecKey(self._specKey)
                    scrollOffset = 0
                    G.RefreshUI()
                end
            end)
        else
            b:Hide()
        end
        ui.specBtns[i] = b
    end

    local allSpecBtn = UI.AddChevron(UI.MakeButton(bar, 92, 24, "跨职业", "default"))
    allSpecBtn:SetPoint("LEFT", sx + 4, 0)
    allSpecBtn.label:SetFontObject(UI.Font(11))
    allSpecBtn:SetScript("OnClick", function(self)
        G.ShowSpecDropdown(self, function() scrollOffset = 0 end)
    end)
    ui.allSpecBtn = allSpecBtn

    -- Rightmost: 清空筛选 button
    local resetBtn = UI.MakeButton(bar, 66, 24, "清空筛选", "subtle")
    resetBtn:SetPoint("RIGHT", -8, 0)
    resetBtn.label:SetFontObject(UI.Font(11))
    resetBtn._tipTitle = "清空所有筛选"
    resetBtn._tipBody = "恢复当前专精的推荐附魔，关闭「仅缺附魔」「含P2+」，恢复默认扣减库存。"
    resetBtn:SetScript("OnClick", function()
        local db = G.EnsurePrepDB()
        selectedSlot = 0
        scrollOffset = 0
        db.prepHideOkEnchants = false
        db.prepIncludeP2 = false
        db.enchantPlanStrategy = nil
        db.prepDeductOwned = true
        G.RefreshPrepData()
        G.RefreshUI()
        G.Toast("已清空筛选，恢复专精推荐", "ok")
    end)
    ui.resetBtn = resetBtn

    -- Right-side smooth sliding switches
    local function AddToggle(rightAnchor, offX, labelText, onToggle)
        local sw = UI.MakeSwitch(bar, onToggle)
        sw:SetPoint("RIGHT", rightAnchor, "LEFT", offX, 0)
        local lbl = UI.MakeLabel(bar, 11, 0.78, 0.85, 0.94, 0.90)
        lbl:SetPoint("RIGHT", sw, "LEFT", -5, 0)
        lbl:SetText(labelText)
        return sw, lbl
    end

    ui.swHideOk, ui.lblHideOk = AddToggle(resetBtn, -10, "仅缺附魔", function(on)
        G.EnsurePrepDB().prepHideOkEnchants = on
        scrollOffset = 0
        G.RefreshUI()
    end)
    ui.swP2, ui.lblP2 = AddToggle(ui.lblHideOk, -10, "含P2+", function(on)
        G.EnsurePrepDB().prepIncludeP2 = on
        G.RefreshPrepData()
        G.RefreshUI()
    end)
    ui.swDeduct, ui.lblDeduct = AddToggle(ui.lblP2, -10, "扣减库存", function(on)
        G.EnsurePrepDB().prepDeductOwned = on
        G.RefreshPrepData()
        G.RefreshUI()
    end)

    ---------------------------------------------------------------------------
    -- Left Glass Card (292px): C-Key PaperDoll Character Sheet
    ---------------------------------------------------------------------------
    local leftCard = UI.MakeGlassCard(page)
    leftCard:SetPoint("TOPLEFT", 0, -44)
    leftCard:SetPoint("BOTTOMLEFT", 0, 0)
    leftCard:SetWidth(LEFT_W)
    ui.leftCard = leftCard

    local pdHead = CreateFrame("Frame", nil, leftCard)
    pdHead:SetPoint("TOPLEFT", 1, -1)
    pdHead:SetPoint("TOPRIGHT", -1, -1)
    pdHead:SetHeight(36)
    local pdHeadBg = UI.Crisp(pdHead:CreateTexture(nil, "BACKGROUND"))
    pdHeadBg:SetAllPoints()
    UI.RegisterSurface(pdHead, "bar", { bgTex = pdHeadBg, alpha = 0.56 })

    ui.pdTitle = UI.MakeLabel(pdHead, 12, 0.96, 0.98, 1.0, 0.96)
    ui.pdTitle:SetPoint("LEFT", 12, 0)
    ui.pdTitle:SetText("角色装备面板")

    ui.pdAllBtn = UI.MakeButton(pdHead, 64, 22, "全部部位", "subtle")
    ui.pdAllBtn:SetPoint("RIGHT", -8, 0)
    ui.pdAllBtn.label:SetFontObject(UI.Font(11))
    ui.pdAllBtn:SetScript("OnClick", function()
        selectedSlot = 0
        scrollOffset = 0
        G.RefreshUI()
    end)

    ui.pdBadge = UI.MakeLabel(pdHead, 11, 0.72, 0.78, 0.88, 0.92)
    ui.pdBadge:SetPoint("RIGHT", ui.pdAllBtn, "LEFT", -8, 0)

    local pdRule = UI.MakeGlowRule(leftCard, 180, 0.74)
    pdRule:SetPoint("TOPLEFT", 1, -37)
    pdRule:SetPoint("TOPRIGHT", -1, -37)

    -- Left bottom action bar
    local leftFoot = CreateFrame("Frame", nil, leftCard)
    leftFoot:SetPoint("BOTTOMLEFT", 10, 8)
    leftFoot:SetPoint("BOTTOMRIGHT", -10, 8)
    leftFoot:SetHeight(26)

    local btnCheckMiss = UI.MakeButton(leftFoot, 132, 24, "全选缺失附魔", "primary")
    btnCheckMiss:SetPoint("LEFT", 0, 0)
    btnCheckMiss.label:SetFontObject(UI.Font(11))
    btnCheckMiss:SetScript("OnClick", M.CheckPlan)

    local btnClearEnch = UI.MakeButton(leftFoot, 130, 24, "清空附魔勾选", "subtle")
    btnClearEnch:SetPoint("RIGHT", 0, 0)
    btnClearEnch.label:SetFontObject(UI.Font(11))
    btnClearEnch:SetScript("OnClick", function()
        G.ClearAllEnchantChecks()
        G.Toast("已清空附魔勾选", "ok")
    end)

    -- PaperDoll Stage (flanked slots + live 3D character model + bottom weapons)
    local stage = CreateFrame("Frame", nil, leftCard)
    stage:SetPoint("TOPLEFT", 1, -38)
    stage:SetPoint("BOTTOMRIGHT", -1, 38)
    ui.stage = stage

    -- Subtle inner stage backdrop for the 3D character model
    ui.model = UI.MakePlayerModel(stage)

    ui.pdSlots = UI.BuildPaperDollSlots(stage, CreatePaperDollSlot)

    -- Micro legend line at bottom of PaperDoll stage
    ui.pdLegend = UI.MakeLabel(stage, 10, 0.58, 0.66, 0.78, 0.88)
    ui.pdLegend:SetPoint("BOTTOM", 0, 4)
    ui.pdLegend:SetText(("|c%s缺|r未附 |c%s升|r可升 |c%s绿|r达标 · 左键查看 / 右键勾选 / 箭头换装"):format(
        UI.HEX.bad, UI.HEX.warn, UI.HEX.up))

    ---------------------------------------------------------------------------
    -- Right Glass Card: Global Optimal Enchants & Mats OR Slot Switcher
    ---------------------------------------------------------------------------
    local rightCard = UI.MakeGlassCard(page)
    rightCard:SetPoint("TOPLEFT", leftCard, "TOPRIGHT", 10, 0)
    rightCard:SetPoint("BOTTOMRIGHT", 0, 0)
    ui.rightCard = rightCard

    local head = CreateFrame("Frame", nil, rightCard)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(50)
    local headBg = UI.Crisp(head:CreateTexture(nil, "BACKGROUND"))
    headBg:SetAllPoints()
    UI.RegisterSurface(head, "bar", { bgTex = headBg, alpha = 0.56 })

    ui.headActRight = UI.MakeButton(head, 92, 24, "查看清单", "subtle")
    ui.headActRight:SetPoint("RIGHT", -12, 0)
    ui.headActRight.label:SetFontObject(UI.Font(11))
    ui.headActRight:SetScript("OnClick", function()
        if selectedSlot > 0 then
            local row = G.prepEnchantSlots and G.prepEnchantSlots[selectedSlot]
            if row and row.selected then G.SearchSingleEnchant(row.selected.ench, nil, row) end
        else
            G.SelectTab("cart", false)
        end
    end)

    ui.strategy = UI.AddChevron(UI.MakeButton(head, 76, 24, "按推荐", "primary"))
    ui.strategy:SetPoint("RIGHT", ui.headActRight, "LEFT", -6, 0)
    ui.strategy.label:SetFontObject(UI.Font(11))
    ui.strategy:SetScript("OnClick", function(self)
        local db = G.EnsurePrepDB()
        local function selectMode(mode)
            db.enchantPlanStrategy = mode
            scrollOffset = 0
            G.RefreshEnchantAudit()
            G.RefreshUI()
        end
        UI.ShowDropdown(self, {
            {text = "按推荐", sub = "优先选用专精指南首选", checked = db.enchantPlanStrategy ~= "price",
                onClick = function() selectMode(nil) end},
            {text = "按价格", sub = "在首选与次选之间比较完整报价", checked = db.enchantPlanStrategy == "price",
                onClick = function() selectMode("price") end},
        }, 275)
    end)

    ui.headBackBtn = UI.MakeButton(head, 86, 24, "← 返回全局", "primary")
    ui.headBackBtn:SetPoint("RIGHT", ui.headActRight, "LEFT", -6, 0)
    ui.headBackBtn.label:SetFontObject(UI.Font(11))
    ui.headBackBtn:SetScript("OnClick", function()
        selectedSlot = 0
        scrollOffset = 0
        G.RefreshUI()
    end)
    ui.headBackBtn:Hide()

    ui.mainTitle = UI.MakeLabel(head, 14, 1, 1, 1, 0.98)
    ui.mainTitle:SetPoint("TOPLEFT", 14, -9)
    ui.mainTitle:SetPoint("RIGHT", ui.headBackBtn, "LEFT", -8, 0)
    ui.mainTitle:SetJustifyH("LEFT")
    ui.mainTitle:SetWordWrap(false)
    UI.RegisterTitle(ui.mainTitle, false)

    ui.mainSub = UI.MakeLabel(head, 11, 0.68, 0.76, 0.86, 0.88)
    ui.mainSub:SetPoint("TOPLEFT", ui.mainTitle, "BOTTOMLEFT", 0, -4)
    ui.mainSub:SetPoint("RIGHT", ui.headBackBtn, "LEFT", -8, 0)
    ui.mainSub:SetJustifyH("LEFT")
    ui.mainSub:SetWordWrap(false)

    local hRule = UI.MakeGlowRule(rightCard, 220, 0.78)
    hRule:SetPoint("TOPLEFT", 1, -51)
    hRule:SetPoint("TOPRIGHT", -1, -51)

    local listHost = CreateFrame("Frame", nil, rightCard)
    listHost:SetPoint("TOPLEFT", 1, -73)
    listHost:SetPoint("BOTTOMRIGHT", -1, 26)
    ui.drawRows = UI.MakeRowPager(listHost)
    ui.listHost = listHost
    ui.columns = UI.MakePlanHeader(listHost)

    ui.emptyLabel = UI.MakeLabel(listHost, 12, 0.66, 0.74, 0.84, 0.88)
    ui.emptyLabel:SetPoint("CENTER", 0, 10)
    ui.emptyLabel:SetJustifyH("CENTER")
    ui.emptyLabel:SetText("当前筛选条件下没有需要处理的部位！\n\n可点击上方「清空筛选」查看全身所有部位。")
    ui.emptyLabel:Hide()

    ui.rows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Button", nil, listHost)
        r:SetHeight(ROW_H)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = UI.Crisp(r:CreateTexture(nil, "BACKGROUND"))
        r.bg:SetAllPoints()
        r.bar = UI.Crisp(r:CreateTexture(nil, "ARTWORK"))
        r.bar:SetPoint("TOPLEFT", 0, -2)
        r.bar:SetPoint("BOTTOMLEFT", 0, 2)
        r.bar:SetWidth(2)
        r.bar:Hide()

        r.icon = UI.MakeIconBox(r, 34)

        r.actBtn = UI.MakeButton(r, 50, 24, "换选", "subtle")
        r.actBtn.label:SetFontObject(UI.Font(11))

        r.check = UI.MakeCheck(r, 18, function(_, checked)
            if r._mode == "overview" and r._slotRow then
                G.SetEnchantChecked(r._slotRow.key, checked)
                G.RefreshUI()
            elseif r._mode == "detail" and r._slotRow and r._cand then
                if checked then
                    G.SetEnchantPick(r._slotRow.key, r._cand.spell, true)
                else
                    G.SetEnchantChecked(r._slotRow.key, false)
                end
                G.RefreshUI()
            end
        end)

        r.price = UI.MakeLabel(r, 12, 1, 0.84, 0.36, 0.96)
        r.price:SetWidth(72)
        r.price:SetJustifyH("RIGHT")

        r.kind = UI.MakeLabel(r, 10, 0.65, 0.75, 0.86, 0.88)
        r.kind:SetWidth(72)
        r.kind:SetJustifyH("RIGHT")
        r.quantity = UI.SetupPlanRow(r, r.actBtn, r.kind, function(qty)
            G.SetPlanSlotQty(r._slotRow.key, r._cand.spell, qty)
        end)

        r.line1 = UI.MakeLabel(r, 12, 0.96, 0.98, 1.0, 0.96)
        r.line1:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -2)
        r.line1:SetPoint("RIGHT", r.price, "LEFT", -8, 0)
        r.line1:SetJustifyH("LEFT")
        r.line1:SetWordWrap(false)

        r.line2 = UI.MakeLabel(r, 11, 0.70, 0.78, 0.88, 0.90)
        r.line2:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
        r.line2:SetPoint("RIGHT", r.kind, "LEFT", -8, 0)
        r.line2:SetJustifyH("LEFT")
        r.line2:SetWordWrap(false)

        r:SetScript("OnEnter", function(self)
            local c = UI.P.rowHover
            self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
            local ar, ag, ab = UI.Accent()
            self.bar:SetColorTexture(ar, ag, ab, 0.92)
            self.bar:Show()
            if self._ench then
                G.ShowEnchantTooltip(self, self._ench, self._slotRow)
            end
        end)
        r:SetScript("OnLeave", function(self)
            local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
            self.bg:SetColorTexture(z[1], z[2], z[3], z[4])
            if not self._isSelected then self.bar:Hide() end
            G.HideAllTooltips()
        end)
        r:SetScript("OnClick", function(self, btn)
            if self._mode == "detail" and btn == "RightButton" and self._cand then
                G.SearchSingleEnchant(self._cand.ench, nil, self._slotRow)
            elseif self.check:IsShown() then self.check:Toggle() end
        end)
        r.actBtn:SetScript("OnClick", function()
            if r._mode == "overview" and r._slotRow then
                ShowCandidates(r._slotRow)
            elseif r._mode == "detail" and r._cand then
                G.SearchSingleEnchant(r._cand.ench, nil, r._slotRow)
            end
        end)
        r:Hide()
        ui.rows[i] = r
    end

    local foot = CreateFrame("Frame", nil, rightCard)
    foot:SetPoint("BOTTOMLEFT", 12, 5)
    foot:SetPoint("BOTTOMRIGHT", -12, 5)
    foot:SetHeight(18)
    ui.footLeft = UI.MakeLabel(foot, 10, 0.56, 0.64, 0.74, 0.85)
    ui.footLeft:SetPoint("LEFT", 0, 0)
    ui.footRight = UI.MakeLabel(foot, 10, 0.56, 0.64, 0.74, 0.85)
    ui.footRight:SetPoint("RIGHT", 0, 0)
end

function M.Refresh()
    if not ui.bar then return end
    local db = G.EnsurePrepDB()
    local spec = G.GetActivePrepSpec()
    local curKey = G.GetActivePrepSpecKey()
    local stats = G.prepEnchantStats or { missing = 0, alt = 0, ok = 0, checked = 0 }
    local ar, ag, ab = UI.Accent()

    -- Top Spec & Filter Bar
    ui.autoBtn:SetKind(db.prepSpecAuto and "primary" or "subtle")
    local ownHit = false
    for _, b in ipairs(ui.specBtns) do
        if b:IsShown() then
            local active = (not db.prepSpecAuto) and (b._specKey == curKey)
            if active then ownHit = true end
            b:SetKind(active and "primary" or "subtle")
        end
    end
    if not db.prepSpecAuto and not ownHit and spec then
        ui.allSpecBtn.label:SetText(spec.name)
        ui.allSpecBtn:SetKind("primary")
    else
        ui.allSpecBtn.label:SetText("跨职业")
        ui.allSpecBtn:SetKind("default")
    end

    ui.swDeduct:SetChecked(db.prepDeductOwned, false)
    ui.swP2:SetChecked(db.prepIncludeP2, false)
    ui.swHideOk:SetChecked(db.prepHideOkEnchants, false)

    local hasFilter = (selectedSlot > 0) or db.prepHideOkEnchants or db.prepIncludeP2 or (not db.prepDeductOwned) or db.enchantPlanStrategy == "price"
    ui.resetBtn:SetKind(hasFilter and "default" or "subtle")

    -- Left Card Header & PaperDoll Layout
    local pName = UnitName("player") or "角色装备"
    ui.pdTitle:SetText(pName)
    ui.pdBadge:SetText(("缺|c%s%d|r 选|c%s%d|r"):format(
        stats.missing > 0 and UI.HEX.bad or UI.HEX.up, stats.missing, UI.AccentHex(0.24), stats.checked))
    ui.pdAllBtn:SetKind(selectedSlot > 0 and "primary" or "subtle")

    UI.LayoutPaperDollSlots(ui.stage, ui.pdSlots)
    UI.RefreshPlayerModel(ui.model)

    -- Paint equipment and display-only slots
    for _, b in ipairs(ui.pdSlots or {}) do
        local row = b._enchKey and G.prepEnchantByKey and G.prepEnchantByKey[b._enchKey] or nil
        b._rowData = row

        if row then
            b:SetAlpha(1)
            if row.equipped then
                b.icon:SetTexture(row.equipped.icon or G.EmptyInvSlotTexture(b._invSlot))
                b.icon:SetDesaturated(false)
                b.icon:SetAlpha(1)
            else
                b.icon:SetTexture(G.EmptyInvSlotTexture(b._invSlot))
                b.icon:SetDesaturated(true)
                b.icon:SetAlpha(0.45)
            end

            local isSel = (selectedSlot == row.index)
            b.selGlow:SetShown(isSel)
            if isSel then
                UI.SetBorderColor(b.selGlow, ar, ag, ab, 1)
                UI.SetBorderColor(b, ar, ag, ab, 1)
            elseif row.status == "missing" then
                UI.SetBorderColor(b, UI.COLORS.bad[1], UI.COLORS.bad[2], UI.COLORS.bad[3], 0.95)
            elseif row.status == "alt" then
                UI.SetBorderColor(b, UI.COLORS.warn[1], UI.COLORS.warn[2], UI.COLORS.warn[3], 0.92)
            elseif row.status == "ok" then
                UI.SetBorderColor(b, UI.COLORS.up[1], UI.COLORS.up[2], UI.COLORS.up[3], 0.85)
            else
                UI.SetBorderColor(b, 0.34, 0.42, 0.54, 0.50)
            end

            -- Corner status badge
            if row.status == "missing" then
                b.stBadge.bg:SetColorTexture(0.68, 0.12, 0.12, 0.96)
                b.stBadge.txt:SetText("缺")
                b.stBadge.txt:SetTextColor(1, 0.86, 0.84, 1)
                b.stBadge.txt:Show()
                b.stBadge.okTex:Hide()
                b.stBadge:Show()
            elseif row.status == "alt" then
                b.stBadge.bg:SetColorTexture(0.60, 0.38, 0.06, 0.96)
                b.stBadge.txt:SetText("升")
                b.stBadge.txt:SetTextColor(1, 0.92, 0.68, 1)
                b.stBadge.txt:Show()
                b.stBadge.okTex:Hide()
                b.stBadge:Show()
            elseif row.status == "ok" then
                b.stBadge.bg:SetColorTexture(0.08, 0.42, 0.22, 0.96)
                b.stBadge.txt:Hide()
                b.stBadge.okTex:Show()
                b.stBadge:Show()
            else
                b.stBadge:Hide()
            end

            b.chkBadge:SetShown(row.checked and true or false)
        else
            -- Display-only slots retain their equipped item tooltip.
            local tex = GetInventoryItemTexture("player", b._invSlot)
            b.icon:SetTexture(tex or G.EmptyInvSlotTexture(b._invSlot))
            b.icon:SetDesaturated(true)
            b.icon:SetAlpha(0.55)
            b:SetAlpha(0.45)
            b.selGlow:Hide()
            b.stBadge:Hide()
            b.chkBadge:Hide()
            UI.SetBorderColor(b, 0.30, 0.36, 0.46, 0.42)
        end
    end

    -- Right Card: Global Optimal Enchants + Full Materials OR Single-Slot Candidate Switcher
    local visRows = VisibleRowCount()
    local items = {}
    local slotRow = (selectedSlot > 0) and (G.prepEnchantSlots and G.prepEnchantSlots[selectedSlot]) or nil

    ui.strategy:SetShown(not slotRow)
    ui.strategy.label:SetText(db.enchantPlanStrategy == "price" and "按价格" or "按推荐")
    if slotRow then
        ui.mainTitle:ClearAllPoints()
        ui.mainTitle:SetPoint("TOPLEFT", 14, -9)
        ui.mainTitle:SetPoint("RIGHT", ui.headBackBtn, "LEFT", -8, 0)
        ui.mainSub:ClearAllPoints()
        ui.mainSub:SetPoint("TOPLEFT", ui.mainTitle, "BOTTOMLEFT", 0, -4)
        ui.mainSub:SetPoint("RIGHT", ui.headBackBtn, "LEFT", -8, 0)
        ui.mainTitle:SetText(("%s · 候选附魔切换"):format(slotRow.slotName))
        local eqStr = slotRow.equipped and UI.ColoredItemName(slotRow.equipped) or ("|c%s%s|r"):format(UI.HEX.dim, slotRow.naReason or "未装备")
        ui.mainSub:SetText(("当前装备：%s  ·  %s%s"):format(
            eqStr, StatusTag(slotRow.status),
            slotRow.curEnchName and (" (" .. slotRow.curEnchName .. ")") or ""))
        ui.headBackBtn:Show()
        ui.headActRight.label:SetText("单买此附魔")
        ui.headActRight:SetEnabled(slotRow.selected ~= nil and G.GetEnchantNeedQty(slotRow, slotRow.selected.ench) > 0)
        for _, cand in ipairs(slotRow.candidates or {}) do
            items[#items + 1] = { mode = "detail", slotRow = slotRow, cand = cand }
        end
    else
        ui.mainTitle:ClearAllPoints()
        ui.mainTitle:SetPoint("TOPLEFT", 14, -9)
        ui.mainTitle:SetPoint("RIGHT", ui.strategy, "LEFT", -8, 0)
        ui.mainSub:ClearAllPoints()
        ui.mainSub:SetPoint("TOPLEFT", ui.mainTitle, "BOTTOMLEFT", 0, -4)
        ui.mainSub:SetPoint("RIGHT", ui.strategy, "LEFT", -8, 0)
        ui.mainTitle:SetText(("全身附魔方案 · %s"):format(spec and spec.name or ""))
        ui.mainSub:SetText(("|c%s达标 %d|r · |c%s可升级 %d|r · |c%s未附魔 %d|r · 已勾选 %d 项"):format(
            UI.HEX.up, stats.ok, UI.HEX.warn, stats.alt, UI.HEX.bad, stats.missing, stats.checked))
        ui.headBackBtn:Hide()
        ui.headActRight.label:SetText("合并清单/喊话")
        ui.headActRight:SetEnabled(true)
        for _, row in ipairs(G.prepEnchantSlots or {}) do
            local show = true
            if db.prepHideOkEnchants and (row.status == "ok" or row.status == "na") then
                show = false
            end
            if show then
                items[#items + 1] = { mode = "overview", slotRow = row }
            end
        end
    end

    local enchanter = G.Workshop and G.Workshop:HasEnchanting()
    ui.enchanter = enchanter
    local haveRecipes = enchanter and G.LoadModule("professions")
    local actionWidth = enchanter and 116 or 60
    ui.columns.action:SetWidth(actionWidth)
    local maxOff = math.max(0, #items - visRows)
    ui.drawRows(scrollOffset, maxOff, function(offset)
        local readRecipe = haveRecipes and G.Workshop:AuditEnchantReader()
        scrollOffset = offset
        ui.emptyLabel:SetShown(#items == 0)

        for i = 1, MAX_ROWS do
            local r = ui.rows[i]
            local entry = (i <= visRows) and items[scrollOffset + i] or nil
            if entry then
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
                r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
                r._mode = entry.mode
                r._slotRow = entry.slotRow
                local candidate = entry.cand or r._slotRow.selected
                r.columns.action:SetWidth(actionWidth)
                local qty = candidate and G.GetPlanSlotQty(r._slotRow.key, candidate.spell) or 1
                local need = candidate and G.GetEnchantNeedQty(r._slotRow, candidate.ench, qty) or 0
                r.actBtn:SetEnabled(entry.mode == "overview" or need > 0)
                local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                r.bg:SetColorTexture(z[1], z[2], z[3], z[4])

                if entry.mode == "overview" then
                    local sr = entry.slotRow
                    local sel = sr.selected
                    r._cand = sel
                    r._ench = sel and sel.ench or nil
                    r._isSelected = sr.checked
                    if sr.checked then
                        r.bar:SetColorTexture(UI.COLORS.up[1], UI.COLORS.up[2], UI.COLORS.up[3], 0.90)
                        r.bar:Show()
                    else
                        r.bar:Hide()
                    end
                    if sel then
                        r.icon:SetItem(sel.ench.itemID, sel.ench.itemID and ("item:" .. sel.ench.itemID) or nil, sel.icon, sr.enchantable and 2 or 0, not sr.enchantable)
                        local p2Tag = (sel.ench.phase or 1) >= 2 and (" |c%s[P2]|r"):format(UI.HEX.warn) or ""
                        local statBadge = (sel.stats ~= "" and (" |c%s(%s)|r"):format(UI.HEX.up, sel.stats)) or ""
                        local choice = sr.manualPick and "自选" or (sel.tier == "fallback" and "部位备选")
                            or (sel.rank == 2 and "次选")
                        local customTag = choice and (" |c%s%s|r"):format(UI.AccentHex(0.24), choice) or ""
                        r.line1:SetText(("|c%s[%s]|r %s%s%s%s  %s"):format(
                            UI.HEX.dim, sr.slotShort, sel.name, statBadge, customTag, p2Tag, StatusTag(sr.status)))
                        r.check:SetShown(sr.enchantable)
                        r.check:SetChecked(sr.checked)
                        r.actBtn:Show()
                        r.actBtn.label:SetText(#(sr.candidates or {}) > 1 and ("换选(%d)"):format(#sr.candidates) or "详情")
                    else
                        r.icon:SetItem(nil, nil, G.EmptyInvSlotTexture(sr.invSlot), nil, true)
                        r.line1:SetText(("|c%s[%s]|r |c%s%s|r"):format(UI.HEX.dim, sr.slotShort, UI.HEX.dim, sr.naReason or "不可附魔"))
                        r.line2:SetText("")
                        r.price:SetText("")
                        r.kind:SetText("")
                        r.check:Hide()
                        r.actBtn:SetShown(sr.enchantable and #(sr.candidates or {}) > 0)
                        r.actBtn.label:SetText("换选")
                    end
                else
                    local sr = entry.slotRow
                    local c = entry.cand
                    local isPicked = (sr.selected and sr.selected.spell == c.spell)
                    r._cand = c
                    r._ench = c.ench
                    r._isSelected = isPicked
                    if isPicked then
                        r.bar:SetColorTexture(ar, ag, ab, 0.96)
                        r.bar:Show()
                    else
                        r.bar:Hide()
                    end
                    r.icon:SetItem(c.ench.itemID, c.ench.itemID and ("item:" .. c.ench.itemID) or nil, c.icon, isPicked and 3 or 2, false)
                    local tag = c.isGuide and (c.rank == 1 and "★ 指南首选" or "指南备选")
                        or (c.tier == "fallback" and "部位备选")
                        or (c.tier == "budget" and "同效果次选" or "手动备选")
                    local rankTag = (" |c%s%s|r"):format(c.isGuide and c.rank == 1 and UI.HEX.gold or UI.AccentHex(0.22), tag)
                    local p2Tag = (c.ench.phase or 1) >= 2 and (" |c%s[P2]|r"):format(UI.HEX.warn) or ""
                    local statBadge = (c.stats ~= "" and (" |c%s(%s)|r"):format(UI.HEX.up, c.stats)) or ""
                    r.line1:SetText(c.name .. statBadge .. rankTag .. p2Tag)
                    r.check:SetShown(sr.enchantable)
                    r.check:SetChecked(c == sr.cartCandidate)
                    r.actBtn:Show()
                    r.actBtn.label:SetText(need > 0 and "单买" or "已满足")
                end
                if candidate then
                    if need == 0 then
                        r.price:SetText(("|c%s已满足|r"):format(UI.HEX.up))
                        r.kind:SetText("无需采购")
                        r.line2:SetText("当前附魔：" .. (r._slotRow.curEnchName or candidate.name))
                    else
                        local applied = need < qty and ("已满足 1 · 待附 %d · "):format(need) or ""
                        r.line2:SetText(applied .. FormatReagentsFull(candidate.ench, need))
                        r.price:SetText(candidate.hasPrice and UI.Money(candidate.cost * need, true) or ("|c%s—|r"):format(UI.HEX.dim))
                        r.kind:SetText(KindBadge(candidate.ench) .. (candidate.hasBop and (" |c%s拾绑|r"):format(UI.HEX.warn) or ""))
                    end
                end
                BindEnchantButton(r, enchanter, readRecipe)
                r.quantity:Bind(r._cand and r._slotRow.enchantable and (r._slotRow.key .. "/" .. r._cand.spell) or nil, qty)
                r:Show()
            else
                r:Hide()
            end
        end

        if #items > 0 then
            local first = scrollOffset + 1
            local last = math.min(#items, scrollOffset + visRows)
            ui.footLeft:SetText(("第 %d-%d / %d 项%s"):format(first, last, #items, maxOff > 0 and " · 滚轮翻页" or ""))
        else
            ui.footLeft:SetText("0 项")
        end
        ui.columns.actionLabel:SetText((slotRow or enchanter) and "操作" or "换选")
        ui.footRight:SetText(slotRow and "点击行选用或取消 · 右键单买" or "点击行勾选 · 换选查看候选")
    end)
end

function M.CheckPlan()
    local n = G.CheckAllMissingEnchants(false)
    if n > 0 then
        G.Toast(("已勾选 %d 个未附魔部位（原材料已自动汇总）"):format(n), "ok")
    else
        local m = G.CheckAllMissingEnchants(true)
        G.Toast(m > 0 and ("已勾选 %d 个可升级部位"):format(m) or "全身附魔均已达标！", "ok")
    end
end

G.RegisterModule("enchant", addonName)
