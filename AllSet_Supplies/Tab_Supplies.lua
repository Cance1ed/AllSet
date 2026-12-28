local addonName = ...
local G = AllSetCore

-------------------------------------------------------------------------------
-- AllSet · Tab 2: 打本补给 (Raid Consumables & Leveling Supplies)
--   * Top glass strip: [ 团本备战 ] / [ 升级强化 ] mode switch + Presets + Toggles
--   * Left card: purpose icons, search and optional pack management
--   * Right glass card: Spacious 48px rows with editable target quantities, live
--     bag/bank inventory deduction, vivid green checks, and single-buy buttons
-------------------------------------------------------------------------------

local UI = G.UI
local M = {}
G.Tabs = G.Tabs or {}
G.Tabs.supply = M

local ROW_H = 48
local MAX_ROWS = 14
local NAV_W = 292

local selectedRaidCat = 0 -- 0 = active pack overview, positive = supply purpose
local showPackTools = false
local selectedLvCat, levelFocus = 0, nil -- navigation tile, optional item being replaced
local scrollOffset = 0
local creatingPack = false
local ui = {}

local function IsRaidMode()
    local db = G.EnsurePrepDB()
    return db.supplySubMode ~= "level"
end

local function VisibleRowCount()
    local h = (ui.listHost and ui.listHost:GetHeight()) or 380
    return math.max(1, math.min(MAX_ROWS, math.floor(h / ROW_H)))
end

local focusSlot, focusKey
local raidPlan

local function ResetPurpose(index, slot, key)
    if IsRaidMode() then selectedRaidCat, focusSlot, focusKey = index, slot, key
    else selectedLvCat, levelFocus = index, slot end
    scrollOffset = 0
    if ui.search then
        ui.search:ClearFocus()
        ui.resettingSearch = true
        ui.search:SetText("")
        ui.resettingSearch = nil
    end
end

local function OpenPurpose(index, slot, key)
    ResetPurpose(index, slot, key)
    G.RefreshUI()
end

local function Matches(entry, query)
    if query == "" then return true end
    return (entry.item.name or ""):lower():find(query, 1, true)
        or (entry.desc or ""):lower():find(query, 1, true)
        or (entry.def and entry.def.desc or ""):lower():find(query, 1, true)
        or (entry.fitLabel or ""):lower():find(query, 1, true)
end

local function RowChecked(row)
    for _, member in ipairs(row.members) do
        if not member.checked then return false end
    end
    return true
end

