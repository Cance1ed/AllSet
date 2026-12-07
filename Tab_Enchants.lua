local _, G = ...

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

-- PaperDoll column definitions matching Blizzard CharacterFrame (C key)
local LEFT_COL = {
    { invSlot = 1,  enchKey = "head",     short = "头部" },
    { invSlot = 2,  enchKey = "neck",     short = "颈部" },
    { invSlot = 3,  enchKey = "shoulder", short = "肩部" },
    { invSlot = 15, enchKey = "back",     short = "披风" },
    { invSlot = 5,  enchKey = "chest",    short = "胸部" },
    { invSlot = 9,  enchKey = "wrist",    short = "手腕" },
}
local RIGHT_COL = {
    { invSlot = 10, enchKey = "hands", short = "手部" },
    { invSlot = 6,  enchKey = nil,     short = "腰部" },
    { invSlot = 7,  enchKey = "legs",  short = "腿部" },
    { invSlot = 8,  enchKey = "feet",  short = "脚部" },
    { invSlot = 11, enchKey = nil,     short = "戒指1" },
    { invSlot = 12, enchKey = nil,     short = "戒指2" },
}
local WEAPON_ROW = {
    { invSlot = 16, enchKey = "mainhand", short = "主手" },
    { invSlot = 17, enchKey = "offhand",  short = "副手" },
    { invSlot = 18, enchKey = "ranged",   short = "远程" },
}

local function ApplyCheckTexture(tex)
    local ok = pcall(tex.SetAtlas, tex, "common-icon-checkmark")
    if not ok or not tex:GetAtlas() then
        tex:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
end

