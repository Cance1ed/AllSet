local _, G = ...

-------------------------------------------------------------------------------
-- AllSet · Tab 3: 拍卖配装 (AH BoE Gear Upgrade Picker)
--   * Top glass strip: Role scoring profile, Target Lv stepper, Budget cap,
--     and 3 smooth sliding switches (本命护甲 / 隐藏低级 / 仅看提升)
--   * Left glass card: "全部升级" overview + 17 compact equipment slots
--   * Right glass card: Search, Sort menu, spacious 48px rows + dual tooltips
-------------------------------------------------------------------------------

local UI = G.UI
local M = {}
G.Tabs = G.Tabs or {}
G.Tabs.gear = M

local ROW_H = 48
local MAX_ROWS = 14
local NAV_W = 238

local BUDGET_STEPS = { 0, 5, 15, 50, 150, 500 }
local SORT_OPTIONS = {
    { key = "delta", label = "提升幅度" },
    { key = "score", label = "装备评分" },
    { key = "value", label = "性价比" },
    { key = "price", label = "一口价" },
    { key = "level", label = "需求等级" },
}

local selectedSlot = 0 -- 0 = all upgrades, 1..17 = specific slot
local scrollOffset = 0
local ui = {}

local function VisibleRowCount()
    local h = (ui.listHost and ui.listHost:GetHeight()) or 380
    return math.max(1, math.min(MAX_ROWS, math.floor(h / ROW_H)))
end

local function SortLabel(key)
    for _, o in ipairs(SORT_OPTIONS) do
        if o.key == key then return o.label end
    end
    return "提升幅度"
end

