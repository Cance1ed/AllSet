local _, G = ...

-------------------------------------------------------------------------------
-- AllSet · Tab 2: 打本补给 (Raid Consumables & Leveling Supplies)
--   * Top glass strip: [ 团本备战 ] / [ 升级强化 ] mode switch + Presets + Toggles
--   * Left glass card: Glass search input + 6 Raid Categories (or 5 Leveling Cats)
--   * Right glass card: Spacious 48px rows with +/- target qty steppers, live
--     bag/bank inventory deduction, vivid green checks, and single-buy buttons
-------------------------------------------------------------------------------

local UI = G.UI
local M = {}
G.Tabs = G.Tabs or {}
G.Tabs.supply = M

local ROW_H = 48
local MAX_ROWS = 14
local NAV_W = 248

local selectedRaidCat = -1 -- -1 = combo packs, 0 = spec overview, 1..7 = raid category
local selectedLvCat = 0    -- 0 = leveling overview, 1..5 = leveling category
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

local function FilterRaidEntries(query)
    local src
    if selectedRaidCat == -1 then
        src = (G.prepActivePack and G.prepActivePack.entries) or {}
    elseif selectedRaidCat == 0 then
        src = G.prepRaidAll or {}
    else
        src = (G.prepRaidLists and G.prepRaidLists[selectedRaidCat]) or {}
    end
    local q = strtrim(query or ""):lower()
    if q == "" then return src end
    local out = {}
    for _, e in ipairs(src) do
        local nm = (e.item and e.item.name or ""):lower()
        local ds = (e.desc or ""):lower()
        local ft = (e.fitLabel or ""):lower()
        if nm:find(q, 1, true) or ds:find(q, 1, true) or ft:find(q, 1, true) then
            out[#out + 1] = e
        end
    end
    return out
end

local function ShowChoiceGroupDropdown(anchor, cg)
    if not (anchor and cg and cg.key) then return end
    local packKey = G.GetActiveRaidPackKey()
    local curOverride = G.GetRaidPackGroupChoice(packKey, cg.key)
    local autoRes = G.ResolveRaidChoiceGroup(cg.key, nil)

    local autoSub
    if cg.matchWeapon then
        autoSub = autoRes and ("当前：" .. (autoRes.winnerLabel or "")) or "自动匹配"
    elseif autoRes and autoRes.hasPrice and autoRes.winner then
        autoSub = UI.Money(autoRes.winner.totalPrice)
    else
        autoSub = "按扫描物价"
    end

    local entries = {
        { isHeader = true, text = "— " .. (cg.name or "互斥方案切换") .. " —" },
        {
            text = cg.matchWeapon
                and ("|cff57e094★ 自动匹配装备武器|r" .. (autoRes and ("（" .. (autoRes.winnerLabel or "") .. "）") or ""))
                or ("|cff57e094★ 自动选最省|r" .. (autoRes and ("（当前：" .. (autoRes.winnerLabel or "") .. "）") or "")),
            sub = autoSub,
            checked = (curOverride == nil),
            onClick = function()
                local res = G.SetRaidPackGroupChoice(packKey, cg.key, nil)
                G.Toast(("「%s」已恢复为自动最省（当前：%s）"):format(cg.name or "互斥组", (res and res.winnerLabel) or ""), "ok")
                G.RefreshUI()
            end,
        },
        { isHeader = true, text = "— 手动指定固定组合（随时可改） —" },
    }

    for _, opt in ipairs(cg.options or {}) do
        local optKey = opt.key
        local subStr
        if cg.matchWeapon then
            subStr = (autoRes and autoRes.winnerSet and autoRes.winnerSet[opt.items[1]]) and "匹配当前" or "手动指定"
        elseif opt.allPriced then
            if opt.isCheapest then
                subStr = UI.Money(opt.totalPrice) .. " · 最省"
            elseif (opt.deltaCopper or 0) > 0 then
                subStr = UI.Money(opt.totalPrice) .. " (+" .. UI.Money(opt.deltaCopper) .. ")"
            else
                subStr = UI.Money(opt.totalPrice)
            end
        else
            subStr = "待扫AH"
        end
        local itemNames = {}
        for _, iid in ipairs(opt.items or {}) do
            local m = G.GetPrepItemMeta(iid)
            itemNames[#itemNames + 1] = (m and m.name) or ("#" .. tostring(iid))
        end
        entries[#entries + 1] = {
            text = table.concat(itemNames, " + "),
            sub = subStr,
            checked = (curOverride == optKey),
            onClick = function()
                local res = G.SetRaidPackGroupChoice(packKey, cg.key, optKey)
                G.Toast(("「%s」已切换为：%s（已同步套餐与勾选）"):format(cg.name or "互斥组", (res and res.winnerLabel) or opt.label or ""), "ok")
                G.RefreshUI()
            end,
        }
    end

    UI.ShowDropdown(anchor, entries, 326, "TOPRIGHT")
end

local function PickAndApplyPack(packKey)
    local n, saved, gCnt, meta = G.SelectRaidPack(packKey, true)
    selectedRaidCat = -1
    creatingPack = false
    scrollOffset = 0
    local nm = (meta and meta.name) or "组合套餐"
    if (saved or 0) > 0 then
        G.Toast(("已切换并勾选【%s】套餐（%d 项 · %d 组比价省 %s）"):format(nm, n or 0, gCnt or 0, UI.Money(saved)), "ok")
    else
        G.Toast(("已切换并勾选【%s】套餐（共 %d 项，已联动下方分类）"):format(nm, n or 0), "ok")
    end
    G.RefreshUI()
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
    ui.btnModeRaid:SetScript("OnClick", function()
        G.EnsurePrepDB().supplySubMode = "raid"
        scrollOffset = 0
        G.RefreshUI()
    end)

    ui.btnModeLevel = UI.MakeButton(bar, 72, 24, "升级强化", "subtle")
    ui.btnModeLevel:SetPoint("LEFT", ui.btnModeRaid, "RIGHT", 4, 0)
    ui.btnModeLevel.label:SetFontObject(UI.Font(11))
    ui.btnModeLevel:SetScript("OnClick", function()
        G.EnsurePrepDB().supplySubMode = "level"
        scrollOffset = 0
        G.RefreshUI()
    end)

    -- Raid mode controls
    ui.raidBar = CreateFrame("Frame", nil, bar)
    ui.raidBar:SetPoint("LEFT", ui.btnModeLevel, "RIGHT", 8, 0)
    ui.raidBar:SetPoint("RIGHT", -8, 0)
    ui.raidBar:SetHeight(34)

    ui.specBtn = UI.AddChevron(UI.MakeButton(ui.raidBar, 106, 24, "专精", "default"))
    ui.specBtn:SetPoint("LEFT", 0, 0)
    ui.specBtn.label:SetFontObject(UI.Font(11))
    ui.specBtn:SetScript("OnClick", function(self)
        G.ShowSpecDropdown(self, function() scrollOffset = 0 end)
    end)

    ui.presetDung = UI.MakeButton(ui.raidBar, 74, 24, "日常五人本", "subtle")
    ui.presetDung:SetPoint("LEFT", ui.specBtn, "RIGHT", 5, 0)
    ui.presetDung.label:SetFontObject(UI.Font(11))
    ui.presetDung:SetScript("OnClick", function()
        local n, saved, gCnt = G.ApplyRaidPreset("dungeon")
        if (saved or 0) > 0 then
            G.Toast(("已套用【日常五人本】预设（勾选 %d 项 · %d 组比价优选，单轮省 %s）"):format(n, gCnt or 0, UI.Money(saved)), "ok")
        else
            G.Toast(("已套用【日常五人本】预设（勾选 %d 项）"):format(n), "ok")
        end
    end)

    ui.presetRaid = UI.MakeButton(ui.raidBar, 82, 24, "★ 团本满配", "primary")
    ui.presetRaid:SetPoint("LEFT", ui.presetDung, "RIGHT", 5, 0)
    ui.presetRaid.label:SetFontObject(UI.Font(11))
    ui.presetRaid:SetScript("OnClick", function()
        local n, saved, gCnt = G.ApplyRaidPreset("raid")
        if (saved or 0) > 0 then
            G.Toast(("已套用【团本满配】预设（勾选 %d 项 · %d 组比价优选，单轮省 %s）"):format(n, gCnt or 0, UI.Money(saved)), "ok")
        else
            G.Toast(("已套用【团本满配】预设（勾选 %d 项 · 已按当前物价优选互斥组合）"):format(n), "ok")
        end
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
    ui.swP2._tipBody = "默认仅显示当前 P1 已开放物资；开启后会显示奇美拉肉片、元素/神圣磨刀石、卓越巫师/法力之油、赞扎与海山自然合剂等 P2+ 内容。"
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
        G.ShowRoleProfileDropdown(self, function() scrollOffset = 0 end)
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

    local search = UI.MakeGlassInput(leftCard, "搜索药水、合剂、食物或效果…")
    search:SetPoint("TOPLEFT", 10, -8)
    search:SetPoint("TOPRIGHT", -10, -8)
    search:SetScript("OnTextChanged", function(self)
        if self._placeholder then self._placeholder:SetShown((self:GetText() or "") == "") end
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
        selectedRaidCat = -1
        scrollOffset = 0
        G.RefreshUI()
    end)
    packBtn:SetScript("OnEnter", function(self)
        if selectedRaidCat ~= -1 then
            local c = UI.P.rowHover
            self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
        end
    end)
    packBtn:SetScript("OnLeave", function(self)
        if selectedRaidCat ~= -1 then
            self.bg:SetColorTexture(UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3], 0.06)
        end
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
        if IsRaidMode() then selectedRaidCat = 0 else selectedLvCat = 0 end
        scrollOffset = 0
        G.RefreshUI()
    end)
    ui.ovBtn = ovBtn

    local catRule = UI.MakeGlowRule(leftCard, 160, 0.64)
    catRule:SetPoint("TOPLEFT", 1, -115)
    catRule:SetPoint("TOPRIGHT", -1, -115)
    ui.catRule = catRule

    ui.catBtns = {}
    for i = 1, 7 do
        local cb = CreateFrame("Button", nil, leftCard)
        cb:SetPoint("TOPLEFT", 1, -118 - (i - 1) * 43)
        cb:SetPoint("TOPRIGHT", -1, -118 - (i - 1) * 43)
        cb:SetHeight(41)
        cb.bg = UI.Crisp(cb:CreateTexture(nil, "BACKGROUND"))
        cb.bg:SetAllPoints()
        cb.bar = UI.Crisp(cb:CreateTexture(nil, "ARTWORK"))
        cb.bar:SetPoint("TOPLEFT", 0, -3)
        cb.bar:SetPoint("BOTTOMLEFT", 0, 3)
        cb.bar:SetWidth(2)
        cb.bar:Hide()

        cb.title = UI.MakeLabel(cb, 12, 0.92, 0.96, 1.0, 0.96)
        cb.title:SetPoint("TOPLEFT", 12, -6)
        cb.title:SetJustifyH("LEFT")

        cb.right = UI.MakeLabel(cb, 11, 0.70, 0.78, 0.88, 0.90)
        cb.right:SetPoint("TOPRIGHT", -10, -7)
        cb.right:SetJustifyH("RIGHT")

        cb.sub = UI.MakeLabel(cb, 10, 0.58, 0.66, 0.76, 0.85)
        cb.sub:SetPoint("BOTTOMLEFT", 12, 6)
        cb.sub:SetPoint("BOTTOMRIGHT", -10, 6)
        cb.sub:SetJustifyH("LEFT")
        cb.sub:SetWordWrap(false)

        cb:SetScript("OnClick", function()
            if IsRaidMode() then
                selectedRaidCat = (selectedRaidCat == i) and -1 or i
            else
                selectedLvCat = (selectedLvCat == i) and 0 or i
            end
            scrollOffset = 0
            G.RefreshUI()
        end)
        cb:SetScript("OnEnter", function(self)
            local sel = IsRaidMode() and (selectedRaidCat == i) or (selectedLvCat == i)
            if not sel then
                local c = UI.P.rowHover
                self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
            end
        end)
        cb:SetScript("OnLeave", function(self)
            local sel = IsRaidMode() and (selectedRaidCat == i) or (selectedLvCat == i)
            if not sel then
                local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                self.bg:SetColorTexture(z[1], z[2], z[3], z[4] * 0.45)
            end
        end)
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
                    if (m.slot and m.slot > 20) or (m.id and G.supplyByID and G.supplyByID[m.id]) then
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
    ui.headSubBtn:SetScript("OnClick", function() G.SelectTab("cart", false) end)

    ui.resetFilterBtn = UI.MakeButton(head, 68, 24, "清空筛选", "subtle")
    ui.resetFilterBtn:SetPoint("RIGHT", ui.headSubBtn, "LEFT", -6, 0)
    ui.resetFilterBtn.label:SetFontObject(UI.Font(11))
    ui.resetFilterBtn:SetScript("OnClick", function()
        selectedRaidCat = -1
        selectedLvCat = 0
        scrollOffset = 0
        if ui.search then ui.search:SetText(""); ui.search:ClearFocus() end
        G.Toast("已清空补给分类与搜索筛选", "ok")
    end)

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
            b:SetScript("OnClick", function() PickAndApplyPack(packKey) end)
        end
        return b
    end

    ui.roleStr = MakeRoleBtn(nil, 10, 60, "力量近战", "str_melee")
    ui.roleAgi = MakeRoleBtn(ui.roleStr, 4, 60, "敏捷近战", "agi_melee")
    ui.roleRng = MakeRoleBtn(ui.roleAgi, 4, 60, "敏捷远程", "agi_ranged")

    ui.roleCaster = UI.AddChevron(MakeRoleBtn(ui.roleRng, 4, 84, "法系", nil))
    ui.roleCaster:SetScript("OnClick", function(self)
        local active = G.GetActiveRaidPackKey()
        local entries = { { isHeader = true, text = "— 选择法系元素专攻 —" } }
        for _, pk in ipairs(G.RAID_ROLE_PACKS or {}) do
            if pk.group == "caster" then
                local pkKey = pk.key
                entries[#entries + 1] = {
                    text = pk.name,
                    sub = pk.short,
                    checked = (active == pkKey),
                    onClick = function() PickAndApplyPack(pkKey) end,
                }
            end
        end
        UI.ShowDropdown(self, entries, 232, "TOPLEFT")
    end)

    ui.roleHeal = MakeRoleBtn(ui.roleCaster, 4, 44, "治疗", "healer")

    ui.roleTank = UI.AddChevron(MakeRoleBtn(ui.roleHeal, 4, 74, "坦克", nil))
    ui.roleTank:SetScript("OnClick", function(self)
        local active = G.GetActiveRaidPackKey()
        local entries = { { isHeader = true, text = "— 选择坦克定位 —" } }
        for _, pk in ipairs(G.RAID_ROLE_PACKS or {}) do
            if pk.group == "tank" then
                local pkKey = pk.key
                entries[#entries + 1] = {
                    text = pk.name,
                    sub = pk.short,
                    checked = (active == pkKey),
                    onClick = function() PickAndApplyPack(pkKey) end,
                }
            end
        end
        UI.ShowDropdown(self, entries, 224, "TOPLEFT")
    end)

    ui.roleCustom = UI.AddChevron(MakeRoleBtn(ui.roleTank, 4, 82, "自定义", nil))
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
                    onClick = function() PickAndApplyPack(ck) end,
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
    ui.packSyncBtn._tipBody = "将你在下方 7 大分类里当前勾选的全部补给固化保存到当前套餐（新增勾选的加入套餐，取消勾选的移出套餐）。"
    ui.packSyncBtn:SetScript("OnClick", function()
        local cnt, nm = G.SyncCheckedToActiveRaidPack()
        if (cnt or 0) > 0 then
            G.Toast(("已将当前勾选的 %d 项补给同步保存至【%s】套餐"):format(cnt, nm or ""), "ok")
        else
            G.Toast("当前未勾选任何补给，请先在下方分类勾选后再同步", "warn")
        end
        G.RefreshUI()
    end)

    ui.packApplyBtn = UI.MakeButton(pbNormal, 46, 22, "全选", "primary")
    ui.packApplyBtn:SetPoint("RIGHT", ui.packSyncBtn, "LEFT", -4, 0)
    ui.packApplyBtn.label:SetFontObject(UI.Font(11))
    ui.packApplyBtn._tipTitle = "一键勾选套餐全部物品"
    ui.packApplyBtn._tipBody = "按当前拍卖行比价结果勾选本套餐内的全部物品，并与下方 7 大分类及购物车实时联动。"
    ui.packApplyBtn:SetScript("OnClick", function()
        local n, saved, gCnt, meta = G.ApplyActiveRaidPack()
        local nm = (meta and meta.name) or "组合套餐"
        if (saved or 0) > 0 then
            G.Toast(("已全选【%s】套餐（%d 项 · %d 组比价省 %s）"):format(nm, n or 0, gCnt or 0, UI.Money(saved)), "ok")
        else
            G.Toast(("已全选【%s】套餐（%d 项）"):format(nm, n or 0), "ok")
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
    listHost:SetPoint("TOPLEFT", 1, -88)
    listHost:SetPoint("BOTTOMRIGHT", -1, 26)
    listHost:EnableMouseWheel(true)
    listHost:SetScript("OnMouseWheel", function(_, delta)
        scrollOffset = math.max(0, scrollOffset - delta * 2)
        M.Refresh()
    end)
    ui.listHost = listHost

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
        r.icon:SetPoint("LEFT", 12, 0)

        r.buyBtn = UI.MakeButton(r, 42, 24, "单买", "subtle")
        r.buyBtn:SetPoint("RIGHT", -10, 0)
        r.buyBtn.label:SetFontObject(UI.Font(11))

        -- Add to / Remove from Active Combo Pack button (Raid Mode only)
        r.packActBtn = UI.MakeButton(r, 48, 22, "+套餐", "subtle")
        r.packActBtn:SetPoint("RIGHT", r.buyBtn, "LEFT", -5, 0)
        r.packActBtn.label:SetFontObject(UI.Font(10))
        r.packActBtn:SetScript("OnClick", function()
            local e = r._entry
            if not e or not e.isRaidSupply then return end
            if selectedRaidCat == -1 then
                local pName = G.RemoveItemFromActiveRaidPack(e.id, true)
                G.Toast(("已将「%s」移出【%s】套餐并取消勾选"):format(e.item.name, pName or "组合套餐"), "ok")
            elseif e.inActivePack then
                local pName = G.RemoveItemFromActiveRaidPack(e.id, false)
                G.Toast(("已将「%s」移出【%s】套餐"):format(e.item.name, pName or "组合套餐"), "ok")
            else
                local pName, removed = G.AddItemToActiveRaidPack(e.id, true)
                if type(removed) == "table" and #removed > 0 then
                    G.Toast(("已将「%s」加入【%s】套餐（并自动取消互斥项：%s）"):format(
                        e.item.name, pName or "组合套餐", table.concat(removed, "、")), "ok")
                else
                    G.Toast(("已将「%s」加入【%s】套餐并勾选"):format(e.item.name, pName or "组合套餐"), "ok")
                end
            end
            G.RefreshUI()
        end)

        -- Swap mutually-exclusive choice-group option (shown on choice-group rows in Raid Mode)
        r.swapBtn = UI.MakeButton(r, 48, 22, "换方案", "default")
        r.swapBtn:SetPoint("RIGHT", r.packActBtn, "LEFT", -4, 0)
        r.swapBtn.label:SetFontObject(UI.Font(10))
        r.swapBtn._tipTitle = "切换互斥组合方案"
        r.swapBtn._tipBody = "默认按拍卖行扫描物价自动选最省组合；点击这里可自由手动指定组合（如改选灰熊+强效敏捷、坚韧+强防、夜枭药剂等），也可随时切回「自动选最省」。"
        r.swapBtn:SetScript("OnClick", function(self)
            local e = r._entry
            if e and e.choiceGroup then
                ShowChoiceGroupDropdown(self, e.choiceGroup)
            end
        end)
        r.swapBtn:Hide()

        r.check = UI.MakeCheck(r, 18, function(_, checked)
            local e = r._entry
            if not e then return end
            if e.isRaidSupply then
                local removed = G.SetRaidItemChecked(e.id, checked)
                if checked and type(removed) == "table" and #removed > 0 then
                    G.Toast(("「%s」与「%s」属性互斥，已自动取消冲突项"):format(e.item.name, table.concat(removed, "、")), "warn")
                end
            elseif e.item then
                G.SetItemInCart(e.item, 20 + (e.catIndex or 1), checked)
            end
            G.RefreshUI()
        end)
        r.check:SetPoint("RIGHT", r.packActBtn, "LEFT", -58, 0)

        -- Tactile Quantity Stepper (Raid Mode only)
        r.qtyPlus = UI.MakeButton(r, 20, 22, "+", "subtle")
        r.qtyPlus:SetPoint("RIGHT", r.check, "LEFT", -6, 0)
        r.qtyPlus.label:SetFontObject(UI.Font(12))
        r.qtyPlus:SetScript("OnClick", function()
            if r._entry and r._entry.isRaidSupply then
                G.StepRaidItemQty(r._entry.id, 1)
                G.RefreshUI()
            end
        end)

        r.qtyVal = UI.MakeLabel(r, 12, 0.98, 0.98, 1.0, 0.98)
        r.qtyVal:SetPoint("RIGHT", r.qtyPlus, "LEFT", -2, 0)
        r.qtyVal:SetWidth(26)
        r.qtyVal:SetJustifyH("CENTER")

        r.qtyMinus = UI.MakeButton(r, 20, 22, "-", "subtle")
        r.qtyMinus:SetPoint("RIGHT", r.qtyVal, "LEFT", -2, 0)
        r.qtyMinus.label:SetFontObject(UI.Font(12))
        r.qtyMinus:SetScript("OnClick", function()
            if r._entry and r._entry.isRaidSupply then
                G.StepRaidItemQty(r._entry.id, -1)
                G.RefreshUI()
            end
        end)

        r.price = UI.MakeLabel(r, 12, 1, 0.84, 0.36, 0.96)
        r.price:SetPoint("RIGHT", r.qtyMinus, "LEFT", -8, 7)
        r.price:SetWidth(72)
        r.price:SetJustifyH("RIGHT")

        r.inv = UI.MakeLabel(r, 10, 0.65, 0.74, 0.86, 0.88)
        r.inv:SetPoint("RIGHT", r.qtyMinus, "LEFT", -8, -8)
        r.inv:SetWidth(72)
        r.inv:SetJustifyH("RIGHT")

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
            if self._entry then G.ShowSupplyTooltip(self, self._entry) end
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
                ChatEdit_InsertLink(e.item.link)
                return
            end
            if btn == "RightButton" then
                G.SearchSingleItem(e.item, e.isRaidSupply and math.max(1, e.needQty > 0 and e.needQty or e.targetQty) or nil)
            elseif e.isRaidSupply then
                local nextOn = not e.checked
                local removed = G.SetRaidItemChecked(e.id, nextOn)
                if nextOn and type(removed) == "table" and #removed > 0 then
                    G.Toast(("「%s」与「%s」属性互斥，已自动取消冲突项"):format(e.item.name, table.concat(removed, "、")), "warn")
                end
                G.RefreshUI()
            elseif e.item then
                G.SetItemInCart(e.item, 20 + (e.catIndex or 1), not G.IsItemInCart(e.item))
                G.RefreshUI()
            end
        end)
        r.buyBtn:SetScript("OnClick", function()
            local e = r._entry
            if not e or not e.item then return end
            G.SearchSingleItem(e.item, e.isRaidSupply and math.max(1, e.needQty > 0 and e.needQty or e.targetQty) or nil)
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
    local raid = IsRaidMode()
    local ar, ag, ab = UI.Accent()

    ui.btnModeRaid:SetKind(raid and "primary" or "subtle")
    ui.btnModeLevel:SetKind((not raid) and "primary" or "subtle")
    ui.raidBar:SetShown(raid)
    ui.levelBar:SetShown(not raid)

    local query = ui.search:GetText() or ""

    if raid then
        local spec = G.GetActivePrepSpec()
        local pack = G.prepActivePack or G.RefreshActiveRaidPackState()
        local pMeta = pack and pack.meta
        local pKey = (pack and pack.key) or ""
        local showPackBar = (selectedRaidCat == -1)

        ui.specBtn.label:SetText(spec and spec.name or "选择专精")
        ui.swDeduct:SetChecked(db.prepDeductOwned, false)
        ui.swBank:SetChecked(db.prepIncludeBank, false)
        if ui.swOpt then ui.swOpt:SetChecked(db.prepShowOptional, false) end
        if ui.swP2 then ui.swP2:SetChecked(db.prepIncludeP2, false) end
        ui.resetFilterBtn:SetKind((selectedRaidCat ~= -1 or query ~= "") and "default" or "subtle")

        -- Left Navigation Geometry for Raid Mode: ★ 组合套餐 on top + moved-down overview + 7 categories
        ui.packBtn:Show()
        ui.packRule:Show()
        ui.ovBtn:ClearAllPoints()
        ui.ovBtn:SetPoint("TOPLEFT", 1, -85)
        ui.ovBtn:SetPoint("TOPRIGHT", -1, -85)
        ui.ovBtn:SetHeight(28)
        ui.catRule:ClearAllPoints()
        ui.catRule:SetPoint("TOPLEFT", 1, -115)
        ui.catRule:SetPoint("TOPRIGHT", -1, -115)

        ui.packBtn.title:SetText("★ 组合套餐")
        local modMark = (pack and pack.isModified) and "*" or ""
        ui.packBtn.right:SetText((pMeta and (pMeta.short .. modMark)) or "选择角色")
        ui.packBtn.sub:SetText(pack and ("已勾 %d/%d 项 · 预估 %s"):format(pack.checkedCount or 0, pack.totalCount or 0, UI.Money(pack.estCost or 0)) or "按角色一键配齐，支持自由增删")
        if selectedRaidCat == -1 then
            ui.packBtn.bg:SetColorTexture(UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3], 0.16)
            ui.packBtn.bar:SetColorTexture(UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3], 0.98)
            ui.packBtn.bar:Show()
        else
            ui.packBtn.bg:SetColorTexture(UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3], 0.06)
            ui.packBtn.bar:Hide()
        end

        local st = G.prepRaidStats or { checked = 0, needItems = 0, estCost = 0, hiddenOptional = 0, hiddenP2 = 0 }
        ui.ovBtn.title:SetText(db.prepShowOptional and "全部推荐 (含选配)" or "精简核心推荐")
        ui.ovBtn.badge:SetText(("已选 |c%s%d|r"):format(UI.AccentHex(0.24), st.checked))
        if selectedRaidCat == 0 then
            ui.ovBtn.bg:SetColorTexture(ar, ag, ab, 0.16)
            ui.ovBtn.bar:SetColorTexture(ar, ag, ab, 0.96)
            ui.ovBtn.bar:Show()
        else
            ui.ovBtn.bg:SetColorTexture(0, 0, 0, 0)
            ui.ovBtn.bar:Hide()
        end

        for i = 1, 7 do
            local cb = ui.catBtns[i]
            local cDef = G.RAID_SUPPLY_CATS and G.RAID_SUPPLY_CATS[i]
            if cDef then
                cb:ClearAllPoints()
                cb:SetPoint("TOPLEFT", 1, -118 - (i - 1) * 43)
                cb:SetPoint("TOPRIGHT", -1, -118 - (i - 1) * 43)
                cb:SetHeight(41)
                local list = G.prepRaidLists and G.prepRaidLists[i] or {}
                local chk, subCost = 0, 0
                for _, e in ipairs(list) do
                    if e.checked then chk = chk + 1; subCost = subCost + (e.subtotal or 0) end
                end
                local isSel = (selectedRaidCat == i)
                if isSel then
                    cb.bg:SetColorTexture(ar, ag, ab, 0.18)
                    cb.bar:SetColorTexture(ar, ag, ab, 0.96)
                    cb.bar:Show()
                else
                    local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                    cb.bg:SetColorTexture(z[1], z[2], z[3], z[4] * 0.45)
                    cb.bar:Hide()
                end
                cb.title:SetText(cDef.name)
                cb.right:SetText(chk > 0 and ("|c%s选 %d|r"):format(UI.HEX.up, chk) or ("|c%s%d 项|r"):format(UI.HEX.dim, #list))
                cb.sub:SetText(subCost > 0 and ("预估 " .. UI.Money(subCost)) or cDef.hint)
                cb:Show()
            else
                cb:Hide()
            end
        end

        -- Right Panel Pack Bar + ListHost positioning
        ui.packBar:SetShown(showPackBar)
        ui.packBarRule:SetShown(showPackBar)
        ui.listHost:ClearAllPoints()
        ui.listHost:SetPoint("TOPLEFT", 1, showPackBar and -88 or -53)
        ui.listHost:SetPoint("BOTTOMRIGHT", -1, 26)

        if showPackBar then
            ui.pbNormal:SetShown(not creatingPack)
            ui.pbCreate:SetShown(creatingPack)
            local pGrp = pMeta and pMeta.group or ""
            ui.roleStr:SetKind(pKey == "str_melee" and "primary" or "subtle")
            ui.roleAgi:SetKind(pKey == "agi_melee" and "primary" or "subtle")
            ui.roleRng:SetKind(pKey == "agi_ranged" and "primary" or "subtle")
            ui.roleCaster:SetKind(pGrp == "caster" and "primary" or "default")
            ui.roleCaster.label:SetText(pGrp == "caster" and (pMeta.short or "法系") or "法系")
            ui.roleHeal:SetKind(pKey == "healer" and "primary" or "subtle")
            ui.roleTank:SetKind(pGrp == "tank" and "primary" or "default")
            ui.roleTank.label:SetText(pGrp == "tank" and (pMeta.short or "坦克") or "坦克")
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

        local items = FilterRaidEntries(query)
        local cDef = selectedRaidCat > 0 and G.RAID_SUPPLY_CATS and G.RAID_SUPPLY_CATS[selectedRaidCat]
        if selectedRaidCat == -1 then
            local pTitle = (pMeta and pMeta.name) or "组合套餐"
            local customSuffix = (pack and pack.isCustom) and " [自定义]" or ((pack and pack.isModified) and " [已自定义]" or "")
            ui.mainTitle:SetText("★ 组合套餐 · " .. pTitle .. customSuffix)
            local saveHint = (pack and (pack.savedCopper or 0) > 0) and (" · 自动比价单轮省 " .. UI.Money(pack.savedCopper)) or ""
            ui.mainSub:SetText(("套餐共 %d 项 · 已联动勾选 %d 项 · 全服总勾选 %d 项 · 预估 %s%s"):format(
                #items, pack and pack.checkedCount or 0, st.checked, UI.Money(st.estCost), saveHint))
        else
            ui.mainTitle:SetText(cDef and cDef.name or ("打本补给 · " .. (spec and spec.name or "")))
            local optNote = ""
            if selectedRaidCat == 0 and not db.prepShowOptional and (st.hiddenOptional or 0) > 0 then
                optNote = (" · 已折叠 %d 项按需选配"):format(st.hiddenOptional)
            end
            ui.mainSub:SetText(("共 %d 项 · 已勾选 %d 项 · 仍需补买 %d 项 · 预估 %s%s"):format(
                #items, st.checked, st.needItems, UI.Money(st.estCost), optNote))
        end

        local visRows = VisibleRowCount()
        local maxOff = math.max(0, #items - visRows)
        scrollOffset = math.max(0, math.min(maxOff, scrollOffset))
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
                local tierColor
                if e.tier == 1 then
                    tierColor = UI.HEX.gold
                elseif e.choiceKind == "alt" then
                    tierColor = UI.HEX.dim
                elseif e.def and e.def.noEng then
                    tierColor = UI.HEX.up
                elseif e.def and e.def.eng then
                    tierColor = (st.isEngineer and UI.AccentHex(0.24)) or UI.HEX.warn
                elseif e.tier == 2 then
                    tierColor = UI.AccentHex(0.24)
                else
                    tierColor = UI.HEX.dim
                end
                local choiceBadge = ""
                if e.choiceTag and e.choiceTag ~= "" then
                    local chHex = (e.choiceGroup and e.choiceGroup.isManual and e.choiceKind == "win") and UI.AccentHex(0.24)
                        or ((e.choiceKind == "win") and UI.HEX.up or UI.HEX.dim)
                    choiceBadge = (" |c%s[%s]|r"):format(chHex, e.choiceTag)
                end
                local p2Tag = e.isP2 and (" |c%s[P2+未开]|r"):format(UI.HEX.warn) or ""
                local bopTag = (e.def and e.def.bop) and (" |c%s[拾绑自备]|r"):format(UI.HEX.warn) or ""
                r.line1:SetText(("%s  |c%s[%s]|r%s%s%s"):format(
                    UI.ColoredItemName(e.item), tierColor, e.fitLabel or "", choiceBadge, p2Tag, bopTag))
                local invStr = ("背包 %d%s"):format(e.bagCount or 0, (e.bankCount or 0) > 0 and (" · 银 " .. e.bankCount) or "")
                r.line2:SetText((e.desc ~= "" and (e.desc .. "  ·  ") or "") .. invStr)

                r.packActBtn:Show()
                if selectedRaidCat == -1 then
                    r.packActBtn.label:SetText("移出")
                    r.packActBtn:SetKind("subtle")
                elseif e.inActivePack then
                    r.packActBtn.label:SetText("已入套")
                    r.packActBtn:SetKind("up")
                else
                    r.packActBtn.label:SetText("+套餐")
                    r.packActBtn:SetKind("subtle")
                end
                if e.choiceGroup then
                    r.swapBtn:Show()
                    r.swapBtn:SetKind(e.choiceGroup.isManual and "primary" or "default")
                    r.swapBtn.label:SetText(e.choiceGroup.isManual and "已自选" or "换方案")
                else
                    r.swapBtn:Hide()
                end
                r.check:ClearAllPoints()
                r.check:SetPoint("RIGHT", r.packActBtn, "LEFT", -58, 0)
                r.qtyMinus:Show()
                r.qtyVal:Show()
                r.qtyPlus:Show()
                r.qtyVal:SetText(tostring(e.targetQty or 1))
                r.price:ClearAllPoints()
                r.price:SetPoint("RIGHT", r.qtyMinus, "LEFT", -8, 7)
                r.inv:ClearAllPoints()
                r.inv:SetPoint("RIGHT", r.qtyMinus, "LEFT", -8, -8)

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
                    r.price:SetText(e.hasPrice and UI.Money(e.subtotal) or ("|c%s暂无行情|r"):format(UI.HEX.dim))
                    r.inv:SetText(("需买 |c%s×%d|r"):format(UI.HEX.gold, e.needQty))
                    r.buyBtn:SetEnabled(true)
                    r.buyBtn.label:SetText("单买")
                end

                r.check:SetChecked(e.checked)
                r:Show()
            else
                r:Hide()
            end
        end

        ui.footLeft:SetText(#items > 0 and ("第 %d-%d / %d 项"):format(scrollOffset + 1, math.min(#items, scrollOffset + visRows), #items) or "0 项")
        ui.footRight:SetText(selectedRaidCat == -1
            and "排序已固定 · 互斥行可点「换方案」自选组合 · 去左侧分类点「+套餐」自由加物"
            or "排序已固定 · 点「换方案」可切换互斥组合 · 点「+套餐」可加入当前组合套餐")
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
        ui.listHost:ClearAllPoints()
        ui.listHost:SetPoint("TOPLEFT", 1, -53)
        ui.listHost:SetPoint("BOTTOMRIGHT", -1, 26)

        local prof = G.GetActiveProfile and G.GetActiveProfile()
        local lv = G.GetTargetLevel and G.GetTargetLevel() or (UnitLevel("player") or 60)
        ui.profBtn.label:SetText(prof and prof.name or "流派")
        ui.resetFilterBtn:SetKind((selectedLvCat > 0 or query ~= "") and "default" or "subtle")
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

        for i = 1, 7 do
            local cb = ui.catBtns[i]
            local cDef = G.supplyCategories and G.supplyCategories[i]
            if cDef then
                cb:ClearAllPoints()
                cb:SetPoint("TOPLEFT", 1, -82 - (i - 1) * 48)
                cb:SetPoint("TOPRIGHT", -1, -82 - (i - 1) * 48)
                cb:SetHeight(46)
                local best = G.supplyChosen and G.supplyChosen[i]
                local isSel = (selectedLvCat == i)
                if isSel then
                    cb.bg:SetColorTexture(ar, ag, ab, 0.18)
                    cb.bar:SetColorTexture(ar, ag, ab, 0.96)
                    cb.bar:Show()
                else
                    local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                    cb.bg:SetColorTexture(z[1], z[2], z[3], z[4] * 0.45)
                    cb.bar:Hide()
                end
                cb.title:SetText(cDef.short)
                cb.right:SetText(best and best.hasPrice and UI.Money(best.price) or ("|c%s—|r"):format(UI.HEX.dim))
                cb.sub:SetText(best and best.item and best.item.name or "当前等级无推荐")
                cb:Show()
            else
                cb:Hide()
            end
        end

        local items = G.GetFilteredSupplies and G.GetFilteredSupplies(selectedLvCat, query) or {}
        local cDef = selectedLvCat > 0 and G.supplyCategories and G.supplyCategories[selectedLvCat]
        ui.mainTitle:SetText(cDef and cDef.name or ("升级经验料理与强化 · Lv " .. tostring(lv)))
        ui.mainSub:SetText(("%d 项可用 · %s"):format(#items, cDef and cDef.slotHint or "+5% 经验烹饪、护甲片、磨刀石与配件"))

        local visRows = VisibleRowCount()
        local maxOff = math.max(0, #items - visRows)
        scrollOffset = math.max(0, math.min(maxOff, scrollOffset))
        ui.emptyLabel:SetShown(#items == 0)

        for i = 1, MAX_ROWS do
            local r = ui.rows[i]
            local e = (i <= visRows) and items[scrollOffset + i] or nil
            if e then
                local inCart = G.IsItemInCart(e.item)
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
                r.line1:SetText(("%s  |c%s[%s]|r"):format(UI.ColoredItemName(e.item), UI.AccentHex(0.24), e.fitLabel or "适用"))
                r.line2:SetText(("%s  ·  需求 Lv %d · 背包 %d"):format(e.desc or "", e.reqLevel or 1, e.bagCount or 0))

                r.packActBtn:Hide()
                r.swapBtn:Hide()
                r.check:ClearAllPoints()
                r.check:SetPoint("RIGHT", r.buyBtn, "LEFT", -8, 0)
                r.qtyMinus:Hide()
                r.qtyVal:Hide()
                r.qtyPlus:Hide()
                r.price:ClearAllPoints()
                r.price:SetPoint("RIGHT", r.check, "LEFT", -10, 7)
                r.inv:ClearAllPoints()
                r.inv:SetPoint("RIGHT", r.check, "LEFT", -10, -8)
                r.price:SetText(e.hasPrice and UI.Money(e.price) or ("|c%s暂无行情|r"):format(UI.HEX.dim))
                r.inv:SetText(("在售 %d"):format(e.item.qty or 0))
                r.buyBtn:SetEnabled(true)
                r.buyBtn.label:SetText("单买")
                r.check:SetChecked(inCart)
                r:Show()
            else
                r:Hide()
            end
        end

        ui.footLeft:SetText(#items > 0 and ("第 %d-%d / %d 项"):format(scrollOffset + 1, math.min(#items, scrollOffset + visRows), #items) or "0 项")
        ui.footRight:SetText("左键勾选加入清单 · 右键直接搜索单买")
    end
end