local function FormatReagentsFull(ench)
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
            parts[#parts + 1] = ("%s×%d%s"):format(nm, rg.count or 1, rg.bop and "[拾绑]" or "")
        end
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

local lastModelSig = nil

local function BuildEquipSig()
    local parts = {}
    for s = 1, 18 do
        parts[s] = tostring(GetInventoryItemID("player", s) or 0)
    end
    return table.concat(parts, ":")
end

local function RefreshPlayerModel(force)
    local model = ui.model
    if not model or not model:IsVisible() then return end
    local sig = BuildEquipSig()
    if not force and sig == lastModelSig then return end
    lastModelSig = sig
    pcall(function()
        model:ClearModel()
        model:SetUnit("player")
        if model.SetPortraitZoom then model:SetPortraitZoom(0) end
        if model.SetCamDistanceScale then model:SetCamDistanceScale(1.08) end
        if model.SetPosition then model:SetPosition(0, 0, -0.06) end
        model:SetFacing(model._facing or 0.12)
    end)
end

local function CreatePaperDollSlot(parent, spec, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b._invSlot = spec.invSlot
    b._enchKey = spec.enchKey
    b._short = spec.short

    b.bg = UI.Crisp(b:CreateTexture(nil, "BACKGROUND"))
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.03, 0.04, 0.06, 0.96)

    b.icon = UI.Crisp(b:CreateTexture(nil, "ARTWORK"))
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Selection outer highlight ring (2px)
    b.selGlow = CreateFrame("Frame", nil, b)
    b.selGlow:SetPoint("TOPLEFT", -2, 2)
    b.selGlow:SetPoint("BOTTOMRIGHT", 2, -2)
    b.selGlow:SetFrameLevel((b:GetFrameLevel() or 1) + 2)
    b.selGlow:EnableMouse(false)
    UI.AddBorder(b.selGlow, UI.COLORS.accent[1], UI.COLORS.accent[2], UI.COLORS.accent[3], 1, 2)
    b.selGlow:Hide()

    b.bdr = UI.AddBorder(b, 0.36, 0.48, 0.64, 0.72, 1)

    -- Hover veil
    b.hov = UI.Crisp(b:CreateTexture(nil, "HIGHLIGHT"))
    b.hov:SetAllPoints()
    b.hov:SetColorTexture(1, 1, 1, 0.12)

    -- Bottom dark micro-label strip (e.g. 头部 / 主手)
    local lblBg = UI.Crisp(b:CreateTexture(nil, "OVERLAY", nil, 1))
    lblBg:SetPoint("BOTTOMLEFT", 2, 2)
    lblBg:SetPoint("BOTTOMRIGHT", -2, 2)
    lblBg:SetHeight(12)
    lblBg:SetColorTexture(0.02, 0.03, 0.05, 0.80)

    b.slotLbl = UI.MakeLabel(b, 9, 0.86, 0.91, 0.98, 0.95)
    b.slotLbl:SetPoint("BOTTOM", 0, 3)
    b.slotLbl:SetText(spec.short)

    -- Top-right status badge (缺 / 升 / native checkmark texture)
    local stBadge = CreateFrame("Frame", nil, b)
    stBadge:SetSize(15, 14)
    stBadge:SetPoint("TOPRIGHT", -1, -1)
    stBadge:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    stBadge:EnableMouse(false)
    stBadge.bg = UI.Crisp(stBadge:CreateTexture(nil, "BACKGROUND"))
    stBadge.bg:SetAllPoints()
    UI.AddBorder(stBadge, 0, 0, 0, 0.85, 1)
    stBadge.txt = UI.MakeLabel(stBadge, 9, 1, 1, 1, 1)
    stBadge.txt:SetPoint("CENTER", 0, 0)
    stBadge.okTex = stBadge:CreateTexture(nil, "OVERLAY")
    stBadge.okTex:SetSize(12, 12)
    stBadge.okTex:SetPoint("CENTER", 0, 0)
    ApplyCheckTexture(stBadge.okTex)
    stBadge.okTex:SetVertexColor(0.38, 0.96, 0.62, 1)
    stBadge.okTex:Hide()
    stBadge:Hide()
    b.stBadge = stBadge

    -- Top-left shopping-checked indicator
    local chkBadge = CreateFrame("Frame", nil, b)
    chkBadge:SetSize(14, 14)
    chkBadge:SetPoint("TOPLEFT", 1, -1)
    chkBadge:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    chkBadge:EnableMouse(false)
    chkBadge.bg = UI.Crisp(chkBadge:CreateTexture(nil, "BACKGROUND"))
    chkBadge.bg:SetAllPoints()
    chkBadge.bg:SetColorTexture(0.10, 0.56, 0.30, 0.96)
    UI.AddBorder(chkBadge, 0.42, 0.96, 0.64, 1, 1)
    chkBadge.mark = chkBadge:CreateTexture(nil, "OVERLAY")
    chkBadge.mark:SetSize(12, 12)
    chkBadge.mark:SetPoint("CENTER", 0, 0)
    ApplyCheckTexture(chkBadge.mark)
    chkBadge.mark:SetVertexColor(1, 1, 1, 1)
    chkBadge:Hide()
    b.chkBadge = chkBadge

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
    resetBtn._tipBody = "返回全部位默认最优附魔总览，关闭「仅缺附魔」「含P2+」，恢复默认扣减库存。"
    resetBtn:SetScript("OnClick", function()
        local db = G.EnsurePrepDB()
        selectedSlot = 0
        scrollOffset = 0
        db.prepHideOkEnchants = false
        db.prepIncludeP2 = false
        db.prepDeductOwned = true
        G.RefreshPrepData()
        G.Toast("已清空筛选，恢复全部位默认最优总览", "ok")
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
    btnCheckMiss:SetScript("OnClick", function()
        local n = G.CheckAllMissingEnchants(false)
        if n > 0 then
            G.Toast(("已勾选 %d 个未附魔部位（原材料已自动汇总）"):format(n), "ok")
        else
            local m = G.CheckAllMissingEnchants(true)
            G.Toast(m > 0 and ("已勾选 %d 个可升级部位"):format(m) or "全身附魔均已达标！", "ok")
        end
    end)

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
    local modelHost = CreateFrame("Frame", nil, stage)
    modelHost:SetPoint("TOPLEFT", 60, -10)
    modelHost:SetPoint("BOTTOMRIGHT", -60, 74)
    local mBg = UI.Crisp(modelHost:CreateTexture(nil, "BACKGROUND"))
    mBg:SetAllPoints()
    mBg:SetColorTexture(0.02, 0.03, 0.05, 0.48)
    UI.AddBorder(modelHost, UI.P.line[1], UI.P.line[2], UI.P.line[3], 0.20)
    UI.AddTopWash(modelHost, 54, 0.10)

    local model = CreateFrame("PlayerModel", nil, modelHost)
    model:SetPoint("TOPLEFT", 2, -2)
    model:SetPoint("BOTTOMRIGHT", -2, 2)
    model:EnableMouse(true)
    model._facing = 0.12
    model:SetScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" then
            self._dragging = true
            self._dragX = GetCursorPosition()
        end
    end)
    model:SetScript("OnMouseUp", function(self) self._dragging = false end)
    model:SetScript("OnUpdate", function(self)
        if not self._dragging then return end
        local cx = GetCursorPosition()
        local dx = (cx - (self._dragX or cx)) * 0.015
        self._dragX = cx
        self._facing = (self._facing or 0.12) + dx
        pcall(self.SetFacing, self, self._facing)
    end)
    model:SetScript("OnShow", function() C_Timer.After(0, function() RefreshPlayerModel(true) end) end)
    ui.model = model

    -- Build all 15 PaperDoll slot buttons
    ui.pdSlots = {}
    for i, spec in ipairs(LEFT_COL) do
        local b = CreatePaperDollSlot(stage, spec, 42)
        b._col, b._idx = "L", i
        ui.pdSlots[#ui.pdSlots + 1] = b
    end
    for i, spec in ipairs(RIGHT_COL) do
        local b = CreatePaperDollSlot(stage, spec, 42)
        b._col, b._idx = "R", i
        ui.pdSlots[#ui.pdSlots + 1] = b
    end
    for i, spec in ipairs(WEAPON_ROW) do
        local b = CreatePaperDollSlot(stage, spec, 44)
        b._col, b._idx = "W", i
        ui.pdSlots[#ui.pdSlots + 1] = b
    end

    -- Micro legend line at bottom of PaperDoll stage
    ui.pdLegend = UI.MakeLabel(stage, 10, 0.58, 0.66, 0.78, 0.88)
    ui.pdLegend:SetPoint("BOTTOM", 0, 4)
    ui.pdLegend:SetText(("|c%s缺|r 未附  |c%s升|r 可升  |c%s绿|r 达标 · 左键切换 / 右键勾选"):format(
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
            if row and row.selected then G.SearchSingleEnchant(row.selected.ench) end
        else
            G.SelectTab("cart", false)
        end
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
    listHost:SetPoint("TOPLEFT", 1, -53)
    listHost:SetPoint("BOTTOMRIGHT", -1, 26)
    listHost:EnableMouseWheel(true)
    listHost:SetScript("OnMouseWheel", function(_, delta)
        scrollOffset = math.max(0, scrollOffset - delta * 2)
        M.Refresh()
    end)
    ui.listHost = listHost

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
        r.icon:SetPoint("LEFT", 12, 0)

        r.actBtn = UI.MakeButton(r, 50, 24, "换选", "subtle")
        r.actBtn:SetPoint("RIGHT", -10, 0)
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
        r.check:SetPoint("RIGHT", r.actBtn, "LEFT", -8, 0)

        r.price = UI.MakeLabel(r, 12, 1, 0.84, 0.36, 0.96)
        r.price:SetPoint("RIGHT", r.check, "LEFT", -8, 8)
        r.price:SetWidth(72)
        r.price:SetJustifyH("RIGHT")

        r.kind = UI.MakeLabel(r, 10, 0.65, 0.75, 0.86, 0.88)
        r.kind:SetPoint("RIGHT", r.check, "LEFT", -8, -8)
        r.kind:SetWidth(72)
        r.kind:SetJustifyH("RIGHT")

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
            if self._mode == "overview" and self._slotRow then
                if btn == "RightButton" then
                    if self._slotRow.enchantable and self._slotRow.selected then
                        G.SetEnchantChecked(self._slotRow.key, not self._slotRow.checked)
                        G.RefreshUI()
                    end
                else
                    selectedSlot = self._slotRow.index
                    scrollOffset = 0
                    G.RefreshUI()
                end
            elseif self._mode == "detail" and self._slotRow and self._cand then
                if btn == "RightButton" then
                    G.SearchSingleEnchant(self._cand.ench)
                else
                    G.SetEnchantPick(self._slotRow.key, self._cand.spell, true)
                    G.RefreshUI()
                end
            end
        end)
        r.actBtn:SetScript("OnClick", function()
            if r._mode == "overview" and r._slotRow then
                selectedSlot = r._slotRow.index
                scrollOffset = 0
                G.RefreshUI()
            elseif r._mode == "detail" and r._cand then
                G.SearchSingleEnchant(r._cand.ench)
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

local function LayoutPaperDollSlots()
    if not ui.stage then return end
    local stageH = ui.stage:GetHeight() or 384
    -- Reserve bottom 72px for weapon row (44) + legend (18) + margins
    local colH = math.max(220, stageH - 76)
    local slotSz = math.max(34, math.min(44, math.floor((colH - 24) / 6)))
    local gap = math.max(4, math.floor((colH - slotSz * 6) / 6))
    local topPad = math.max(6, math.floor((colH - (slotSz * 6 + gap * 5)) * 0.5))

    for _, b in ipairs(ui.pdSlots or {}) do
        b:ClearAllPoints()
        if b._col == "L" then
            b:SetSize(slotSz, slotSz)
            b:SetPoint("TOPLEFT", ui.stage, "TOPLEFT", 10, -(topPad + (b._idx - 1) * (slotSz + gap)))
        elseif b._col == "R" then
            b:SetSize(slotSz, slotSz)
            b:SetPoint("TOPRIGHT", ui.stage, "TOPRIGHT", -10, -(topPad + (b._idx - 1) * (slotSz + gap)))
        else
            local wSz = math.min(44, slotSz + 2)
            local wGap = 16
            local totalW = wSz * 3 + wGap * 2
            local startX = math.floor(((ui.stage:GetWidth() or (LEFT_W - 2)) - totalW) * 0.5)
            b:SetSize(wSz, wSz)
            b:SetPoint("BOTTOMLEFT", ui.stage, "BOTTOMLEFT", startX + (b._idx - 1) * (wSz + wGap), 22)
        end
    end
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

    local hasFilter = (selectedSlot > 0) or db.prepHideOkEnchants or db.prepIncludeP2 or (not db.prepDeductOwned)
    ui.resetBtn:SetKind(hasFilter and "default" or "subtle")

    -- Left Card Header & PaperDoll Layout
    local pName = UnitName("player") or "角色装备"
    ui.pdTitle:SetText(pName)
    ui.pdBadge:SetText(("缺|c%s%d|r 选|c%s%d|r"):format(
        stats.missing > 0 and UI.HEX.bad or UI.HEX.up, stats.missing, UI.AccentHex(0.24), stats.checked))
    ui.pdAllBtn:SetKind(selectedSlot > 0 and "primary" or "subtle")

    LayoutPaperDollSlots()
    RefreshPlayerModel()

    -- Paint all 15 PaperDoll slots (12 enchantable + 3 dimmed reference slots)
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
            -- Non-enchantable reference slots (Waist, Ring1, Ring2) keep the authentic C-panel layout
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
        ui.headActRight:SetEnabled(slotRow.selected ~= nil)
        for _, cand in ipairs(slotRow.candidates or {}) do
            items[#items + 1] = { mode = "detail", slotRow = slotRow, cand = cand }
        end
    else
        ui.mainTitle:ClearAllPoints()
        ui.mainTitle:SetPoint("TOPLEFT", 14, -9)
        ui.mainTitle:SetPoint("RIGHT", ui.headActRight, "LEFT", -8, 0)
        ui.mainSub:ClearAllPoints()
        ui.mainSub:SetPoint("TOPLEFT", ui.mainTitle, "BOTTOMLEFT", 0, -4)
        ui.mainSub:SetPoint("RIGHT", ui.headActRight, "LEFT", -8, 0)
        ui.mainTitle:SetText(("全局最优附魔方案 · %s"):format(spec and spec.name or ""))
        ui.mainSub:SetText(("|c%s达标 %d|r · |c%s可升级 %d|r · |c%s未附魔 %d|r · 已勾选 %d 项（已列出最优附魔与所需材料）"):format(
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

    local maxOff = math.max(0, #items - visRows)
    scrollOffset = math.max(0, math.min(maxOff, scrollOffset))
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
                    local customTag = (sel.rank and sel.rank > 1) and (" |c%s自选|r"):format(UI.AccentHex(0.24)) or ""
                    r.line1:SetText(("|c%s[%s]|r %s%s%s%s  %s"):format(
                        UI.HEX.dim, sr.slotShort, sel.name, statBadge, customTag, p2Tag, StatusTag(sr.status)))
                    r.line2:SetText(FormatReagentsFull(sel.ench))
                    r.price:SetText(sel.hasPrice and UI.Money(sel.cost) or ("|c%s—|r"):format(UI.HEX.dim))
                    r.kind:SetText(KindBadge(sel.ench) .. (sel.hasBop and (" |c%s拾绑|r"):format(UI.HEX.warn) or ""))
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
                    r.actBtn:Hide()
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
                local rankTag = c.rank == 1 and (" |c%s★ 最优|r"):format(UI.HEX.gold) or (c.isGuide and (" |c%s备选|r"):format(UI.AccentHex(0.22)) or "")
                local p2Tag = (c.ench.phase or 1) >= 2 and (" |c%s[P2]|r"):format(UI.HEX.warn) or ""
                local statBadge = (c.stats ~= "" and (" |c%s(%s)|r"):format(UI.HEX.up, c.stats)) or ""
                r.line1:SetText(c.name .. statBadge .. rankTag .. p2Tag)
                r.line2:SetText(FormatReagentsFull(c.ench))
                r.price:SetText(c.hasPrice and UI.Money(c.cost) or ("|c%s—|r"):format(UI.HEX.dim))
                r.kind:SetText(KindBadge(c.ench) .. (c.hasBop and (" |c%s拾绑|r"):format(UI.HEX.warn) or ""))
                r.check:Show()
                r.check:SetChecked(isPicked and sr.checked)
                r.actBtn:Show()
                r.actBtn.label:SetText("单买")
            end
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
    ui.footRight:SetText(slotRow
        and "左键选用并勾选 · 再次点击左侧该部位或「← 返回全局」退出"
        or "点击左侧部位或列表行切换附魔 · 右键快速勾选采购")
end