function M.Build(page)
    ---------------------------------------------------------------------------
    -- Top 36px Glass Control Strip
    ---------------------------------------------------------------------------
    local bar = UI.MakeGlassCard(page)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight(36)
    ui.bar = bar

    ui.profBtn = UI.AddChevron(UI.MakeButton(bar, 118, 24, "专精", "default"))
    ui.profBtn:SetPoint("LEFT", 8, 0)
    ui.profBtn.label:SetFontObject(UI.Font(11))
    ui.profBtn:SetScript("OnClick", function(self)
        if G.ShowGearSpecDropdown then
            G.ShowGearSpecDropdown(self, function() scrollOffset = 0 end)
        else
            G.ShowRoleProfileDropdown(self, function() scrollOffset = 0 end)
        end
    end)

    ui.lvDown = UI.MakeButton(bar, 22, 24, "<", "subtle")
    ui.lvDown:SetPoint("LEFT", ui.profBtn, "RIGHT", 6, 0)
    ui.lvDown:SetScript("OnClick", function()
        local cur = G.GetTargetLevel()
        AllSetDB.followLevel = false
        AllSetDB.previewLevel = math.max(1, cur - 1)
        scrollOffset = 0
        G.Rank()
        G.RefreshUI()
    end)

    ui.lvLabel = UI.MakeLabel(bar, 11, 0.96, 0.98, 1.0, 0.96)
    ui.lvLabel:SetPoint("LEFT", ui.lvDown, "RIGHT", 4, 0)
    ui.lvLabel:SetWidth(38)
    ui.lvLabel:SetJustifyH("CENTER")

    ui.lvUp = UI.MakeButton(bar, 22, 24, ">", "subtle")
    ui.lvUp:SetPoint("LEFT", ui.lvLabel, "RIGHT", 4, 0)
    ui.lvUp:SetScript("OnClick", function()
        local cur = G.GetTargetLevel()
        AllSetDB.followLevel = false
        AllSetDB.previewLevel = math.min(60, cur + 1)
        scrollOffset = 0
        G.Rank()
        G.RefreshUI()
    end)

    ui.lvReset = UI.MakeButton(bar, 48, 24, "跟随", "subtle")
    ui.lvReset:SetPoint("LEFT", ui.lvUp, "RIGHT", 4, 0)
    ui.lvReset.label:SetFontObject(UI.Font(11))
    ui.lvReset:SetScript("OnClick", function()
        AllSetDB.followLevel = true
        AllSetDB.previewLevel = UnitLevel("player") or 60
        scrollOffset = 0
        G.Rank()
        G.RefreshUI()
    end)

    ui.budgetBtn = UI.AddChevron(UI.MakeButton(bar, 94, 24, "限价:不限", "subtle"))
    ui.budgetBtn:SetPoint("LEFT", ui.lvReset, "RIGHT", 6, 0)
    ui.budgetBtn.label:SetFontObject(UI.Font(11))
    ui.budgetBtn:SetScript("OnClick", function(self)
        local curCap = tonumber(AllSetDB and AllSetDB.maxItemGold) or 0
        local entries = {}
        for _, g in ipairs(BUDGET_STEPS) do
            local capVal = g
            entries[#entries + 1] = {
                text = capVal == 0 and "不限单件价格" or ("单件 ≤ " .. capVal .. "g"),
                checked = (curCap == capVal),
                onClick = function()
                    AllSetDB.maxItemGold = capVal
                    scrollOffset = 0
                    G.Rank()
                    G.RefreshUI()
                end,
            }
        end
        UI.ShowDropdown(self, entries, 168, "TOPLEFT")
    end)

    -- Right-side smooth switches
    local function AddToggle(rightAnchor, offX, labelText, onToggle, tipTitle, tipBody)
        local sw = UI.MakeSwitch(bar, onToggle)
        sw:SetPoint("RIGHT", rightAnchor, rightAnchor == bar and "RIGHT" or "LEFT", offX, 0)
        if tipTitle then sw._tipTitle = tipTitle end
        if tipBody then sw._tipBody = tipBody end
        local lbl = UI.MakeLabel(bar, 11, 0.78, 0.85, 0.94, 0.90)
        lbl:SetPoint("RIGHT", sw, "LEFT", -5, 0)
        lbl:SetText(labelText)
        return sw, lbl
    end

    ui.swOnlyUp, ui.lblOnlyUp = AddToggle(bar, -10, "仅看提升", function(on)
        AllSetDB.onlyUpgrades = on
        scrollOffset = 0
        G.RefreshUI()
    end, "仅显示正向提升", "单部位查看时，仅保留评分高于当前装备（≥+1%）的候选。")
    ui.swHideLow, ui.lblHideLow = AddToggle(ui.lblOnlyUp, -12, "藏低级", function(on)
        AllSetDB.hideLowLevel = on
        scrollOffset = 0
        G.Rank()
        G.RefreshUI()
    end, "隐藏过低等级装备", "过滤需求等级低于目标等级 12 级以上的护甲与武器（保留项链/戒指/饰品）。")
    ui.swBlueEpic, ui.lblBlueEpic = AddToggle(ui.lblHideLow, -12, "仅蓝紫", function(on)
        AllSetDB.blueEpicOnly = on
        scrollOffset = 0
        G.Rank()
        G.RefreshUI()
    end, "仅显示精良/史诗装备", "隐藏所有绿色随机附魔装（如治疗之/敏捷之/能量之等），只推荐蓝装与紫装。")
    ui.swArmor, ui.lblArmor = AddToggle(ui.lblBlueEpic, -12, "本命甲", function(on)
        AllSetDB.primaryArmorOnly = on
        scrollOffset = 0
        G.Rank()
        G.RefreshUI()
    end, "仅看本命护甲", "只推荐当前等级最高护甲类型（如 40 级后骑士只看板甲、盗贼只看皮甲）。")

    ---------------------------------------------------------------------------
    -- Left Glass Card (238px): 全部升级 + 17 Equipment Slots
    ---------------------------------------------------------------------------
    local leftCard = UI.MakeGlassCard(page)
    leftCard:SetPoint("TOPLEFT", 0, -44)
    leftCard:SetPoint("BOTTOMLEFT", 0, 0)
    leftCard:SetWidth(NAV_W)
    ui.leftCard = leftCard

    local ovBtn = CreateFrame("Button", nil, leftCard)
    ovBtn:SetPoint("TOPLEFT", 1, -1)
    ovBtn:SetPoint("TOPRIGHT", -1, -1)
    ovBtn:SetHeight(34)
    ovBtn.bg = UI.Crisp(ovBtn:CreateTexture(nil, "BACKGROUND"))
    ovBtn.bg:SetAllPoints()
    ovBtn.bar = UI.Crisp(ovBtn:CreateTexture(nil, "ARTWORK"))
    ovBtn.bar:SetPoint("TOPLEFT", 0, -3)
    ovBtn.bar:SetPoint("BOTTOMLEFT", 0, 3)
    ovBtn.bar:SetWidth(2)
    ovBtn.title = UI.MakeLabel(ovBtn, 12, 0.96, 0.98, 1.0, 0.96)
    ovBtn.title:SetPoint("LEFT", 12, 0)
    ovBtn.title:SetText("全部可升级部位")
    ovBtn.badge = UI.MakeLabel(ovBtn, 11, 0.34, 0.88, 0.58, 0.94)
    ovBtn.badge:SetPoint("RIGHT", -10, 0)
    ovBtn:SetScript("OnClick", function()
        selectedSlot = 0
        scrollOffset = 0
        G.RefreshUI()
    end)
    ui.ovBtn = ovBtn

    local ovRule = UI.MakeGlowRule(leftCard, 150, 0.72)
    ovRule:SetPoint("TOPLEFT", 1, -35)
    ovRule:SetPoint("TOPRIGHT", -1, -35)

    local slotHost = CreateFrame("Frame", nil, leftCard)
    slotHost:SetPoint("TOPLEFT", 1, -38)
    slotHost:SetPoint("BOTTOMRIGHT", -1, 38)
    ui.slotHost = slotHost

    local leftRule = UI.MakeGlowRule(leftCard, 150, 0.70)
    leftRule:SetPoint("BOTTOMLEFT", 1, 35)
    leftRule:SetPoint("BOTTOMRIGHT", -1, 35)

    ui.selectAllGearBtn = UI.MakeButton(leftCard, 108, 24, "全选推荐", "subtle")
    ui.selectAllGearBtn:SetPoint("BOTTOMLEFT", 8, 6)
    ui.selectAllGearBtn.label:SetFontObject(UI.Font(11))
    ui.selectAllGearBtn:SetScript("OnClick", function()
        local added = 0
        for s = 1, 17 do
            local rec = G.chosen and G.chosen[s]
            if rec then
                G.SetItemInCart(rec, s, true, "gear")
                added = added + 1
            end
        end
        G.RefreshUI()
        G.Toast(added > 0 and ("已手动勾选 %d 件推荐升级装备加入购物清单"):format(added) or "当前没有可升级的推荐装备", added > 0 and "ok" or "warn")
    end)

    ui.clearGearBtn = UI.MakeButton(leftCard, 108, 24, "清空已选", "subtle")
    ui.clearGearBtn:SetPoint("BOTTOMRIGHT", -8, 6)
    ui.clearGearBtn.label:SetFontObject(UI.Font(11))
    ui.clearGearBtn:SetScript("OnClick", function()
        local removed = G.ClearGearCart and G.ClearGearCart() or 0
        G.RefreshUI()
        G.Toast(removed > 0 and ("已清空 %d 件已选装备"):format(removed) or "当前没有已勾选的装备", "ok")
    end)

    ui.slotRows = {}
    for s = 1, 17 do
        local sr = CreateFrame("Button", nil, slotHost)
        sr:SetHeight(24)
        sr.bg = UI.Crisp(sr:CreateTexture(nil, "BACKGROUND"))
        sr.bg:SetAllPoints()
        sr.bar = UI.Crisp(sr:CreateTexture(nil, "ARTWORK"))
        sr.bar:SetPoint("TOPLEFT", 0, -2)
        sr.bar:SetPoint("BOTTOMLEFT", 0, 2)
        sr.bar:SetWidth(2)
        sr.bar:Hide()

        sr.icon = UI.MakeIconBox(sr, 18)
        sr.icon:SetPoint("LEFT", 9, 0)
        sr.icon:EnableMouse(false)

        sr.check = UI.MakeCheck(sr, 14, function(_, checked)
            local rec = G.chosen and G.chosen[s]
            if rec then
                G.SetItemInCart(rec, s, checked)
                G.RefreshUI()
            end
        end)
        sr.check:SetPoint("RIGHT", -8, 0)

        sr.delta = UI.MakeLabel(sr, 10, 0.34, 0.88, 0.58, 0.95)
        sr.delta:SetPoint("RIGHT", sr.check, "LEFT", -6, 0)
        sr.delta:SetJustifyH("RIGHT")

        sr.name = UI.MakeLabel(sr, 11, 0.90, 0.94, 0.99, 0.94)
        sr.name:SetPoint("LEFT", sr.icon, "RIGHT", 7, 0)
        sr.name:SetPoint("RIGHT", sr.delta, "LEFT", -4, 0)
        sr.name:SetJustifyH("LEFT")
        sr.name:SetWordWrap(false)

        sr:SetScript("OnClick", function()
            selectedSlot = (selectedSlot == s) and 0 or s
            scrollOffset = 0
            G.RefreshUI()
        end)
        sr:SetScript("OnEnter", function(self)
            if selectedSlot ~= s then
                local c = UI.P.rowHover
                self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
            end
            local rec = G.chosen and G.chosen[s]
            if rec then
                local sp = G.GetActiveGearSpec and G.GetActiveGearSpec() or G.GetActiveProfile()
                local aref = G.slotArmorRef and G.slotArmorRef[s] or nil
                local eq = G.equipped and G.equipped[s]
                G.ShowDualTooltips(self, rec, s, {
                    score = G.ScoreItemForSlot(rec, sp, s, nil, aref),
                    delta = G.slotGain[s] or 0,
                    pct = G.slotPct and G.slotPct[s] or nil,
                    isEmptySlot = (not eq) or ((eq.score or 0) <= 0),
                })
            end
        end)
        sr:SetScript("OnLeave", function(self)
            if selectedSlot ~= s then
                local z = (s % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                self.bg:SetColorTexture(z[1], z[2], z[3], z[4] * 0.40)
            end
            G.HideAllTooltips()
        end)
        ui.slotRows[s] = sr
    end

    ---------------------------------------------------------------------------
    -- Right Glass Card: Upgrade List + Search + Sort + Dual Tooltips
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

    ui.resetFilterBtn = UI.MakeButton(head, 68, 24, "清空筛选", "subtle")
    ui.resetFilterBtn:SetPoint("RIGHT", -12, 0)
    ui.resetFilterBtn.label:SetFontObject(UI.Font(11))
    ui.resetFilterBtn._tipTitle = "清空所有筛选与部位过滤"
    ui.resetFilterBtn._tipBody = "返回全部可升级部位，清除搜索关键词，恢复默认限价与筛选开关。"
    ui.resetFilterBtn:SetScript("OnClick", function()
        selectedSlot = 0
        scrollOffset = 0
        if ui.search then ui.search:SetText(""); ui.search:ClearFocus() end
        if AllSetDB then
            AllSetDB.maxItemGold = 0
            AllSetDB.onlyUpgrades = false
            AllSetDB.hideLowLevel = false
            AllSetDB.blueEpicOnly = false
            AllSetDB.primaryArmorOnly = true
            AllSetDB.followLevel = true
            AllSetDB.previewLevel = UnitLevel("player") or 60
        end
        if G.Rank then G.Rank() end
        G.Toast("已清空配装筛选条件", "ok")
    end)

    ui.sortBtn = UI.AddChevron(UI.MakeButton(head, 96, 24, "排序:提升", "subtle"))
    ui.sortBtn:SetPoint("RIGHT", ui.resetFilterBtn, "LEFT", -6, 0)
    ui.sortBtn.label:SetFontObject(UI.Font(11))
    ui.sortBtn:SetScript("OnClick", function(self)
        local cur = (AllSetDB and AllSetDB.sortBy) or "delta"
        local asc = AllSetDB and AllSetDB.sortAsc
        local entries = {}
        for _, opt in ipairs(SORT_OPTIONS) do
            local k = opt.key
            local arrow = (cur == k) and (asc and " ↑" or " ↓") or ""
            entries[#entries + 1] = {
                text = opt.label .. arrow,
                checked = (cur == k),
                onClick = function()
                    if AllSetDB.sortBy == k then
                        AllSetDB.sortAsc = not AllSetDB.sortAsc
                    else
                        AllSetDB.sortBy = k
                        AllSetDB.sortAsc = (k == "price")
                    end
                    scrollOffset = 0
                    G.RefreshUI()
                end,
            }
        end
        UI.ShowDropdown(self, entries, 152, "TOPRIGHT")
    end)

    ui.search = UI.MakeGlassInput(head, "搜索装备、类型或部位…")
    ui.search:SetSize(156, 24)
    ui.search:SetPoint("RIGHT", ui.sortBtn, "LEFT", -8, 0)
    ui.search:SetScript("OnTextChanged", function(self)
        if self._placeholder then self._placeholder:SetShown((self:GetText() or "") == "") end
        scrollOffset = 0
        M.Refresh()
    end)

    ui.mainTitle = UI.MakeLabel(head, 14, 1, 1, 1, 0.98)
    ui.mainTitle:SetPoint("TOPLEFT", 14, -9)
    ui.mainTitle:SetPoint("RIGHT", ui.search, "LEFT", -10, 0)
    ui.mainTitle:SetJustifyH("LEFT")
    ui.mainTitle:SetWordWrap(false)
    UI.RegisterTitle(ui.mainTitle, false)

    ui.mainSub = UI.MakeLabel(head, 11, 0.68, 0.76, 0.86, 0.88)
    ui.mainSub:SetPoint("TOPLEFT", ui.mainTitle, "BOTTOMLEFT", 0, -4)
    ui.mainSub:SetPoint("RIGHT", ui.search, "LEFT", -10, 0)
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

    ui.emptyLabel = UI.MakeLabel(listHost, 12, 0.65, 0.72, 0.82, 0.88)
    ui.emptyLabel:SetPoint("CENTER", 0, 10)
    ui.emptyLabel:SetJustifyH("CENTER")
    ui.emptyLabel:SetWordWrap(true)
    ui.emptyLabel:SetWidth(380)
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

        r.icon = UI.MakeIconBox(r, 32)
        r.icon:SetPoint("LEFT", 12, 0)

        r.buyBtn = UI.MakeButton(r, 46, 24, "单买", "subtle")
        r.buyBtn:SetPoint("RIGHT", -10, 0)
        r.buyBtn.label:SetFontObject(UI.Font(11))

        r.check = UI.MakeCheck(r, 18, function(_, checked)
            local c = r._cand
            if c and c.item then
                G.SetItemInCart(c.item, c.slotIndex, checked)
                G.RefreshUI()
            end
        end)
        r.check:SetPoint("RIGHT", r.buyBtn, "LEFT", -8, 0)

        r.price = UI.MakeLabel(r, 12, 1, 0.84, 0.36, 0.96)
        r.price:SetPoint("RIGHT", r.check, "LEFT", -10, 7)
        r.price:SetWidth(74)
        r.price:SetJustifyH("RIGHT")

        r.qty = UI.MakeLabel(r, 10, 0.62, 0.70, 0.80, 0.85)
        r.qty:SetPoint("RIGHT", r.check, "LEFT", -10, -8)
        r.qty:SetWidth(74)
        r.qty:SetJustifyH("RIGHT")

        r.delta = UI.MakeLabel(r, 12, 0.34, 0.88, 0.58, 0.96)
        r.delta:SetPoint("RIGHT", r.price, "LEFT", -8, 7)
        r.delta:SetWidth(66)
        r.delta:SetJustifyH("RIGHT")

        r.score = UI.MakeLabel(r, 10, 0.70, 0.78, 0.88, 0.86)
        r.score:SetPoint("RIGHT", r.price, "LEFT", -8, -8)
        r.score:SetWidth(66)
        r.score:SetJustifyH("RIGHT")

        r.line1 = UI.MakeLabel(r, 12, 0.96, 0.98, 1.0, 0.96)
        r.line1:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -2)
        r.line1:SetPoint("RIGHT", r.delta, "LEFT", -8, 0)
        r.line1:SetJustifyH("LEFT")
        r.line1:SetWordWrap(false)

        r.line2 = UI.MakeLabel(r, 11, 0.66, 0.74, 0.84, 0.88)
        r.line2:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
        r.line2:SetPoint("RIGHT", r.score, "LEFT", -8, 0)
        r.line2:SetJustifyH("LEFT")
        r.line2:SetWordWrap(false)

        r:SetScript("OnEnter", function(self)
            local c = UI.P.rowHover
            self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
            local ar, ag, ab = UI.Accent()
            self.bar:SetColorTexture(ar, ag, ab, 0.92)
            self.bar:Show()
            if self._cand and self._cand.item then
                G.ShowDualTooltips(self, self._cand.item, self._cand.slotIndex, self._cand)
            end
        end)
        r:SetScript("OnLeave", function(self)
            local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
            self.bg:SetColorTexture(z[1], z[2], z[3], z[4])
            if not self._inCart then self.bar:Hide() end
            G.HideAllTooltips()
        end)
        r:SetScript("OnClick", function(self, btn)
            local c = self._cand
            if not c or not c.item then return end
            if IsShiftKeyDown() and c.item.link and ChatEdit_InsertLink then
                ChatEdit_InsertLink(c.item.link)
                return
            end
            if btn == "RightButton" then
                G.SearchSingleItem(c.item)
            else
                G.SetItemInCart(c.item, c.slotIndex, not G.IsItemInCart(c.item))
                G.RefreshUI()
            end
        end)
        r.buyBtn:SetScript("OnClick", function()
            if r._cand and r._cand.item then G.SearchSingleItem(r._cand.item) end
        end)
        r:Hide()
        ui.rows[i] = r
    end

    local foot = CreateFrame("Frame", nil, rightCard)
    foot:SetPoint("BOTTOMLEFT", 12, 5)
    foot:SetPoint("BOTTOMRIGHT", -12, 5)
    foot:SetHeight(18)
    ui.footRight = UI.MakeLabel(foot, 10, 0.56, 0.64, 0.74, 0.85)
    ui.footRight:SetPoint("RIGHT", 0, 0)
    ui.footLeft = UI.MakeLabel(foot, 10, 0.56, 0.64, 0.74, 0.85)
    ui.footLeft:SetPoint("LEFT", 0, 0)
    ui.footLeft:SetPoint("RIGHT", ui.footRight, "LEFT", -8, 0)
    ui.footLeft:SetJustifyH("LEFT")
    ui.footLeft:SetWordWrap(false)
