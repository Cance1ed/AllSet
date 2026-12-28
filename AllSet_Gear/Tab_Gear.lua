local addonName = ...
local G = AllSetCore

-------------------------------------------------------------------------------
-- AllSet · Tab 3: 拍卖配装 (AH BoE Gear Upgrade Picker)
--   * Top glass strip: Role scoring profile, Target Lv stepper, Budget cap,
--     and 3 smooth sliding switches (本命护甲 / 隐藏低级 / 仅看提升)
--   * Left glass card: character model with all 17 equipment slots
--   * Right glass card: Search, Sort menu, spacious 48px rows + dual tooltips
-------------------------------------------------------------------------------

local UI = G.UI
local M = {}
G.Tabs = G.Tabs or {}
G.Tabs.gear = M

local ROW_H = 48
local MAX_ROWS = 14
local NAV_W = 292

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

local function ResetSlot(slot)
    selectedSlot, scrollOffset = slot, 0
    if ui.search then
        ui.search:ClearFocus()
        ui.resettingSearch = true
        ui.search:SetText("")
        ui.resettingSearch = nil
    end
end

local function OpenSlot(slot)
    ResetSlot(slot)
    G.RefreshUI()
end

function M.CheckPlan()
    local count = 0
    for _, row in ipairs(G.GetFilteredCandidates(0, ui.search:GetText(), true)) do
        if not row.retained then
            G.CheckGearPlanSlot(row.slotIndex, true)
            count = count + 1
        end
    end
    G.Toast(count > 0 and ("已勾选 %d 件配装推荐"):format(count) or "当前没有可勾选的装备", count > 0 and "ok" or "warn")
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
            G.ShowGearSpecDropdown(self, function() OpenSlot(0) end)
        else
            G.ShowRoleProfileDropdown(self, function() OpenSlot(0) end)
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

    ui.resetFilterBtn = UI.MakeButton(bar, 68, 24, "清空筛选", "subtle")
    ui.resetFilterBtn:SetPoint("RIGHT", -8, 0)
    ui.resetFilterBtn.label:SetFontObject(UI.Font(11))
    ui.resetFilterBtn._tipTitle = "清空所有筛选与部位过滤"
    ui.resetFilterBtn._tipBody = "返回全部可升级部位，清除搜索关键词，恢复默认限价与筛选开关。"
    ui.resetFilterBtn:SetScript("OnClick", function()
        selectedSlot = 0
        scrollOffset = 0
        if ui.search then ui.search:SetText(""); ui.search:ClearFocus() end
        if AllSetDB then
            AllSetDB.maxItemGold = 0
            AllSetDB.sortBy, AllSetDB.sortAsc = "delta", false
            AllSetDB.onlyUpgrades = true
            AllSetDB.hideLowLevel = false
            AllSetDB.blueEpicOnly = false
            AllSetDB.primaryArmorOnly = true
            AllSetDB.followLevel = true
            AllSetDB.previewLevel = UnitLevel("player") or 60
        end
        if G.Rank then G.Rank() end
        G.Toast("已清空配装筛选条件", "ok")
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

    ui.swOnlyUp, ui.lblOnlyUp = AddToggle(ui.resetFilterBtn, -10, "仅看提升", function(on)
        AllSetDB.onlyUpgrades = on
        scrollOffset = 0
        G.RefreshGearPlan()
        G.RefreshUI()
    end, "仅显示正向提升", "总览仅列有提升的部位，详情仅列可升级候选。戒指、饰品和武器按组合判断。")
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
    -- Character sheet with 17 equipment slots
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
    ovBtn.title:SetText("角色装备面板")
    ovBtn.badge = UI.MakeLabel(ovBtn, 11, 0.34, 0.88, 0.58, 0.94)
    ovBtn.badge:SetPoint("RIGHT", -10, 0)
    ovBtn:SetScript("OnClick", function() OpenSlot(0) end)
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
    ui.selectAllGearBtn:SetScript("OnClick", M.CheckPlan)

    ui.clearGearBtn = UI.MakeButton(leftCard, 108, 24, "清空已选", "subtle")
    ui.clearGearBtn:SetPoint("BOTTOMRIGHT", -8, 6)
    ui.clearGearBtn.label:SetFontObject(UI.Font(11))
    ui.clearGearBtn:SetScript("OnClick", function()
        local removed = G.ClearGearCart and G.ClearGearCart() or 0
        G.RefreshUI()
        G.Toast(removed > 0 and ("已清空 %d 件已选装备"):format(removed) or "当前没有已勾选的装备", "ok")
    end)

    ui.model = UI.MakePlayerModel(slotHost)
    ui.slotRows = {}
    ui.pdSlots = UI.BuildPaperDollSlots(slotHost, function(parent, spec, size)
        local s = spec.gearIndex
        local b = UI.MakePlanSlot(parent, spec, size)
        b._gearIndex = s
        b.stBadge.bg:SetColorTexture(0.09, 0.07, 0.04, 0.78)
        b.stBadge.txt:SetText("★")
        b.stBadge.txt:SetTextColor(1, 0.82, 0.35, 1)
        b:SetScript("OnClick", function(_, btn)
            if not s then return end
            if btn == "RightButton" then
                local rec = G.chosen and G.chosen[s]
                if rec then G.CheckGearPlanSlot(s, not G.IsItemInCart(rec, s)); G.RefreshUI() end
            else OpenSlot(selectedSlot == s and 0 or s) end
        end)
        b:SetScript("OnEnter", function(self)
            local rec = G.chosen and G.chosen[s]
            if rec then
                G.ShowDualTooltips(self, rec, s, {delta = G.slotGain[s], pct = G.slotPct[s],
                    score = G.ScoreItemForSlot(rec, G.GetActiveGearSpec(), s, nil, G.slotArmorRef[s])})
            else
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if GetInventoryItemLink("player", spec.invSlot) then
                    GameTooltip:SetInventoryItem("player", spec.invSlot)
                else GameTooltip:SetText(spec.short .. " · 空位") end
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", G.HideAllTooltips)
        if s then ui.slotRows[s] = b end
        return b
    end)
    local legend = UI.MakeLabel(slotHost, 10, 0.68, 0.76, 0.86, 1)
    legend:SetPoint("BOTTOM", 0, 4)
    legend:SetText("★ 推荐 · 左键查看 / 右键勾选 / 箭头换装")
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

    ui.back = UI.MakeButton(head, 78, 24, "查看清单", "subtle")
    ui.back:SetPoint("RIGHT", -12, 0)
    ui.back:SetScript("OnClick", function()
        if selectedSlot > 0 then OpenSlot(0) else G.SelectTab("cart", false) end
    end)

    ui.sortBtn = UI.AddChevron(UI.MakeButton(head, 96, 24, "排序:提升", "subtle"))
    ui.sortBtn:SetPoint("RIGHT", ui.back, "LEFT", -6, 0)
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

    ui.search = UI.MakeGlassInput(head, "搜装备、ID、部位或类型…")
    ui.search:SetSize(156, 24)
    ui.search:SetPoint("RIGHT", ui.sortBtn, "LEFT", -8, 0)
    ui.search:SetScript("OnTextChanged", function(self)
        if self._placeholder then self._placeholder:SetShown((self:GetText() or "") == "") end
        if ui.resettingSearch then return end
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
    listHost:SetPoint("TOPLEFT", 1, -73)
    listHost:SetPoint("BOTTOMRIGHT", -1, 26)
    ui.drawRows = UI.MakeRowPager(listHost)
    ui.listHost = listHost
    ui.columns = UI.MakePlanHeader(listHost)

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

        r.buyBtn = UI.MakeButton(r, 46, 24, "单买", "subtle")
        r.buyBtn.label:SetFontObject(UI.Font(11))

        r.check = UI.MakeCheck(r, 18, function(_, checked)
            local c = r._cand
            if c and c.item then
                if c.retained or c.needsMainHand then return end
                if r._choice and checked then
                    G.PickGearCandidate(c)
                elseif not checked and G.chosen[c.slotIndex] ~= c.item then
                    -- A manual search purchase can outlive its recommendation.
                    G.SetItemInCart(c.item, c.slotIndex, false, "gear")
                else
                    G.CheckGearPlanSlot(c.slotIndex, checked)
                end
                G.RefreshUI()
            end
        end)

        r.price = UI.MakeLabel(r, 12, 1, 0.84, 0.36, 0.96)
        r.price:SetWidth(74)
        r.price:SetJustifyH("RIGHT")

        r.qty = UI.MakeLabel(r, 10, 0.62, 0.70, 0.80, 0.85)
        r.qty:SetWidth(74)
        r.qty:SetJustifyH("RIGHT")
        r.quantity = UI.SetupPlanRow(r, r.buyBtn, r.qty, function(qty)
            G.SetPlanSlotQty(r._cand.slotIndex, r._cand.item, qty)
        end)

        r.line1 = UI.MakeLabel(r, 12, 0.96, 0.98, 1.0, 0.96)
        r.line1:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -2)
        r.line1:SetPoint("RIGHT", r.columns.price, "LEFT", -8, 0)
        r.line1:SetJustifyH("LEFT")
        r.line1:SetWordWrap(false)

        r.line2 = UI.MakeLabel(r, 11, 0.66, 0.74, 0.84, 0.88)
        r.line2:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
        r.line2:SetPoint("RIGHT", r.columns.price, "LEFT", -8, 0)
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
            if r._choice and btn == "RightButton" then
                local qty = G.GetPlanSlotQty(c.slotIndex, c.item)
                G.SearchSingleItem(c.item, qty > 1 and qty or nil)
            elseif c.needsMainHand then
                G.Toast("当前使用双手武器，请先配好单手主手，或点击「单买」。", "warn")
            elseif not c.retained then r.check:Toggle() end
        end)
        r.buyBtn:SetScript("OnClick", function()
            local c = r._cand
            if not c then return end
            if not r._choice then OpenSlot(c.slotIndex)
            else
                local qty = G.GetPlanSlotQty(c.slotIndex, c.item)
                G.SearchSingleItem(c.item, qty > 1 and qty or nil)
            end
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
    -- SelectTab refreshes after showing the page.
    page:HookScript("OnShow", function()
        ResetSlot(0)
        if not page._allSetSelecting then M.Refresh() end
    end)
end

function M.Refresh()
    if not ui.footLeft then return end
    local db = AllSetDB or {}
    local query = strtrim(ui.search:GetText() or "")
    if G.gearManualPreview and query == "" then G.RefreshGearPlan() end
    local spec = G.GetActiveGearSpec and G.GetActiveGearSpec() or (G.GetActiveProfile and G.GetActiveProfile())
    local lv = G.GetTargetLevel and G.GetTargetLevel() or (UnitLevel("player") or 60)
    local ar, ag, ab = UI.Accent()

    ui.profBtn.label:SetText(spec and spec.name or "专精")
    ui.lvLabel:SetText("Lv " .. tostring(lv))
    ui.lvReset:SetShown(not db.followLevel)

    local cap = tonumber(db.maxItemGold) or 0
    ui.budgetBtn.label:SetText(cap > 0 and ("限价≤" .. cap .. "g") or "限价:不限")
    local hasFilter = (selectedSlot > 0) or (cap > 0) or not db.onlyUpgrades or db.hideLowLevel or db.blueEpicOnly
        or (db.primaryArmorOnly == false) or (not db.followLevel) or ((ui.search and ui.search:GetText() or "") ~= "")
    ui.resetFilterBtn:SetKind(hasFilter and "default" or "subtle")
    ui.swArmor:SetChecked(db.primaryArmorOnly, false)
    if ui.swBlueEpic then ui.swBlueEpic:SetChecked(db.blueEpicOnly, false) end
    ui.swHideLow:SetChecked(db.hideLowLevel, false)
    ui.swOnlyUp:SetChecked(db.onlyUpgrades, false)
    ui.sortBtn.label:SetText("排序:" .. SortLabel(db.sortBy) .. (db.sortAsc and "↑" or "↓"))

    -- Left Card Overview & 17 Slots
    local upCnt, gearSelCnt = 0, 0
    for s = 1, 17 do
        if G.chosen and G.chosen[s] then
            upCnt = upCnt + 1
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
            and ("推荐%d · |c%s选%d|r"):format(upCnt, UI.HEX.gold, gearSelCnt)
            or ("推荐 %d · 选 0"):format(upCnt))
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

    UI.LayoutPaperDollSlots(ui.slotHost, ui.pdSlots)
    UI.RefreshPlayerModel(ui.model)
    for _, b in ipairs(ui.pdSlots) do
        local s = b._gearIndex
        local rec, eq = (G.chosen or {})[s], (G.equipped or {})[s]
        b.icon:SetTexture(eq and G.ItemTexture(eq) or GetInventoryItemTexture("player", b._invSlot) or G.EmptyInvSlotTexture(b._invSlot))
        b.icon:SetDesaturated(not rec)
        b.icon:SetAlpha(rec and 1 or 0.60)
        b.selGlow:SetShown(selectedSlot == s)
        b.chkBadge:SetShown(rec and G.IsItemInCart(rec, s) or false)
        b.stBadge:SetShown(rec ~= nil)
    end
    ui.ovBtn.title:SetText(selectedSlot > 0 and "← 全部部位" or "角色装备面板")
    ui.back.label:SetText(selectedSlot == 0 and "查看清单" or "返回总览")
    ui.back:SetKind(selectedSlot == 0 and "subtle" or "primary")
    local searching = query ~= ""
    local choosing = selectedSlot > 0 or searching
    ui.swOnlyUp:SetShown(not searching)
    ui.lblOnlyUp:SetShown(not searching)
    ui.swHideLow:ClearAllPoints()
    ui.swHideLow:SetPoint("RIGHT", searching and ui.resetFilterBtn or ui.lblOnlyUp, "LEFT", -12, 0)
    ui.sortBtn:SetShown(choosing)
    ui.search:ClearAllPoints()
    ui.search:SetPoint("RIGHT", choosing and ui.sortBtn or ui.back, "LEFT", -6, 0)
    -- Right Card Filtered Candidates
    local items = G.GetFilteredCandidates and G.GetFilteredCandidates(selectedSlot, query) or {}
    local gdb = G.GetCatalogDB and G.GetCatalogDB()
    local hasCatalog = gdb and gdb.items and next(gdb.items) ~= nil
    local gearTs = gdb and (gdb.gearVerifiedAt or gdb.fullGearScannedAt or gdb.scanned) or nil
    local gearAgeSec = gearTs and math.max(0, time() - gearTs) or nil
    local gearAgeStr = G.ScanAge and G.ScanAge(gearTs) or nil

    if searching then
        ui.mainTitle:SetText((G.slots[selectedSlot] or "全部部位") .. " · 拍卖行搜索")
        ui.mainSub:SetText(("%d 件匹配 · 包含无提升和未评分装备"):format(#items))
    elseif selectedSlot == 0 then
        ui.mainTitle:SetText("全身配装方案 · " .. (spec and spec.name or ""))
        local staleTag = ""
        if gearAgeStr then
            staleTag = (gearAgeSec and gearAgeSec >= 600)
                and (" · |c%s%s（建议刷新）|r"):format(UI.HEX.warn, gearAgeStr)
                or (" · " .. gearAgeStr)
        end
        ui.mainSub:SetText(("%d 个部位 · Lv %d · %s%s"):format(#items, lv, spec and spec.name or "", staleTag))
    else
        local eq = G.equipped and G.equipped[selectedSlot]
        ui.mainTitle:SetText((G.slots and G.slots[selectedSlot] or "部位") .. " · 拍卖行候选")
        ui.mainSub:SetText(("%d 件候选 · 当前装备：%s"):format(
            #items, eq and ("%s (%.1f分)"):format(UI.ColoredItemName(eq), eq.score or 0) or "未装备 (0.0分)"))
    end

    if #items == 0 then
        if not hasCatalog then
            ui.emptyLabel:SetText("还没有拍卖行扫描缓存。\n\n请先与拍卖师对话，点击右上角「扫描拍卖行」即可分析全服装备升级！")
        elseif searching then
            ui.emptyLabel:SetText("没有匹配的在售装备。\n请检查部位、等级和筛选条件，或重新全量扫描。")
        else
            ui.emptyLabel:SetText("当前筛选条件下没有匹配装备。\n可直接搜索名称或物品 ID，或关闭「仅看提升」查看部位候选。")
        end
        ui.emptyLabel:Show()
    else
        ui.emptyLabel:Hide()
    end

    ui.columns.actionLabel:SetText(choosing and "操作" or "换选")
    local visRows = VisibleRowCount()
    local maxOff = math.max(0, #items - visRows)
    ui.drawRows(scrollOffset, maxOff, function(offset)
        scrollOffset = offset

        for i = 1, MAX_ROWS do
            local r = ui.rows[i]
            local c = (i <= visRows) and items[scrollOffset + i] or nil
            if c and c.item then
                local it = c.item
                local cartItem = not c.retained and G.FindCartItem(it, c.slotIndex)
                local inCart = cartItem and true or false
                r._cand = c
                r._choice = choosing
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
                if G.WarmGearItem and C_Item and C_Item.IsItemDataCachedByID then G.WarmGearItem(it.id) end
                local isRec = (G.chosen and G.chosen[c.slotIndex] == it)
                local worn = G.equipped and G.equipped[c.slotIndex]
                local same = choosing and worn and it.id and worn.id == it.id and worn.name == it.name
                local recTag = same and (" |c%s已穿戴|r"):format(UI.HEX.up)
                    or (isRec and not c.unscored and (" |c%s★ 推荐|r"):format(UI.HEX.gold) or "")
                local bisRk = G.GetPreBisRank and G.GetPreBisRank(it.id, spec) or nil
                local bisTag = (bisRk and bisRk <= 3) and (" |c%s[P1 BIS#%d]|r"):format(UI.AccentHex(0.24), bisRk) or ""
                local label = it.loc == "RELIC" and "圣物" or G.shortSlots[c.slotIndex]
                local slotTag = selectedSlot == 0 and ("|c%s[%s]|r "):format(UI.HEX.dim, label or "") or ""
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
                local gain
                if c.retained then
                    gain = "保留现装"
                elseif c.pair then
                    gain = c.pair.pct and ("组合 %+.0f%%"):format(c.pair.pct) or ("组合 %+.1f"):format(c.pair.gain)
                elseif c.isEmptySlot and c.delta > 0.05 then
                    gain = "空位提升"
                elseif type(c.pct) == "number" then
                    gain = math.abs(c.pct) >= 1 and ("%+d%%"):format(c.pct) or "±0%"
                else
                    gain = math.abs(c.delta) >= 0.05 and ("%+.1f"):format(c.delta) or "±0"
                end
                if c.needsMainHand then
                    r.line2:SetText("需搭配单手主手 · 当前可单买")
                elseif c.unscored then
                    r.line2:SetText("未评分 · 请查看物品效果，手动判断是否适用")
                else
                    r.line2:SetText(("|c%s%s|r · 评分 %.1f  %s"):format(
                        c.delta > 0 and UI.HEX.up or UI.HEX.dim, gain, c.score or 0, table.concat(pieces, " · ")))
                end
                local qty = G.GetPlanSlotQty(c.slotIndex, it)
                r.quantity:Bind(not c.retained and (c.slotIndex .. "/" .. (it.key or it.name)) or nil, qty)
                local subtotal = G.GearShoppingCost(it, qty, (cartItem and cartItem.price) or c.price or it.price, it.second)
                r.price:SetText(UI.Money(subtotal, true))
                r.qty:SetText(("在售 %d"):format(it.qty or 1))
                r.check:SetShown(not c.retained and not c.needsMainHand)
                r.buyBtn.label:SetText(choosing and "单买" or "换选")
                if c.retained then
                    r.price:SetText("已装备")
                    r.qty:SetText("")
                end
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
        ui.footRight:SetText(choosing and "点击行选用或取消 · 右键单买" or "点击行勾选 · 换选查看候选")
    end)
end

G.RegisterModule("gear", addonName)