local function DescribeRow(row)
    local first = row.members[1]
    local e = { planRow = row, id = first.id, item = first.item, def = first.def,
        purpose = row.purpose, isRaidSupply = true, members = row.members,
        checked = RowChecked(row), needQty = 0, subtotal = 0, hasPrice = true, targetQty = 0, effOwned = 0 }
    local names, effects = {}, {}
    for _, member in ipairs(row.members) do
        local target = G.RaidPlanQty(member)
        local need = math.max(0, target - member.effOwned)
        names[#names + 1] = member.item.name .. (#row.members > 1 and (" ×" .. target) or "")
        effects[#effects + 1] = member.def.desc
        e.needQty, e.effOwned = e.needQty + need, e.effOwned + member.effOwned
        e.targetQty = e.targetQty + target
        if need > 0 and not member.def.bop and not member.hasPrice then e.hasPrice = false end
        if not member.def.bop then e.subtotal = e.subtotal + need * member.price end
    end
    e.title = table.concat(names, " + ")
    e.hint = G.RaidRowHint(row, raidPlan)
    e.desc = table.concat(effects, " / ")
    return e
end

local function FilterRaidEntries(query, overview)
    local q = strtrim(query or ""):lower()
    local out = {}
    local home = overview or selectedRaidCat == 0
    for _, row in ipairs(home and raidPlan.overview or raidPlan.candidates) do
        if home or (row.purpose == selectedRaidCat and (not focusSlot or focusSlot == row.slot)) then
            local match = G.supplyPurposes[row.purpose]:find(q, 1, true)
            for _, e in ipairs(row.members) do if Matches(e, q) then match = true; break end end
            if match then out[#out + 1] = DescribeRow(row) end
        end
    end
    -- Manual items remain searchable without entering the list used by CheckPlan.
    if home and not overview and q ~= "" then
        for _, row in ipairs(raidPlan.candidates) do
            local entry = row.members[1]
            if not row.current and (entry.id == 12217 or entry.id == 3824 or entry.id == 3829)
                and entry.item.name:lower():find(q, 1, true) then
                out[#out + 1] = DescribeRow(row)
            end
        end
    end
    if not home then
        local byPrice = raidPlan.strategy == "price"
        table.sort(out, function(a, b)
            local x, y = a.planRow, b.planRow
            if byPrice and x.cost ~= y.cost then return (x.cost or math.huge) < (y.cost or math.huge) end
            if (x.current == true) ~= (y.current == true) then return x.current == true end
            if (x.recommended == true) ~= (y.recommended == true) then return x.recommended == true end
            return x.index < y.index
        end)
    end
    return out
end

local function CheckEntry(e, checked, pick)
    if e.planRow then
        G.CheckRaidPlanRow(raidPlan, e.planRow, checked, pick)
        G.RefreshRaidSupplies()
    elseif e.isRaidSupply then G.SetRaidItemChecked(e.id, checked)
    else
        G.CheckLevelingSupply(e, checked, selectedLvCat > 0 or e.def.tag == "proc_oil" or (e.pickKey and not e.recommended))
    end
    G.RefreshUI()
end

local function BuyEntry(e)
    if e.planRow and #e.members > 1 then
        local terms = {}
        for _, m in ipairs(e.members) do
            local qty = G.RaidPlanQty(m) - m.effOwned
            if qty > 0 and G.SupplyRoute(m.id,m.item)=="auction" then terms[m.item.name] = { id = m.id, baseName = m.item.baseName or m.item.name, quantity = qty, exact = true } end
        end
        if next(terms) then G.RunAuctionatorSearch(terms) else G.Toast("此组合已备齐", "ok") end
    elseif not (e.def and e.def.bop) then
        G.SearchSingleItem(e.item, e.isRaidSupply and math.max(1, e.needQty > 0 and e.needQty or e.targetQty)
            or G.GetPlanSlotQty(20 + e.catIndex, e.item))
    end
end

function M.CheckPlan()
    local query = ui.search:GetText() or ""
    local n = 0
    if IsRaidMode() then
        for _, e in ipairs(FilterRaidEntries(query, true)) do
            G.CheckRaidPlanRow(raidPlan, e.planRow, true)
            n = n + 1
        end
        G.RefreshRaidSupplies()
    else
        for _, e in ipairs(G.GetFilteredSupplies(0, query, nil, true)) do
            G.CheckLevelingSupply(e, true)
            n = n + 1
        end
    end
    G.Toast(("已勾选 %d 项推荐补给"):format(n), "ok")
end

local function BrowsePack(packKey)
    G.SelectRaidPack(packKey, false)
    creatingPack = false
    OpenPurpose(0)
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

    ui.btnModeRaid = UI.MakeButton(bar, 72, 24, "团本备战", "primary")
    ui.btnModeRaid:SetPoint("LEFT", 8, 0)
    ui.btnModeRaid.label:SetFontObject(UI.Font(11))
    -- https://wow.blizzard.cn/news/24303009/index.html
    ui.btnModeRaid._tooltipFn = function(tt)
        tt:SetText("60级团本备战")
        tt:AddLine("深穴（10人）和海加尔峰（20人）可享受自然合剂的额外属性。", 0.8, 0.88, 0.98, true)
        tt:AddLine("奥妮克希亚的巢穴（40人）需每人携带龙火护符，无需装备。", 0.8, 0.88, 0.98, true)

        -- Check the character on hover, independent of shopping settings and cached bank/mail counts.
        local count = (C_Item and C_Item.GetItemCount) or (C_Container and C_Container.GetItemCount) or GetItemCount
        local carried = count and count(16309, false)
        if (carried and carried > 0) or GetInventoryItemID("player", 2) == 16309 then
            tt:AddLine("龙火护符已携带", 0.34, 0.90, 0.58)
        elseif carried == 0 then
            tt:AddLine("未携带龙火护符，出发前请检查背包和银行。", 1, 0.72, 0.34, true)
        else
            tt:AddLine("请确认龙火护符在背包中。", 1, 0.72, 0.34)
        end
        tt:AddLine("进入团本后，世界增益会消失。", 0.72, 0.78, 0.86)
    end
    ui.btnModeRaid:SetScript("OnClick", function()
        G.EnsurePrepDB().supplySubMode = "raid"
        OpenPurpose(0)
    end)

    ui.btnModeLevel = UI.MakeButton(bar, 72, 24, "升级强化", "subtle")
    ui.btnModeLevel:SetPoint("LEFT", ui.btnModeRaid, "RIGHT", 4, 0)
    ui.btnModeLevel.label:SetFontObject(UI.Font(11))
    ui.btnModeLevel:SetScript("OnClick", function()
        G.EnsurePrepDB().supplySubMode = "level"
        OpenPurpose(0)
    end)

    ui.resetFilterBtn = UI.MakeButton(bar, 68, 24, "清空筛选", "subtle")
    ui.resetFilterBtn:SetPoint("RIGHT", -8, 0)
    ui.resetFilterBtn.label:SetFontObject(UI.Font(11))
    ui.resetFilterBtn:SetScript("OnClick", function()
        selectedRaidCat, focusSlot, selectedLvCat, levelFocus, scrollOffset = 0, nil, 0, nil, 0
        local db = G.EnsurePrepDB()
        db.raidPlanStrategy = nil
        if IsRaidMode() then
            db.prepIncludeP2, db.prepShowOptional = false, false
            db.prepDeductOwned, db.prepIncludeBank = true, false
            G.RefreshPrepData()
        else
            G.RefreshRaidSupplies()
        end
        if ui.search then ui.search:SetText(""); ui.search:ClearFocus() end
        G.RefreshUI()
        G.Toast("已清空补给分类与搜索筛选", "ok")
    end)

    -- Raid mode controls
    ui.raidBar = CreateFrame("Frame", nil, bar)
    ui.raidBar:SetPoint("LEFT", ui.btnModeLevel, "RIGHT", 8, 0)
    ui.raidBar:SetPoint("RIGHT", ui.resetFilterBtn, "LEFT", -10, 0)
    ui.raidBar:SetHeight(34)

    ui.specBtn = UI.AddChevron(UI.MakeButton(ui.raidBar, 106, 24, "专精", "default"))
    ui.specBtn:SetPoint("LEFT", 0, 0)
    ui.specBtn.label:SetFontObject(UI.Font(11))
    ui.specBtn:SetScript("OnClick", function(self)
        G.ShowSpecDropdown(self, function() OpenPurpose(0) end)
    end)

    ui.sceneFilter = UI.AddChevron(UI.MakeButton(ui.raidBar, 100, 24, "★ 团本满配", "default"))
    ui.sceneFilter:SetPoint("LEFT", ui.specBtn, "RIGHT", 5, 0)
    ui.sceneFilter.label:SetFontObject(UI.Font(11))
    ui.sceneFilter:SetScript("OnClick", function(self)
        local db = G.EnsurePrepDB()
        local function selectScene(scene)
            db.raidScene = scene
            G.RefreshRaidSupplies()
            OpenPurpose(0)
        end
        UI.ShowDropdown(self, {
            {text = "日常五人本", checked = db.raidScene == "dungeon", onClick = function() selectScene("dungeon") end},
            {text = "★ 团本满配", checked = db.raidScene ~= "dungeon", onClick = function() selectScene("raid") end},
        }, 132, "TOPLEFT")
    end)

    ui.swBank = UI.MakeSwitch(ui.raidBar, function(on)
        G.EnsurePrepDB().prepIncludeBank = on
        G.RefreshPrepData()
        G.RefreshUI()
    end)
    ui.swBank:SetPoint("RIGHT", 0, 0)
    local lblBank = UI.MakeLabel(ui.raidBar, 11, 0.78, 0.85, 0.94, 0.90)
    lblBank:SetPoint("RIGHT", ui.swBank, "LEFT", -4, 0)
    lblBank:SetText("含银行/邮")

    ui.swDeduct = UI.MakeSwitch(ui.raidBar, function(on)
        G.EnsurePrepDB().prepDeductOwned = on
        G.RefreshPrepData()
        G.RefreshUI()
    end)
    ui.swDeduct:SetPoint("RIGHT", lblBank, "LEFT", -10, 0)
    local lblDed = UI.MakeLabel(ui.raidBar, 11, 0.78, 0.85, 0.94, 0.90)
    lblDed:SetPoint("RIGHT", ui.swDeduct, "LEFT", -4, 0)
    lblDed:SetText("扣减背包")

    ui.swOpt = UI.MakeSwitch(ui.raidBar, function(on)
        G.EnsurePrepDB().prepShowOptional = on
        scrollOffset = 0
        G.RefreshRaidSupplies()
        G.RefreshUI()
    end)
    ui.swOpt:SetPoint("RIGHT", lblDed, "LEFT", -10, 0)
    ui.swOpt._tipTitle = "显示按需选配项"
    ui.swOpt._tipBody = "开启后在总览中展开各系属性防护药水、多重抗性、滋补/抗毒、板鳞鱼、保护卷轴与炸药等 Boss 选配项；关闭时仅展示本专精精简核心与互斥比价组。"
    local lblOpt = UI.MakeLabel(ui.raidBar, 11, 0.78, 0.85, 0.94, 0.90)
    lblOpt:SetPoint("RIGHT", ui.swOpt, "LEFT", -4, 0)
    lblOpt:SetText("含选配")

    ui.swP2 = UI.MakeSwitch(ui.raidBar, function(on)
        G.EnsurePrepDB().prepIncludeP2 = on
        scrollOffset = 0
        G.RefreshPrepData()
        G.RefreshUI()
    end)
    ui.swP2:SetPoint("RIGHT", lblOpt, "LEFT", -10, 0)
    ui.swP2._tipTitle = "显示 P2+ 未开放物资"
    ui.swP2._tipBody = "默认隐藏标为 P2+ 的物资；开启后会显示奇美拉肉片、神圣磨刀石、卓越巫师/法力之油和赞扎等内容。"
    local lblP2 = UI.MakeLabel(ui.raidBar, 11, 0.78, 0.85, 0.94, 0.90)
    lblP2:SetPoint("RIGHT", ui.swP2, "LEFT", -4, 0)
    lblP2:SetText("含P2+")

    -- Leveling mode controls
    ui.levelBar = CreateFrame("Frame", nil, bar)
    ui.levelBar:SetPoint("LEFT", ui.btnModeLevel, "RIGHT", 10, 0)
    ui.levelBar:SetPoint("RIGHT", -8, 0)
    ui.levelBar:SetHeight(34)

    ui.profBtn = UI.AddChevron(UI.MakeButton(ui.levelBar, 124, 24, "流派", "default"))
    ui.profBtn:SetPoint("LEFT", 0, 0)
    ui.profBtn.label:SetFontObject(UI.Font(11))
    ui.profBtn:SetScript("OnClick", function(self)
        G.ShowRoleProfileDropdown(self, function() OpenPurpose(0) end)
    end)

    ui.lvDown = UI.MakeButton(ui.levelBar, 24, 24, "<", "subtle")
    ui.lvDown:SetPoint("LEFT", ui.profBtn, "RIGHT", 8, 0)
    ui.lvDown:SetScript("OnClick", function()
        local cur = G.GetTargetLevel()
        AllSetDB.followLevel = false
        AllSetDB.previewLevel = math.max(1, cur - 1)
        G.Rank()
        G.RefreshUI()
    end)

    ui.lvLabel = UI.MakeLabel(ui.levelBar, 12, 0.96, 0.98, 1.0, 0.96)
    ui.lvLabel:SetPoint("LEFT", ui.lvDown, "RIGHT", 6, 0)
    ui.lvLabel:SetWidth(46)
    ui.lvLabel:SetJustifyH("CENTER")

    ui.lvUp = UI.MakeButton(ui.levelBar, 24, 24, ">", "subtle")
    ui.lvUp:SetPoint("LEFT", ui.lvLabel, "RIGHT", 6, 0)
    ui.lvUp:SetScript("OnClick", function()
        local cur = G.GetTargetLevel()
        AllSetDB.followLevel = false
        AllSetDB.previewLevel = math.min(60, cur + 1)
        G.Rank()
        G.RefreshUI()
    end)

    ui.lvReset = UI.MakeButton(ui.levelBar, 66, 24, "跟随当前", "subtle")
    ui.lvReset:SetPoint("LEFT", ui.lvUp, "RIGHT", 6, 0)
    ui.lvReset.label:SetFontObject(UI.Font(11))
    ui.lvReset:SetScript("OnClick", function()
        AllSetDB.followLevel = true
        AllSetDB.previewLevel = UnitLevel("player") or 60
        G.Rank()
        G.RefreshUI()
    end)

    ---------------------------------------------------------------------------
    -- Left Glass Card (248px): Search Input + Categories
    ---------------------------------------------------------------------------
    local leftCard = UI.MakeGlassCard(page)
    leftCard:SetPoint("TOPLEFT", 0, -44)
    leftCard:SetPoint("BOTTOMLEFT", 0, 0)
    leftCard:SetWidth(NAV_W)
    ui.leftCard = leftCard

    local search = UI.MakeGlassInput(leftCard, "搜索药水、药剂、合剂、食物或效果…")
    search:SetPoint("TOPLEFT", 10, -8)
    search:SetPoint("TOPRIGHT", -10, -8)
    search:SetScript("OnTextChanged", function(self)
        if self._placeholder then self._placeholder:SetShown((self:GetText() or "") == "") end
        if ui.resettingSearch then return end
        scrollOffset = 0
        M.Refresh()
    end)
    ui.search = search

    -- Featured Top Entry (Raid Mode): ★ 组合套餐 (Role & Custom Combo Packs)
    local packBtn = CreateFrame("Button", nil, leftCard)
    packBtn:SetPoint("TOPLEFT", 1, -38)
    packBtn:SetPoint("TOPRIGHT", -1, -38)
    packBtn:SetHeight(42)
    packBtn.bg = UI.Crisp(packBtn:CreateTexture(nil, "BACKGROUND"))
    packBtn.bg:SetAllPoints()
    packBtn.bar = UI.Crisp(packBtn:CreateTexture(nil, "ARTWORK"))
    packBtn.bar:SetPoint("TOPLEFT", 0, -3)
    packBtn.bar:SetPoint("BOTTOMLEFT", 0, 3)
    packBtn.bar:SetWidth(3)
    packBtn.title = UI.MakeLabel(packBtn, 12, 1.0, 0.86, 0.42, 0.98)
    packBtn.title:SetPoint("TOPLEFT", 12, -7)
    packBtn.title:SetJustifyH("LEFT")
    packBtn.right = UI.MakeLabel(packBtn, 11, 0.48, 0.92, 0.66, 0.96)
    packBtn.right:SetPoint("TOPRIGHT", -10, -8)
    packBtn.right:SetJustifyH("RIGHT")
    packBtn.sub = UI.MakeLabel(packBtn, 10, 0.68, 0.78, 0.90, 0.88)
    packBtn.sub:SetPoint("BOTTOMLEFT", 12, 6)
    packBtn.sub:SetPoint("BOTTOMRIGHT", -10, 6)
    packBtn.sub:SetJustifyH("LEFT")
    packBtn.sub:SetWordWrap(false)
    packBtn:SetScript("OnClick", function()
        showPackTools = not showPackTools
        creatingPack = false
        M.Refresh()
    end)
    ui.packBtn = packBtn

    local packRule = UI.MakeGlowRule(leftCard, 180, 0.78)
    packRule:SetPoint("TOPLEFT", 1, -82)
    packRule:SetPoint("TOPRIGHT", -1, -82)
    ui.packRule = packRule

    local ovBtn = CreateFrame("Button", nil, leftCard)
    ovBtn:SetPoint("TOPLEFT", 1, -85)
    ovBtn:SetPoint("TOPRIGHT", -1, -85)
    ovBtn:SetHeight(28)
    ovBtn.bg = UI.Crisp(ovBtn:CreateTexture(nil, "BACKGROUND"))
    ovBtn.bg:SetAllPoints()
    ovBtn.bar = UI.Crisp(ovBtn:CreateTexture(nil, "ARTWORK"))
    ovBtn.bar:SetPoint("TOPLEFT", 0, -3)
    ovBtn.bar:SetPoint("BOTTOMLEFT", 0, 3)
    ovBtn.bar:SetWidth(2)
    ovBtn.title = UI.MakeLabel(ovBtn, 12, 0.96, 0.98, 1.0, 0.96)
    ovBtn.title:SetPoint("LEFT", 12, 0)
    ovBtn.badge = UI.MakeLabel(ovBtn, 11, 0.72, 0.78, 0.88, 0.90)
    ovBtn.badge:SetPoint("RIGHT", -10, 0)
    ovBtn:SetScript("OnClick", function()
        OpenPurpose(0)
    end)
    ui.ovBtn = ovBtn

    local catRule = UI.MakeGlowRule(leftCard, 160, 0.64)
    catRule:SetPoint("TOPLEFT", 1, -115)
    catRule:SetPoint("TOPRIGHT", -1, -115)
    ui.catRule = catRule

    ui.catBtns = {}
    for i = 1, math.max(#G.supplyPurposes, #G.supplyCategories) do
        local cb = UI.MakePlanSlot(leftCard, {short = G.supplyPurposes[i]}, 52)
        cb.stBadge.bg:SetColorTexture(0.48, 0.32, 0.08, 1)
        cb.stBadge.txt:SetText("−")
        cb:SetScript("OnClick", function(_, button)
            local raid = IsRaidMode()
            if button == "RightButton" then
                if raid then
                    local rows, allChecked = {}, true
                    for _, row in ipairs(raidPlan.overview) do
                        if row.purpose == i then
                            rows[#rows + 1] = row
                            allChecked = allChecked and RowChecked(row)
                        end
                    end
                    for _, row in ipairs(rows) do G.CheckRaidPlanRow(raidPlan, row, not allChecked) end
                    G.RefreshRaidSupplies()
                else
                    local check = cb.selectedItems ~= cb.totalItems
                    for _, e in ipairs(G.supplyAllRecs or {}) do
                        if (e.purpose or e.catIndex) == i then G.CheckLevelingSupply(e, check) end
                    end
                end
                G.RefreshUI()
            else
                local current = raid and selectedRaidCat or selectedLvCat
                OpenPurpose(current == i and (raid or not levelFocus) and 0 or i)
            end
        end)
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.slotLbl:GetText())
            if self.totalItems and self.totalItems > 0 then
                GameTooltip:AddLine(("当前方案已勾选 %d / %d 件"):format(self.selectedItems, self.totalItems))
            end
            GameTooltip:AddLine(self.totalItems > 0 and "左键查看候选 · 右键勾选本栏推荐" or "左键查看候选", 0.75, 0.84, 0.94)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", G.HideAllTooltips)
        ui.catBtns[i] = cb
    end

    local clearBtn = UI.MakeButton(leftCard, NAV_W - 18, 24, "清空已勾补给", "subtle")
    clearBtn:SetPoint("BOTTOM", 0, 8)
    clearBtn.label:SetFontObject(UI.Font(11))
    clearBtn:SetScript("OnClick", function()
        if IsRaidMode() then
            G.ClearRaidChecks()
            G.Toast("已清空团本补给勾选", "ok")
        else
            local cart = AllSetDB and AllSetDB.cart
            if cart then
                for k, m in pairs(cart) do
                    if not m.tradeEnchant and G.IsSupplyCartEntry(m) then
                        cart[k] = nil
                    end
                end
            end
            G.Toast("已清空升级补给勾选", "ok")
        end
    end)
    ui.clearBtn = clearBtn

    ---------------------------------------------------------------------------
    -- Right Glass Card: Consumables List with +/- Steppers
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

    ui.mainTitle = UI.MakeLabel(head, 14, 1, 1, 1, 0.98)
    ui.mainTitle:SetPoint("TOPLEFT", 14, -9)
    UI.RegisterTitle(ui.mainTitle, false)

    ui.mainSub = UI.MakeLabel(head, 11, 0.68, 0.76, 0.86, 0.88)
    ui.mainSub:SetPoint("TOPLEFT", ui.mainTitle, "BOTTOMLEFT", 0, -4)

    ui.headSubBtn = UI.MakeButton(head, 88, 24, "查看清单", "subtle")
    ui.headSubBtn:SetPoint("RIGHT", -12, 0)
    ui.headSubBtn.label:SetFontObject(UI.Font(11))
    ui.headSubBtn:SetScript("OnClick", function()
        if (IsRaidMode() and selectedRaidCat ~= 0) or (not IsRaidMode() and selectedLvCat ~= 0) then OpenPurpose(0)
        else G.SelectTab("cart", false) end
    end)

    ui.strategy = UI.AddChevron(UI.MakeButton(head, 76, 24, "按推荐", "primary"))
    local town=G.Town and G.Town.BuildStrip and G.Town.BuildStrip(rightCard,head,ui.headSubBtn)
    ui.strategy:SetPoint("RIGHT", town or ui.headSubBtn, "LEFT", -6, 0)
    ui.strategy.label:SetFontObject(UI.Font(11))
    ui.strategy:SetScript("OnClick", function(self)
        local db = G.EnsurePrepDB()
        local function selectMode(mode)
            db.raidPlanStrategy = mode
            G.RefreshRaidSupplies()
            OpenPurpose(0)
        end
        UI.ShowDropdown(self, {
            {text = "按推荐", sub = "按专精强化，适用时优先元素磨刀石", checked = db.raidPlanStrategy ~= "price",
                onClick = function() selectMode(nil) end},
            {text = "按价格", sub = IsRaidMode() and "组合按补齐小计比价，近战用致密石" or "按等级和武器选经济用石，保留手选", checked = db.raidPlanStrategy == "price",
                onClick = function() selectMode("price") end},
        }, 302)
    end)

    for _, label in ipairs({ui.mainSub, ui.mainTitle}) do
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
    end
    local hRule = UI.MakeGlowRule(rightCard, 220, 0.78)
    hRule:SetPoint("TOPLEFT", 1, -51)
    hRule:SetPoint("TOPRIGHT", -1, -51)

    -- Role Combo Pack Strip (shown only when viewing ★ 组合套餐)
    local packBar = CreateFrame("Frame", nil, rightCard)
    packBar:SetPoint("TOPLEFT", 1, -52)
    packBar:SetPoint("TOPRIGHT", -1, -52)
    packBar:SetHeight(34)
    local pbBg = UI.Crisp(packBar:CreateTexture(nil, "BACKGROUND"))
    pbBg:SetAllPoints()
    UI.RegisterSurface(packBar, "bar", { bgTex = pbBg, alpha = 0.40 })
    ui.packBar = packBar

    local packBarRule = UI.MakeGlowRule(rightCard, 220, 0.60)
    packBarRule:SetPoint("TOPLEFT", 1, -86)
    packBarRule:SetPoint("TOPRIGHT", -1, -86)
    ui.packBarRule = packBarRule

    local pbNormal = CreateFrame("Frame", nil, packBar)
    pbNormal:SetAllPoints()
    ui.pbNormal = pbNormal

    local function MakeRoleBtn(anchor, xOff, w, text, packKey)
        local b = UI.MakeButton(pbNormal, w, 22, text, "subtle")
        if anchor then
            b:SetPoint("LEFT", anchor, "RIGHT", xOff, 0)
        else
            b:SetPoint("LEFT", xOff, 0)
        end
        b.label:SetFontObject(UI.Font(11))
        if packKey then
            b:SetScript("OnClick", function() BrowsePack(packKey) end)
        end
        return b
    end

    ui.roleSpec = MakeRoleBtn(nil, 10, 96, "当前专精", nil)
    ui.roleSpec:SetScript("OnClick", function() BrowsePack(G.GetDefaultRaidPackKey()) end)
    ui.roleCustom = UI.AddChevron(MakeRoleBtn(ui.roleSpec, 4, 86, "自定义", nil))
    ui.roleCustom:SetScript("OnClick", function(self)
        local active = G.GetActiveRaidPackKey()
        local customs = G.GetCustomRaidPacks()
        local entries = {
            {
                text = "|cff57e094+ 另存当前为新套餐|r",
                sub = "新建",
                onClick = function()
                    creatingPack = true
                    if ui.newPackInput then ui.newPackInput:SetText("") end
                    M.Refresh()
                    if ui.newPackInput then ui.newPackInput:SetFocus() end
                end,
            },
        }
        if #customs > 0 then
            entries[#entries + 1] = { isHeader = true, text = "— 我的自定义套餐 —" }
            for _, cp in ipairs(customs) do
                local cnt = 0
                for _, on in pairs(cp.items or {}) do if on then cnt = cnt + 1 end end
                local ck = cp.key
                entries[#entries + 1] = {
                    text = cp.name or "自定义套餐",
                    sub = tostring(cnt) .. " 项",
                    checked = (active == ck),
                    onClick = function() BrowsePack(ck) end,
                }
            end
        end
        UI.ShowDropdown(self, entries, 232, "TOPLEFT")
    end)

    -- Right-side pack action buttons
    ui.packResetBtn = UI.MakeButton(pbNormal, 44, 22, "重置", "subtle")
    ui.packResetBtn:SetPoint("RIGHT", -10, 0)
    ui.packResetBtn.label:SetFontObject(UI.Font(11))
    ui.packResetBtn:SetScript("OnClick", function()
        local ok, msg = G.ResetOrDeleteActiveRaidPack()
        if ok and msg then G.Toast(msg, "ok") end
        G.RefreshUI()
    end)

    ui.packSyncBtn = UI.MakeButton(pbNormal, 62, 22, "同步已勾", "subtle")
    ui.packSyncBtn:SetPoint("RIGHT", ui.packResetBtn, "LEFT", -4, 0)
    ui.packSyncBtn.label:SetFontObject(UI.Font(11))
    ui.packSyncBtn._tipTitle = "同步当前勾选为套餐"
    ui.packSyncBtn._tipBody = "将当前勾选的补给保存到套餐（新增勾选的加入，取消勾选的移出）。自定义套餐同时保存每项的目标数量；未同步的修改不会在切换后保留。"
    ui.packSyncBtn:SetScript("OnClick", function()
        local cnt, nm = G.SyncCheckedToActiveRaidPack()
        if (cnt or 0) > 0 then
            local meta = G.GetRaidPackMeta()
            local saved = meta and meta.isCustom and "补给及数量" or "补给"
            G.Toast(("已将当前勾选的 %d 项%s保存至【%s】套餐"):format(cnt, saved, nm or ""), "ok")
        else
            G.Toast("当前未勾选任何补给，请先在下方分类勾选后再同步", "warn")
        end
        G.RefreshUI()
    end)

    -- Inline Create Custom Pack Bar
    local pbCreate = CreateFrame("Frame", nil, packBar)
    pbCreate:SetAllPoints()
    pbCreate:Hide()
    ui.pbCreate = pbCreate

    local newPackCancel = UI.MakeButton(pbCreate, 52, 22, "取消", "subtle")
    newPackCancel:SetPoint("RIGHT", -10, 0)
    newPackCancel.label:SetFontObject(UI.Font(11))
    newPackCancel:SetScript("OnClick", function()
        creatingPack = false
        if ui.newPackInput then ui.newPackInput:ClearFocus() end
        M.Refresh()
    end)

    local function CommitNewPack()
        local nm = ui.newPackInput and ui.newPackInput:GetText() or ""
        local key, res = G.CreateCustomRaidPack(nm, true)
        if key then
            creatingPack = false
            if ui.newPackInput then ui.newPackInput:SetText(""); ui.newPackInput:ClearFocus() end
            G.Toast(("已创建自定义套餐「%s」（含 %d 项补给）"):format(strtrim(nm), res or 0), "ok")
            G.RefreshUI()
        else
            G.Toast(res or "请输入套餐名称", "warn")
        end
    end

    local newPackSave = UI.MakeButton(pbCreate, 76, 22, "保存套餐", "primary")
    newPackSave:SetPoint("RIGHT", newPackCancel, "LEFT", -6, 0)
    newPackSave.label:SetFontObject(UI.Font(11))
    newPackSave:SetScript("OnClick", CommitNewPack)

    local newPackInput = UI.MakeGlassInput(pbCreate, "输入自定义套餐名（如：MC黑龙火抗 / 速刷竞速）…")
    newPackInput:SetPoint("LEFT", 10, 0)
    newPackInput:SetPoint("RIGHT", newPackSave, "LEFT", -8, 0)
    newPackInput:SetHeight(24)
    newPackInput:SetScript("OnTextChanged", function(self)
        if self._placeholder then self._placeholder:SetShown((self:GetText() or "") == "") end
    end)
    newPackInput:SetScript("OnEnterPressed", CommitNewPack)
    newPackInput:SetScript("OnEscapePressed", function(self)
        creatingPack = false
        self:ClearFocus()
        M.Refresh()
    end)
    ui.newPackInput = newPackInput

    local listHost = CreateFrame("Frame", nil, rightCard)
    listHost:SetPoint("TOPLEFT", 1, -108)
    listHost:SetPoint("BOTTOMRIGHT", -1, 26)
    ui.drawRows = UI.MakeRowPager(listHost)
    ui.listHost = listHost
    ui.columns = UI.MakePlanHeader(listHost, "小计")

    ui.emptyLabel = UI.MakeLabel(listHost, 13, 0.65, 0.72, 0.82, 0.85)
    ui.emptyLabel:SetPoint("CENTER", 0, 10)
    ui.emptyLabel:SetText("没有匹配的补给物品")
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

        r.buyBtn = UI.MakeButton(r, 42, 24, "单买", "subtle")
        r.buyBtn.label:SetFontObject(UI.Font(11))

        -- Add to / Remove from Active Combo Pack button (Raid Mode only)
        r.packActBtn = UI.MakeButton(r, 48, 22, "+套餐", "subtle")
        r.packActBtn:SetPoint("RIGHT", r.buyBtn, "LEFT", -5, 0)
        r.packActBtn.label:SetFontObject(UI.Font(10))
        r.packActBtn:SetScript("OnClick", function()
            local e = r._entry
            if not e or not e.isRaidSupply then return end
            if e.replaceFrom then
                if G.ReplaceRaidPlanRow(raidPlan, e.replaceFrom, e.planRow) then OpenPurpose(0)
                else G.Toast("方案已变动，请重新选择", "info"); G.RefreshUI() end
                return
            end
            if e.inActivePack then
                local name = G.RemoveItemFromActiveRaidPack(e.id, false)
                G.Toast(("已将「%s」移出【%s】套餐"):format(e.item.name, name or "组合套餐"), "ok")
            else
                local name = G.AddItemToActiveRaidPack(e.id, false)
                if name then G.Toast(("已将「%s」加入【%s】套餐"):format(e.item.name, name), "ok")
                else G.Toast("当前套餐已覆盖这件补给的效果", "info") end
            end
            G.RefreshUI()
        end)

        r.check = UI.MakeCheck(r, 18, function(_, checked)
            local e = r._entry
            if not e then return end
            local detail = (IsRaidMode() and selectedRaidCat > 0) or (not IsRaidMode() and selectedLvCat > 0)
            CheckEntry(e, checked, checked and detail)
        end)

        r.price = UI.MakeLabel(r, 12, 1, 0.84, 0.36, 0.96)
        r.price:SetWidth(72)
        r.price:SetJustifyH("RIGHT")

        r.inv = UI.MakeLabel(r, 10, 0.65, 0.74, 0.86, 0.88)
        r.inv:SetWidth(72)
        r.inv:SetJustifyH("RIGHT")
        r.quantity = UI.SetupPlanRow(r, r.buyBtn, r.inv, function(qty)
            local e = r._entry
            if e.planRow then G.SetRaidPlanQty(e.planRow, qty)
            elseif e.isRaidSupply then G.SetRaidItemQty(e.id, qty)
            else G.SetPlanSlotQty(20 + e.catIndex, e.item, qty) end
        end)

        r.line1 = UI.MakeLabel(r, 12, 0.96, 0.98, 1.0, 0.96)
        r.line1:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -2)
        r.line1:SetPoint("RIGHT", r.price, "LEFT", -8, 0)
        r.line1:SetJustifyH("LEFT")
        r.line1:SetWordWrap(false)

        r.line2 = UI.MakeLabel(r, 11, 0.68, 0.76, 0.86, 0.88)
        r.line2:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
        r.line2:SetPoint("RIGHT", r.inv, "LEFT", -8, 0)
        r.line2:SetJustifyH("LEFT")
        r.line2:SetWordWrap(false)

        r:SetScript("OnEnter", function(self)
            local c = UI.P.rowHover
            self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
            local ar, ag, ab = UI.Accent()
            self.bar:SetColorTexture(ar, ag, ab, 0.92)
            self.bar:Show()
            local e = self._entry
            if e and e.planRow then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(e.title)
                if e.hint then GameTooltip:AddLine(e.hint, 1, 0.82, 0.36, true) end
                if e.planRow.group then
                    GameTooltip:AddLine(e.planRow.label or e.planRow.group.name, 0.52, 0.84, 1)
                    if e.planRow.group.matchWeapon then
                        GameTooltip:AddLine(e.planRow.group.summary, 0.72, 0.78, 0.86, true)
                    end
                end
                for _, member in ipairs(e.members) do
                    GameTooltip:AddLine(member.item.name .. " · " .. (member.desc or ""), 0.8, 0.88, 0.98, true)
                    local qty = ("目标 %d · 已有 %d · 缺 %d"):format(G.RaidPlanQty(member), member.effOwned, math.max(0, G.RaidPlanQty(member) - member.effOwned))
                    if member.checked then qty = qty .. (" · 清单 %d"):format(member.targetQty) end
                    GameTooltip:AddLine(qty)
                end
                GameTooltip:Show()
            elseif e then
                G.ShowSupplyTooltip(self, e)
                if e.pickKey then
                    local hint = G.GetLevelingSwapHint(e)
                    if hint then GameTooltip:AddLine(hint, 1, 0.80, 0.40, true) end
                    if e.purpose == 6 or e.purpose == 7 or e.catIndex == 22 or e.catIndex == 23 or e.catIndex == 24 then
                        GameTooltip:AddLine("红药、蓝药与爆发药水共用冷却，按需使用。", 0.68, 0.84, 1, true)
                    elseif e.catIndex == 10 or e.def.secondary == 10 then
                        GameTooltip:AddLine("智力加成与法师的奥术智慧不叠加。", 0.68, 0.84, 1, true)
                    elseif e.catIndex == 11 then
                        GameTooltip:AddLine("精神加成与牧师的神圣之灵不叠加。", 0.68, 0.84, 1, true)
                    end
                    GameTooltip:Show()
                end
            end
        end)
        r:SetScript("OnLeave", function(self)
            local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
            self.bg:SetColorTexture(z[1], z[2], z[3], z[4])
            if not self._checked then self.bar:Hide() end
            G.HideAllTooltips()
        end)
        r:SetScript("OnClick", function(self, btn)
            local e = self._entry
            if not e then return end
            if IsShiftKeyDown() and e.item and e.item.link and ChatEdit_InsertLink then
                local link = e.item.link
                if e.pickKey then link = select(2, C_Item.GetItemInfo(e.item.id)) or link end
                ChatEdit_InsertLink(link)
                return
            end
            local overview = (IsRaidMode() and selectedRaidCat == 0) or (not IsRaidMode() and selectedLvCat == 0)
            if not overview and btn == "RightButton" then BuyEntry(e)
            else self.check:Toggle() end
        end)
        r.buyBtn:SetScript("OnClick", function(self)
            local e = r._entry
            if not e then return end
            if (IsRaidMode() and selectedRaidCat == 0) or (not IsRaidMode() and selectedLvCat == 0) then
                OpenPurpose(e.purpose or e.catIndex, e.planRow and e.planRow.slot or (e.pickKey and e.item.id),
                    e.planRow and e.planRow.key)
            else BuyEntry(e) end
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
    page:HookScript("OnShow", function()
        showPackTools, creatingPack = false, false
        ResetPurpose(0)
        if not page._allSetSelecting then M.Refresh() end
    end)
end

local function DrawPurposes(raid)
    local recommended, fallback, checked, totals = {}, {}, {}, {}
    if raid then
        for _, row in ipairs(raidPlan.overview) do
            recommended[row.purpose] = recommended[row.purpose] or row.members[1]
            totals[row.purpose] = (totals[row.purpose] or 0) + #row.members
            for _, member in ipairs(row.members) do
                if member.checked then checked[row.purpose] = (checked[row.purpose] or 0) + 1 end
            end
        end
        for _, row in ipairs(raidPlan.candidates) do fallback[row.purpose] = fallback[row.purpose] or row.members[1] end
    else
        for _, e in ipairs(G.supplyAllRecs or {}) do
            local i = e.purpose or e.catIndex
            recommended[i] = recommended[i] or e
            totals[i] = (totals[i] or 0) + 1
            if G.IsItemInCart(e.item, 20 + e.catIndex) then checked[i] = (checked[i] or 0) + 1 end
        end
        for i, list in ipairs(G.supplyLists or {}) do fallback[i] = list[1] end
    end
    local position = 0
    for i, b in ipairs(ui.catBtns) do
        local label = raid and G.supplyPurposes[i] or (G.supplyCategories[i] and G.supplyCategories[i].short)
        if (raid or i > 5) and not fallback[i] then label = nil end
        if raid and i == 12 and raidPlan.spec and raidPlan.spec.class == "ROGUE" then label = "毒药" end
        b:SetShown(label ~= nil)
        if label then
            local e = recommended[i] or fallback[i]
            b:ClearAllPoints()
            local pos = raid and i - 1 or position
            b:SetPoint("TOPLEFT", 20 + (pos % 4) * 65, -96 - math.floor(pos / 4) * 72)
            position = position + 1
            b.slotLbl:SetText(label)
            b.icon:SetTexture(e and G.ItemTexture(e.item) or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.icon:SetDesaturated(not recommended[i])
            b.selGlow:SetShown((raid and selectedRaidCat or selectedLvCat) == i)
            b.selectedItems, b.totalItems = checked[i] or 0, totals[i] or 0
            b.chkBadge:SetShown(b.totalItems > 0 and b.selectedItems == b.totalItems)
            b.stBadge:SetShown(b.selectedItems > 0 and b.selectedItems < b.totalItems)
        end
    end
end

function M.Refresh()
    if not ui.footRight then return end
    local db = G.EnsurePrepDB()
    local raid = IsRaidMode()
    if not raid then
        -- Raid mode skips the alchemy price lookups. Populate them on first open.
        if not G.supplyLists[6] or G.levelWeaponStrategy ~= db.raidPlanStrategy then G.RankSupplies() end
        local list = G.supplyLists[selectedLvCat]
        if selectedLvCat > 5 and (not list or not list[1]) then
            ResetPurpose(0)
        elseif levelFocus then
            local current
            for _, e in ipairs(list or {}) do
                if e.item.id == levelFocus then current = true; break end
            end
            if not current then ResetPurpose(0) end
        end
    end
    local ar, ag, ab = UI.Accent()

    ui.btnModeRaid:SetKind(raid and "primary" or "subtle")
    ui.btnModeLevel:SetKind((not raid) and "primary" or "subtle")
    ui.raidBar:SetShown(raid)
    ui.levelBar:SetShown(not raid)
    ui.strategy.label:SetText(db.raidPlanStrategy == "price" and "按价格" or "按推荐")
    ui.mainTitle:SetPoint("RIGHT", ui.strategy, "LEFT", -8, 0)
    ui.mainSub:SetPoint("RIGHT", ui.strategy, "LEFT", -8, 0)

    local query = ui.search:GetText() or ""

    local onHome = (raid and selectedRaidCat == 0) or (not raid and selectedLvCat == 0)
    ui.headSubBtn.label:SetText(onHome and "查看清单" or "返回总览")
    ui.headSubBtn:SetKind(onHome and "subtle" or "primary")
    -- The item header starts 20 px above the list. Leave room for both
    -- the optional pack controls and the restock summary in either mode.
    local base=raid and showPackTools and 87 or 52
    local extra=G.Town and G.Town.RefreshStrip and G.Town.RefreshStrip(base) or 0
    ui.listHost:ClearAllPoints()
    ui.listHost:SetPoint("TOPLEFT",1,-base-extra-21)
    ui.listHost:SetPoint("BOTTOMRIGHT",-1,26)
    if raid then
        raidPlan = G.BuildRaidPlan()
        ui.sceneFilter.label:SetText(db.raidScene == "dungeon" and "日常五人本" or "★ 团本满配")
        local spec = G.GetActivePrepSpec()
        local pack = G.prepActivePack or G.RefreshActiveRaidPackState()
        local pMeta = pack and pack.meta
        local showPackBar = showPackTools

        ui.specBtn.label:SetText(spec and spec.name or "选择专精")
        ui.swDeduct:SetChecked(db.prepDeductOwned, false)
        ui.swBank:SetChecked(db.prepIncludeBank, false)
        if ui.swOpt then ui.swOpt:SetChecked(db.prepShowOptional, false) end
        if ui.swP2 then ui.swP2:SetChecked(db.prepIncludeP2, false) end
        ui.resetFilterBtn:SetKind((selectedRaidCat ~= 0 or query ~= "" or db.prepIncludeP2 or db.prepShowOptional or not db.prepDeductOwned or db.prepIncludeBank or db.raidPlanStrategy == "price") and "default" or "subtle")

        ui.packBtn:Show()
        ui.packBtn:ClearAllPoints()
        ui.packBtn:SetPoint("BOTTOMLEFT", 8, 42)
        ui.packBtn:SetPoint("BOTTOMRIGHT", -8, 42)
        ui.packRule:Hide()
        ui.ovBtn:ClearAllPoints()
        ui.ovBtn:SetPoint("TOPLEFT", 1, -40)
        ui.ovBtn:SetPoint("TOPRIGHT", -1, -40)
        ui.ovBtn:SetHeight(34)
        ui.catRule:ClearAllPoints()
        ui.catRule:SetPoint("TOPLEFT", 1, -76)
        ui.catRule:SetPoint("TOPRIGHT", -1, -76)
        ui.packBtn.title:SetText((pMeta and pMeta.short or "角色") .. "套餐")
        local modMark = (pack and pack.isModified) and "*" or ""
        ui.packBtn.sub:SetText(showPackBar and "收起管理" or "管理套餐")
        ui.packBtn.bg:SetColorTexture(UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3], 0.16)
        ui.packBtn.bar:SetColorTexture(UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3], 0.98)
        ui.packBtn.bar:Show()

        local st = G.prepRaidStats or { checked = 0, needItems = 0, estCost = 0, hiddenOptional = 0, hiddenP2 = 0 }
        ui.ovBtn.title:SetText(selectedRaidCat == 0 and "补给栏位" or "← 全部补给")
        local scene = db.raidScene == "dungeon" and "五人本" or "团本"
        local sceneSelected = 0
        for _, row in ipairs(raidPlan.overview) do
            if RowChecked(row) then sceneSelected = sceneSelected + 1 end
        end
        local sceneCount = ("%s已选 %d/%d"):format(scene, sceneSelected, #raidPlan.overview)
        ui.ovBtn.badge:SetText(sceneCount)
        ui.packBtn.right:SetText("当前 · " .. sceneCount .. modMark)
        if selectedRaidCat == 0 then
            ui.ovBtn.bg:SetColorTexture(ar, ag, ab, 0.16)
            ui.ovBtn.bar:SetColorTexture(ar, ag, ab, 0.96)
            ui.ovBtn.bar:Show()
        else
            ui.ovBtn.bg:SetColorTexture(0, 0, 0, 0)
            ui.ovBtn.bar:Hide()
        end

        DrawPurposes(true)

        -- Right Panel Pack Bar + ListHost positioning
        ui.packBar:SetShown(showPackBar)
        ui.packBarRule:SetShown(showPackBar)

        if showPackBar then
            ui.pbNormal:SetShown(not creatingPack)
            ui.pbCreate:SetShown(creatingPack)
            local pGrp = pMeta and pMeta.group or ""
            ui.roleSpec:SetKind(pack and not pack.isCustom and "primary" or "default")
            ui.roleCustom:SetKind(pGrp == "custom" and "primary" or "default")
            ui.roleCustom.label:SetText(pGrp == "custom" and (pMeta.short or "自定义") or "自定义")

            local canResetOrDel = pack and (pack.isCustom or pack.isModified)
            ui.packResetBtn:SetShown(canResetOrDel)
            ui.packResetBtn.label:SetText((pack and pack.isCustom) and "删除" or "重置")
            ui.packResetBtn:SetKind((pack and pack.isCustom) and "danger" or "subtle")
            ui.packSyncBtn:ClearAllPoints()
            if canResetOrDel then
                ui.packSyncBtn:SetPoint("RIGHT", ui.packResetBtn, "LEFT", -4, 0)
            else
                ui.packSyncBtn:SetPoint("RIGHT", -10, 0)
            end
        end

        local replaceFrom
        if focusKey and selectedRaidCat > 0 and not pack.isCustom then
            for _, current in ipairs(raidPlan.overview) do
                if current.slot == focusSlot and current.key == focusKey then replaceFrom = current; break end
            end
        end
        local items = FilterRaidEntries(query)
        local actionWidth = (selectedRaidCat > 0 or showPackBar) and 108 or 60
        ui.columns.action:SetWidth(actionWidth)
        ui.columns.actionLabel:SetText(selectedRaidCat == 0 and not showPackBar and "换选" or "操作")
        local title = G.supplyPurposes[selectedRaidCat]
        ui.mainTitle:SetText((title and (title .. " · 候选方案") or (scene .. "补给方案")) .. " · " .. (pMeta and pMeta.short or spec.name))
        local summary = ("%s · 补给清单待补 %d 种 · %s"):format(
            sceneCount, st.needItems, UI.ShoppingAmount(G.prepRaidByID, st.estCost))
        if raidPlan.previewWeapons and (selectedRaidCat == 0 or selectedRaidCat == 8) then
            summary = summary .. " · 跨职业预览：在「武器油石」选石，可叠加毒药"
        end
        ui.mainSub:SetText(summary)

        local visRows = VisibleRowCount()
        local maxOff = math.max(0, #items - visRows)
        ui.drawRows(scrollOffset, maxOff, function(offset)
            scrollOffset = offset
            ui.emptyLabel:SetShown(#items == 0)

            for i = 1, MAX_ROWS do
                local r = ui.rows[i]
                local e = (i <= visRows) and items[scrollOffset + i] or nil
                if e then
                    r._entry = e
                    r._checked = e.checked
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
                    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
                    local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                    r.bg:SetColorTexture(z[1], z[2], z[3], z[4])
                    if e.checked then
                        r.bar:SetColorTexture(UI.COLORS.up[1], UI.COLORS.up[2], UI.COLORS.up[3], 0.92)
                        r.bar:Show()
                    else
                        r.bar:Hide()
                    end

                    r.icon:SetItem(e.id, e.item.link, e.item.icon, e.item.quality, false)
                    local row = e.planRow
                    local hand = row.slot == "poisonMain" and "主手毒药" or (row.slot == "poisonOff" and "副手毒药")
                    local badge = selectedRaidCat == 0 and (hand or G.supplyPurposes[row.purpose]) or
                        (row.automatic and (row.current and "当前·自动" or "自动") or (row.current and "已选用" or "备选"))
                    r.line1:SetText(("|c%s[%s]|r %s"):format(UI.AccentHex(0.24), badge, e.title))
                    r.line2:SetText(e.desc)
                    e.inActivePack = row.members[1].inActivePack
                    e.replaceFrom = (row.slot == focusSlot and replaceFrom) or nil
                    r.packActBtn:SetShown(e.replaceFrom ~= nil or ((selectedRaidCat > 0 or showPackBar) and #row.members == 1))
                    local sameChoice = e.replaceFrom and e.replaceFrom.key == row.key
                    r.packActBtn:SetEnabled(not sameChoice)
                    r.packActBtn.label:SetText(e.replaceFrom and (sameChoice and "已选用" or "选用") or (e.inActivePack and "移出" or "+套餐"))
                    r.packActBtn:SetKind("subtle")
                    r.columns.action:SetWidth(actionWidth)
                    local qty = G.RaidPlanQty(e.members[1])
                    local key = (db.raidScene or "raid") .. "/" .. row.slot .. "/" .. row.key
                    for _, member in ipairs(e.members) do
                        key = key .. "/" .. member.id
                        if G.RaidPlanQty(member) ~= qty then qty = nil end
                    end
                    r.quantity:Bind(key, qty)

                    if e.def and e.def.bop then
                        r.price:SetText(("|c%s自备/非AH|r"):format(UI.HEX.warn))
                        r.inv:SetText(e.needQty <= 0 and ("|c%s已有 %d|r"):format(UI.HEX.up, e.effOwned or 0) or ("缺 |c%s×%d|r"):format(UI.HEX.warn, e.needQty))
                        r.buyBtn:SetEnabled(false)
                        r.buyBtn.label:SetText("自备")
                    elseif e.needQty <= 0 then
                        r.price:SetText(("|c%s库存充足|r"):format(UI.HEX.up))
                        r.inv:SetText(("|c%s已有 %d|r"):format(UI.HEX.up, e.effOwned or 0))
                        r.buyBtn:SetEnabled(true)
                        r.buyBtn.label:SetText("单买")
                    else
                        r.price:SetText(e.hasPrice and UI.Money(e.subtotal, true) or ("|c%s暂无行情|r"):format(UI.HEX.dim))
                        r.inv:SetText(("需买 |c%s×%d|r"):format(UI.HEX.gold, e.needQty))
                        r.buyBtn:SetEnabled(true)
                        r.buyBtn.label:SetText("单买")
                    end

                    r.buyBtn:SetShown(selectedRaidCat > 0 or #raidPlan.bySlot[row.slot] > 1)
                    if selectedRaidCat == 0 then
                        r.buyBtn:SetEnabled(true)
                        r.buyBtn.label:SetText("换选")
                    end
                    r.check:SetChecked(e.checked)
                    r:Show()
                else
                    r:Hide()
                end
            end

            ui.footLeft:SetText(#items > 0 and ("第 %d-%d / %d 项"):format(scrollOffset + 1, math.min(#items, scrollOffset + visRows), #items) or "0 项")
            ui.footRight:SetText(selectedRaidCat == 0 and "点击行勾选 · 换选查看候选" or "点击行勾选或取消 · 右键单买")
        end)
    else
        ui.packBtn:Hide()
        ui.packRule:Hide()
        ui.packBar:Hide()
        ui.packBarRule:Hide()
        ui.ovBtn:ClearAllPoints()
        ui.ovBtn:SetPoint("TOPLEFT", 1, -44)
        ui.ovBtn:SetPoint("TOPRIGHT", -1, -44)
        ui.ovBtn:SetHeight(34)
        ui.catRule:ClearAllPoints()
        ui.catRule:SetPoint("TOPLEFT", 1, -79)
        ui.catRule:SetPoint("TOPRIGHT", -1, -79)
        ui.columns.action:SetWidth(60)
        ui.columns.actionLabel:SetText(selectedLvCat == 0 and "换选" or "操作")

        local prof = G.GetActiveProfile and G.GetActiveProfile()
        local lv = G.GetTargetLevel and G.GetTargetLevel() or (UnitLevel("player") or 60)
        local spec = db.autoProfile and G.GetActiveGearSpec()
        ui.profBtn.label:SetText(spec and spec.name or (prof and prof.name or "流派"))
        ui.resetFilterBtn:SetKind((selectedLvCat > 0 or query ~= "" or db.raidPlanStrategy == "price") and "default" or "subtle")
        ui.lvLabel:SetText("Lv " .. tostring(lv))
        ui.lvReset:SetShown(AllSetDB and not AllSetDB.followLevel)

        ui.ovBtn.title:SetText("全部升级推荐")
        ui.ovBtn.badge:SetText(("Lv %d"):format(lv))
        if selectedLvCat == 0 then
            ui.ovBtn.bg:SetColorTexture(ar, ag, ab, 0.16)
            ui.ovBtn.bar:SetColorTexture(ar, ag, ab, 0.96)
            ui.ovBtn.bar:Show()
        else
            ui.ovBtn.bg:SetColorTexture(0, 0, 0, 0)
            ui.ovBtn.bar:Hide()
        end

        DrawPurposes(false)

        local items = G.GetFilteredSupplies(selectedLvCat, query, levelFocus)
        local cDef = selectedLvCat > 0 and G.supplyCategories and G.supplyCategories[selectedLvCat]
        local focus = levelFocus and G.supplyByID[levelFocus]
        local title = focus and ("换选 · " .. focus.name) or (cDef and cDef.name or "升级补给与强化")
        ui.mainTitle:SetText(title .. " · Lv " .. tostring(lv))
        ui.mainSub:SetText(("%d 项可用 · %s"):format(#items, cDef and cDef.slotHint or "药水、药剂、经验料理与装备强化 · 同效果择一"))

        local visRows = VisibleRowCount()
        local maxOff = math.max(0, #items - visRows)
        ui.drawRows(scrollOffset, maxOff, function(offset)
            scrollOffset = offset
            ui.emptyLabel:SetShown(#items == 0)

            for i = 1, MAX_ROWS do
                local r = ui.rows[i]
                local e = (i <= visRows) and items[scrollOffset + i] or nil
                if e then
                    local inCart = G.IsItemInCart(e.item, 20 + e.catIndex)
                    r._entry = e
                    r._checked = inCart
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

                    r.icon:SetItem(e.item.id, e.item.link, e.item.icon, e.item.quality, false)
                    local prefix = e.manual and "自选 · " or (e.recommended and "★ " or "")
                    r.line1:SetText(("%s  |c%s[%s%s]|r"):format(UI.ColoredItemName(e.item), UI.AccentHex(0.24), prefix, e.fitLabel or "适用"))
                    r.line2:SetText(("%s  ·  需求 Lv %d · 背包 %d"):format(e.desc or "", e.reqLevel or 1, e.bagCount or 0))

                    r.packActBtn:Hide()
                    r.columns.action:SetWidth(60)
                    local qty = G.GetPlanSlotQty(20 + e.catIndex, e.item)
                    r.quantity:Bind("level/" .. e.catIndex .. "/" .. e.item.id, qty)
                    r.price:SetText(e.hasPrice and UI.Money(e.price * qty, true) or ("|c%s暂无行情|r"):format(UI.HEX.dim))
                    r.inv:SetText(("在售 %d"):format(e.item.qty or 0))
                    r.buyBtn:SetEnabled(true)
                    r.buyBtn:SetShown(selectedLvCat > 0 or G.HasLevelingAlternatives(e))
                    r.buyBtn.label:SetText(selectedLvCat == 0 and "换选" or "单买")
                    r.check:SetChecked(inCart)
                    r:Show()
                else
                    r:Hide()
                end
            end

            ui.footLeft:SetText(#items > 0 and ("第 %d-%d / %d 项"):format(scrollOffset + 1, math.min(#items, scrollOffset + visRows), #items) or "0 项")
            ui.footRight:SetText(selectedLvCat == 0 and "点击行勾选 · 换选查看候选"
                or (selectedLvCat > 5 and "勾选替换同效果 · 取消自选恢复推荐 · 右键单买" or "点击行选用或取消 · 右键单买"))
        end)
    end
end

G.RegisterModule("supply", addonName)