end

function M.Refresh()
    if not ui.bar then return end
    local db = AllSetDB or {}
    local spec = G.GetActiveGearSpec and G.GetActiveGearSpec() or (G.GetActiveProfile and G.GetActiveProfile())
    local lv = G.GetTargetLevel and G.GetTargetLevel() or (UnitLevel("player") or 60)
    local ar, ag, ab = UI.Accent()

    ui.profBtn.label:SetText(spec and spec.name or "专精")
    ui.lvLabel:SetText("Lv " .. tostring(lv))
    ui.lvReset:SetShown(not db.followLevel)

    local cap = tonumber(db.maxItemGold) or 0
    ui.budgetBtn.label:SetText(cap > 0 and ("限价≤" .. cap .. "g") or "限价:不限")
    local hasFilter = (selectedSlot > 0) or (cap > 0) or db.onlyUpgrades or db.hideLowLevel or db.blueEpicOnly
        or (db.primaryArmorOnly == false) or (not db.followLevel) or ((ui.search and ui.search:GetText() or "") ~= "")
    ui.resetFilterBtn:SetKind(hasFilter and "default" or "subtle")
    ui.swArmor:SetChecked(db.primaryArmorOnly, false)
    if ui.swBlueEpic then ui.swBlueEpic:SetChecked(db.blueEpicOnly, false) end
    ui.swHideLow:SetChecked(db.hideLowLevel, false)
    ui.swOnlyUp:SetChecked(db.onlyUpgrades, false)
    ui.sortBtn.label:SetText("排序:" .. SortLabel(db.sortBy) .. (db.sortAsc and "↑" or "↓"))

    -- Left Card Overview & 17 Slots
    local upCnt, totGain, gearSelCnt = 0, 0, 0
    for s = 1, 17 do
        if G.chosen and G.chosen[s] then
            upCnt = upCnt + 1
            totGain = totGain + (G.slotGain and G.slotGain[s] or 0)
        end
    end
    for _, meta in pairs((AllSetDB and AllSetDB.cart) or {}) do
        local isSup = (meta.kind == "supply") or (meta.slot and meta.slot > 20) or (meta.id and G.supplyByID and G.supplyByID[meta.id])
        if not isSup and meta.kind ~= "wardrobe" then
            gearSelCnt = gearSelCnt + 1
        end
    end
    if upCnt > 0 then
        ui.ovBtn.badge:SetText(gearSelCnt > 0
            and ("可升%d · |c%s选%d|r"):format(upCnt, UI.HEX.gold, gearSelCnt)
            or ("可升 %d · 选 0"):format(upCnt))
    else
        ui.ovBtn.badge:SetText(("|c%s无升级|r"):format(UI.HEX.dim))
    end
    if ui.clearGearBtn then
        ui.clearGearBtn:SetEnabled(gearSelCnt > 0)
        ui.clearGearBtn:SetKind(gearSelCnt > 0 and "danger" or "subtle")
    end
    if ui.selectAllGearBtn then
        ui.selectAllGearBtn:SetEnabled(upCnt > 0)
    end
    if selectedSlot == 0 then
        ui.ovBtn.bg:SetColorTexture(ar, ag, ab, 0.16)
        ui.ovBtn.bar:SetColorTexture(ar, ag, ab, 0.96)
        ui.ovBtn.bar:Show()
    else
        ui.ovBtn.bg:SetColorTexture(0, 0, 0, 0)
        ui.ovBtn.bar:Hide()
    end

    local hostH = (ui.slotHost and ui.slotHost:GetHeight()) or 420
    local slotH = math.max(19, math.min(25, math.floor(hostH / 17)))
    for s = 1, 17 do
        local sr = ui.slotRows[s]
        local rec = G.chosen and G.chosen[s]
        local eq = G.equipped and G.equipped[s]
        local gain = G.slotGain and G.slotGain[s] or 0
        sr:SetHeight(slotH)
        sr:ClearAllPoints()
        sr:SetPoint("TOPLEFT", 0, -(s - 1) * slotH)
        sr:SetPoint("TOPRIGHT", 0, -(s - 1) * slotH)

        if selectedSlot == s then
            sr.bg:SetColorTexture(ar, ag, ab, 0.18)
            sr.bar:SetColorTexture(ar, ag, ab, 0.96)
            sr.bar:Show()
        else
            local z = (s % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
            sr.bg:SetColorTexture(z[1], z[2], z[3], z[4] * 0.40)
            sr.bar:Hide()
        end

        if rec then
            local spct = G.slotPct and G.slotPct[s]
            sr.icon:SetItem(rec.id, rec.link, G.ItemTexture(rec), rec.quality, false)
            if type(spct) == "number" then
                sr.delta:SetText(("|c%s+%d%%|r"):format(UI.HEX.up, spct))
            else
                sr.delta:SetText(("|c%s空位|r"):format(UI.HEX.up))
            end
            sr.check:Show()
            sr.check:SetChecked(G.IsItemInCart(rec))
        elseif eq then
            sr.icon:SetItem(eq.id, eq.link, eq.icon, eq.quality, true)
            sr.delta:SetText(("|c%s—|r"):format(UI.HEX.dim))
            sr.check:Hide()
        else
            sr.icon:SetItem(nil, nil, G.EmptySlotTexture(s), nil, true)
            sr.delta:SetText(("|c%s—|r"):format(UI.HEX.dim))
            sr.check:Hide()
        end
        sr.name:SetText((G.shortSlots and G.shortSlots[s]) or "")
    end

    -- Right Card Filtered Candidates
    local query = ui.search:GetText() or ""
    local items = G.GetFilteredCandidates and G.GetFilteredCandidates(selectedSlot, query) or {}
    local gdb = G.GetCatalogDB and G.GetCatalogDB()
    local hasCatalog = gdb and gdb.items and next(gdb.items) ~= nil
    local gearTs = gdb and (gdb.gearVerifiedAt or gdb.fullGearScannedAt or gdb.scanned) or nil
    local gearAgeSec = gearTs and math.max(0, time() - gearTs) or nil
    local gearAgeStr = G.ScanAge and G.ScanAge(gearTs) or nil

    if selectedSlot == 0 then
        ui.mainTitle:SetText("全部可升级装备")
        local staleTag = ""
        if gearAgeStr then
            staleTag = (gearAgeSec and gearAgeSec >= 600)
                and (" · |c%s%s（建议刷新）|r"):format(UI.HEX.warn, gearAgeStr)
                or (" · " .. gearAgeStr)
        end
        ui.mainSub:SetText(("%d 件提升 · Lv %d · %s%s"):format(#items, lv, spec and spec.name or "", staleTag))
    else
        local eq = G.equipped and G.equipped[selectedSlot]
        ui.mainTitle:SetText((G.slots and G.slots[selectedSlot] or "部位") .. " · 拍卖行候选")
        ui.mainSub:SetText(("%d 件候选 · 当前装备：%s"):format(
            #items, eq and ("%s (%.1f分)"):format(UI.ColoredItemName(eq), eq.score or 0) or "未装备 (0.0分)"))
    end

    if #items == 0 then
        if not hasCatalog then
            ui.emptyLabel:SetText("还没有拍卖行扫描缓存。\n\n请先与拍卖师对话，点击右上角「扫描拍卖行」即可分析全服装备升级！")
        else
            ui.emptyLabel:SetText("当前筛选条件下没有匹配装备。\n可尝试放宽单件限价、关闭「仅看提升」或重新扫描拍卖行。")
        end
        ui.emptyLabel:Show()
    else
        ui.emptyLabel:Hide()
    end

    local visRows = VisibleRowCount()
    local maxOff = math.max(0, #items - visRows)
    scrollOffset = math.max(0, math.min(maxOff, scrollOffset))

    for i = 1, MAX_ROWS do
        local r = ui.rows[i]
        local c = (i <= visRows) and items[scrollOffset + i] or nil
        if c and c.item then
            local it = c.item
            local inCart = G.IsItemInCart(it)
            r._cand = c
            r._inCart = inCart
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)

            local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
            r.bg:SetColorTexture(z[1], z[2], z[3], z[4])
            if inCart then
                r.bar:SetColorTexture(UI.COLORS.up[1], UI.COLORS.up[2], UI.COLORS.up[3], 0.92)
                r.bar:Show()
            else
                r.bar:Hide()
            end

            r.icon:SetItem(it.id, it.link, G.ItemTexture(it), it.quality, false)
            local isRec = (G.chosen and G.chosen[c.slotIndex] == it)
            local recTag = isRec and (" |c%s★ 推荐|r"):format(UI.HEX.gold) or ""
            local bisRk = G.GetPreBisRank and G.GetPreBisRank(it.id, spec) or nil
            local bisTag = (bisRk and bisRk <= 3) and (" |c%s[P1 BIS#%d]|r"):format(UI.AccentHex(0.24), bisRk) or ""
            local slotTag = selectedSlot == 0 and ("|c%s[%s]|r "):format(UI.HEX.dim, G.shortSlots[c.slotIndex] or "") or ""
            local subType = G.GetItemSubtypeLabel and G.GetItemSubtypeLabel(it) or ""
            r.line1:SetText(("%s%s%s%s  |c%s%s · Lv%d|r"):format(
                slotTag, UI.ColoredItemName(it), recTag, bisTag, UI.HEX.dim, subType, c.reqLevel or it.reqLevel or 1))

            local parts = {}
            local aref = G.slotArmorRef and G.slotArmorRef[c.slotIndex] or nil
            G.ScoreItemForSlot(it, spec, c.slotIndex, parts, aref)
            local pieces = {}
            local isTank = (spec and spec.role == "tank")
            for pIdx = 1, #parts do
                local pt = parts[pIdx]
                if pt.stat ~= "ARMOR" or isTank or #parts == 1 then
                    local txt = pt.formatted or (G.FormatStatShort and G.FormatStatShort(pt.stat, pt.value)) or ("%s %+.0f"):format(pt.name, pt.value or 0)
                    if txt then
                        pieces[#pieces + 1] = txt
                        if #pieces >= 4 then break end
                    end
                end
            end
            r.line2:SetText(#pieces > 0 and table.concat(pieces, "  ·  ") or "基础属性装备")

            if c.isEmptySlot and c.delta > 0.05 then
                r.delta:SetText(("|c%s空位提升|r"):format(UI.HEX.up))
            elseif type(c.pct) == "number" then
                if c.pct >= 1 then
                    r.delta:SetText(("|c%s+%d%%|r"):format(UI.HEX.up, c.pct))
                elseif c.pct <= -1 then
                    r.delta:SetText(("|c%s%d%%|r"):format(UI.HEX.dim, c.pct))
                else
                    r.delta:SetText(("|c%s±0%%|r"):format(UI.HEX.dim))
                end
            elseif c.delta >= 0.05 then
                r.delta:SetText(("|c%s+%.1f|r"):format(UI.HEX.up, c.delta))
            elseif c.delta <= -0.05 then
                r.delta:SetText(("|c%s%.1f|r"):format(UI.HEX.dim, c.delta))
            else
                r.delta:SetText(("|c%s±0|r"):format(UI.HEX.dim))
            end
            r.score:SetText(("评分 %.1f"):format(c.score or 0))
            r.price:SetText(UI.Money(c.price or it.price))
            r.qty:SetText(("在售 %d"):format(it.qty or 1))
            r.check:SetChecked(inCart)
            r:Show()
        else
            r._cand = nil
            r:Hide()
        end
    end

    local pageStr = #items > 0 and ("第 %d-%d / %d 件"):format(scrollOffset + 1, math.min(#items, scrollOffset + visRows), #items) or "0 件"
    local ageBadge = ""
    if gearAgeStr then
        if gearAgeSec and gearAgeSec >= 600 then
            ageBadge = ("  ·  |c%s行情缓存：%s（可能已售，可点右上刷新）|r"):format(UI.HEX.warn, gearAgeStr)
        else
            ageBadge = ("  ·  |c%s行情缓存：%s|r"):format(UI.HEX.dim, gearAgeStr)
        end
    end
    ui.footLeft:SetText(pageStr .. ageBadge)
    ui.footRight:SetText("悬停对比 · 左键选入清单 · 右键搜索单买")
end
