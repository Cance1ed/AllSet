local _, G = ...

-------------------------------------------------------------------------------
-- AllSet · Tab 4: 购物清单 (Full-Page Unified Shopping Workbench)
--   * Top glass strip: Live counts + 扣减背包 / 含银行·邮 switches + 清空全部
--   * Left glass card (286px):
--       - Upper section: All checked Enchants, Supplies & Gear with × remove
--       - Lower section: Inline Enchanter Trade-Chat LFW Copy Box (Ctrl+C ready)
--   * Right glass card:
--       - Auto-merged & deduplicated raw materials + consumables + BoE gear
--       - Shows exact inline usage breakdown ("用途：胸部(+15) · 披风(+3)")
--       - Flags BoP materials clearly & deducts bag/bank stock automatically
-------------------------------------------------------------------------------

local UI = G.UI
local M = {}
G.Tabs = G.Tabs or {}
G.Tabs.cart = M

local ROW_H = 48
local MAX_ROWS = 14
local SRC_ROW_H = 26
local MAX_SRC_ROWS = 12
local LEFT_W = 286

local mainScroll = 0
local srcScroll = 0
local ui = {}

local function KindTag(kind)
    if kind == "reagent" then return ("|c%s[附魔材料]|r"):format(UI.AccentHex(0.24))
    elseif kind == "ench_item" then return ("|c%s[附魔成品]|r"):format(UI.HEX.up)
    elseif kind == "raid" then return ("|c%s[团本补给]|r"):format(UI.HEX.gold)
    elseif kind == "supply" then return ("|c%s[升级强化]|r"):format(UI.HEX.mid)
    elseif kind == "wardrobe" then return "|cff69d9ff[幻化]|r"
    elseif kind == "gear" then return "|cffc68aff[拍卖装备]|r"
    end
    return ""
end

local function FormatSourcesLine(row)
    if not row or not row.sources or #row.sources == 0 then return "" end
    local parts = {}
    for i = 1, math.min(3, #row.sources) do
        local s = row.sources[i]
        if row.kind == "reagent" then
            parts[#parts + 1] = ("%s(×%d)"):format(s.label, s.qty or 1)
        else
            parts[#parts + 1] = s.label
        end
    end
    if #row.sources > 3 then
        parts[#parts + 1] = ("等%d处"):format(#row.sources)
    end
    return "用途：" .. table.concat(parts, " · ")
end

local function VisibleMainRows()
    local h = (ui.listHost and ui.listHost:GetHeight()) or 380
    return math.max(1, math.min(MAX_ROWS, math.floor(h / ROW_H)))
end

local function VisibleSrcRows()
    local h = (ui.srcHost and ui.srcHost:GetHeight()) or 210
    return math.max(1, math.min(MAX_SRC_ROWS, math.floor(h / SRC_ROW_H)))
end

local function BuildSelectedSourceItems()
    local out = {}
    -- 1. Checked Enchants
    for _, slotRow in ipairs(G.prepEnchantSlots or {}) do
        local choice = slotRow.cartCandidate
        if choice then
            local qty = G.GetPlanSlotQty(slotRow.key, choice.spell)
            local need = G.GetEnchantNeedQty(slotRow, choice.ench, qty)
            local suffix = qty > 1 and (" ×" .. qty) or ""
            if need < qty then
                suffix = suffix .. (need == 0 and " · 已满足" or (" · 待附 %d"):format(need))
            end
            out[#out + 1] = {
                kind = "enchant",
                key = slotRow.key,
                tag = "[附魔]",
                tagHex = UI.AccentHex(0.24),
                label = slotRow.slotShort .. " · " .. choice.name .. suffix,
                onRemove = function()
                    G.SetEnchantChecked(slotRow.key, false)
                    G.RefreshUI()
                end,
            }
        end
    end
    -- 2. Checked Raid Consumables
    local db = G.EnsurePrepDB()
    local raidTmp = {}
    for id, on in pairs(db.prepRaidChecked or {}) do
        if on then
            local e = G.prepRaidByID and G.prepRaidByID[id]
            local m = G.GetPrepItemMeta(id)
            local qty = (e and e.targetQty) or tonumber(db.prepRaidQty[id]) or 5
            raidTmp[#raidTmp + 1] = {
                id = id,
                name = m and m.name or ("#" .. tostring(id)),
                qty = qty,
            }
        end
    end
    table.sort(raidTmp, function(a, b) return a.name < b.name end)
    for _, r in ipairs(raidTmp) do
        local rid = r.id
        out[#out + 1] = {
            kind = "raid",
            tag = "[补给]",
            tagHex = UI.HEX.gold,
            label = ("%s ×%d"):format(r.name, r.qty),
            onRemove = function()
                G.SetRaidItemChecked(rid, false)
                G.RefreshUI()
            end,
        }
    end
    -- 3. Gear & Leveling Cart
    local cartTmp = {}
    for name, meta in pairs(db.cart or {}) do
        cartTmp[#cartTmp + 1] = { name = name, meta = meta }
    end
    table.sort(cartTmp, function(a, b) return a.name < b.name end)
    for _, c in ipairs(cartTmp) do
        local cKey = c.name
        local isSup = G.IsSupplyCartEntry(c.meta)
        local isMog = (c.meta.kind == "wardrobe")
        out[#out + 1] = {
            kind = c.meta.tradeEnchant and "reagent" or isMog and "wardrobe" or (isSup and "supply" or "gear"),
            tag = c.meta.tradeEnchant and "[交易附魔]" or isMog and "[幻化]" or (isSup and "[强化]" or "[装备]"),
            tagHex = isMog and "ff69d9ff" or (isSup and UI.HEX.mid or "ffc68aff"),
            label = (c.meta.name or c.name) .. ((c.meta.qty or 1) > 1 and (" ×" .. c.meta.qty) or "")
                .. (c.meta.kind == "gear" and c.meta.slot and (" · " .. (G.shortSlots[c.meta.slot] or "")) or ""),
            onRemove = function()
                if AllSetDB and AllSetDB.cart then
                    AllSetDB.cart[cKey] = nil
                end
                G.RefreshUI()
            end,
        }
    end
    return out
end

function M.Build(page)
    ---------------------------------------------------------------------------
    -- Top 36px Glass Summary & Inventory Strip
    ---------------------------------------------------------------------------
    local bar = UI.MakeGlassCard(page)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight(36)
    ui.bar = bar

    ui.topSummary = UI.MakeLabel(bar, 12, 0.92, 0.96, 1.0, 0.96)
    ui.topSummary:SetPoint("LEFT", 12, 0)
    ui.topSummary:SetJustifyH("LEFT")

    ui.clearAllBtn = UI.MakeButton(bar, 76, 24, "清空全部", "danger")
    ui.clearAllBtn:SetPoint("RIGHT", -8, 0)
    ui.clearAllBtn.label:SetFontObject(UI.Font(11))
    ui.clearAllBtn:SetScript("OnClick", function()
        G.ClearAllUnifiedSelections()
        mainScroll, srcScroll = 0, 0
    end)

    ui.swBank = UI.MakeSwitch(bar, function(on)
        G.EnsurePrepDB().prepIncludeBank = on
        G.RefreshPrepData()
        G.RefreshUI()
    end)
    ui.swBank:SetPoint("RIGHT", ui.clearAllBtn, "LEFT", -12, 0)
    local lblBank = UI.MakeLabel(bar, 11, 0.78, 0.85, 0.94, 0.90)
    lblBank:SetPoint("RIGHT", ui.swBank, "LEFT", -6, 0)
    lblBank:SetText("含银行/邮")

    ui.swDeduct = UI.MakeSwitch(bar, function(on)
        G.EnsurePrepDB().prepDeductOwned = on
        G.RefreshPrepData()
        G.RefreshUI()
    end)
    ui.swDeduct:SetPoint("RIGHT", lblBank, "LEFT", -14, 0)
    local lblDed = UI.MakeLabel(bar, 11, 0.78, 0.85, 0.94, 0.90)
    lblDed:SetPoint("RIGHT", ui.swDeduct, "LEFT", -6, 0)
    lblDed:SetText("扣减背包")

    ui.topSummary:SetPoint("RIGHT", lblDed, "LEFT", -10, 0)

    ---------------------------------------------------------------------------
    -- Left Glass Card (286px): Selected Sources (Top) + Enchanter LFW (Bottom)
    ---------------------------------------------------------------------------
    local leftCard = UI.MakeGlassCard(page)
    leftCard:SetPoint("TOPLEFT", 0, -44)
    leftCard:SetPoint("BOTTOMLEFT", 0, 0)
    leftCard:SetWidth(LEFT_W)
    ui.leftCard = leftCard

    local srcTitle = UI.MakeSectionTitle(leftCard, 12, -11, "已勾选附魔与项目")
    ui.srcCount = UI.MakeLabel(leftCard, 11, 0.64, 0.72, 0.84, 0.90)
    ui.srcCount:SetPoint("TOPRIGHT", -12, -12)

    local srcRule = UI.MakeGlowRule(leftCard, 160, 0.66)
    srcRule:SetPoint("TOPLEFT", 1, -34)
    srcRule:SetPoint("TOPRIGHT", -1, -34)

    -- Lower 152px reserved for inline Enchanter LFW Trade-Chat Box
    local lfwHost = CreateFrame("Frame", nil, leftCard)
    lfwHost:SetPoint("BOTTOMLEFT", 1, 1)
    lfwHost:SetPoint("BOTTOMRIGHT", -1, 1)
    lfwHost:SetHeight(154)
    local lfwBg = UI.Crisp(lfwHost:CreateTexture(nil, "BACKGROUND"))
    lfwBg:SetAllPoints()
    UI.RegisterSurface(lfwHost, "bar", { bgTex = lfwBg, alpha = 0.50 })

    local lfwRule = UI.MakeGlowRule(lfwHost, 160, 0.75)
    lfwRule:SetPoint("TOPLEFT", 0, 0)
    lfwRule:SetPoint("TOPRIGHT", 0, 0)

    UI.MakeSectionTitle(lfwHost, 12, -10, "附魔师代工喊话", UI.COLORS.gold)

    local copyBtn = UI.MakeButton(lfwHost, 72, 22, "全选复制", "gold")
    copyBtn:SetPoint("TOPRIGHT", -10, -8)
    copyBtn.label:SetFontObject(UI.Font(11))
    copyBtn:SetScript("OnClick", function()
        if ui.lfwBox then
            ui.lfwBox:SetFocus()
            ui.lfwBox:HighlightText()
            G.Toast("已全选代工喊话，按 Ctrl+C 复制发送至交易/公会频道", "ok")
        end
    end)
    ui.copyBtn = copyBtn

    local editFrame = CreateFrame("Frame", nil, lfwHost)
    editFrame:SetPoint("TOPLEFT", 10, -34)
    editFrame:SetPoint("BOTTOMRIGHT", -10, 24)
    local efBg = UI.Crisp(editFrame:CreateTexture(nil, "BACKGROUND"))
    efBg:SetAllPoints()
    UI.AddBorder(editFrame, UI.P.line[1], UI.P.line[2], UI.P.line[3], 0.30)
    UI.RegisterSurface(editFrame, "input", { bgTex = efBg })

    local lfwBox = CreateFrame("EditBox", nil, editFrame)
    lfwBox:SetPoint("TOPLEFT", 6, -6)
    lfwBox:SetPoint("BOTTOMRIGHT", -6, 6)
    lfwBox:SetMultiLine(true)
    lfwBox:SetAutoFocus(false)
    lfwBox:SetFontObject(UI.Font(11))
    lfwBox:SetTextColor(0.95, 0.97, 1.0, 0.94)
    lfwBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    lfwBox:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    ui.lfwBox = lfwBox

    local lfwHint = UI.MakeLabel(lfwHost, 10, 0.56, 0.64, 0.74, 0.85)
    lfwHint:SetPoint("BOTTOMLEFT", 12, 7)
    lfwHint:SetText("买齐材料后点击「全选复制」→ Ctrl+C 找附魔师代工")

    -- Upper scrollable selected sources list
    local srcHost = CreateFrame("Frame", nil, leftCard)
    srcHost:SetPoint("TOPLEFT", 1, -36)
    srcHost:SetPoint("BOTTOMRIGHT", lfwHost, "TOPRIGHT", 0, 4)
    ui.drawSources = UI.MakeRowPager(srcHost)
    ui.srcHost = srcHost

    ui.srcEmpty = UI.MakeLabel(srcHost, 11, 0.58, 0.66, 0.76, 0.82)
    ui.srcEmpty:SetPoint("CENTER", 0, 0)
    ui.srcEmpty:SetJustifyH("CENTER")
    ui.srcEmpty:SetText("尚未勾选任何项目\n\n前往「附魔体检」或「打本补给」勾选")
    ui.srcEmpty:Hide()

    ui.srcRows = {}
    for i = 1, MAX_SRC_ROWS do
        local sr = CreateFrame("Frame", nil, srcHost)
        sr:SetHeight(SRC_ROW_H)
        sr.bg = UI.Crisp(sr:CreateTexture(nil, "BACKGROUND"))
        sr.bg:SetAllPoints()

        sr.del = UI.MakeButton(sr, 20, 20, "×", "subtle")
        sr.del:SetPoint("RIGHT", -6, 0)
        sr.del.label:SetFontObject(UI.Font(12))
        sr.del:SetScript("OnClick", function()
            if sr._onRemove then sr._onRemove() end
        end)

        sr.txt = UI.MakeLabel(sr, 11, 0.90, 0.94, 0.98, 0.94)
        sr.txt:SetPoint("LEFT", 10, 0)
        sr.txt:SetPoint("RIGHT", sr.del, "LEFT", -6, 0)
        sr.txt:SetJustifyH("LEFT")
        sr.txt:SetWordWrap(false)
        sr:Hide()
        ui.srcRows[i] = sr
    end

    ---------------------------------------------------------------------------
    -- Right Glass Card: Merged Raw Materials & Shopping Workbench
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
    ui.mainTitle:SetText("自动合并采购清单（原材料已去重汇总）")
    UI.RegisterTitle(ui.mainTitle, false)

    ui.mainSub = UI.MakeLabel(head, 11, 0.68, 0.76, 0.86, 0.88)
    ui.mainSub:SetPoint("TOPLEFT", ui.mainTitle, "BOTTOMLEFT", 0, -4)

    local hRule = UI.MakeGlowRule(rightCard, 240, 0.80)
    hRule:SetPoint("TOPLEFT", 1, -51)
    hRule:SetPoint("TOPRIGHT", -1, -51)

    local listHost = CreateFrame("Frame", nil, rightCard)
    listHost:SetPoint("TOPLEFT", 1, -53)
    listHost:SetPoint("BOTTOMRIGHT", -1, 26)
    ui.drawRows = UI.MakeRowPager(listHost)
    ui.listHost = listHost

    ui.emptyLabel = UI.MakeLabel(listHost, 12, 0.66, 0.74, 0.84, 0.88)
    ui.emptyLabel:SetPoint("CENTER", 0, 10)
    ui.emptyLabel:SetJustifyH("CENTER")
    ui.emptyLabel:SetWordWrap(true)
    ui.emptyLabel:SetWidth(400)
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

        r.price = UI.MakeLabel(r, 12, 1, 0.84, 0.36, 0.96)
        r.price:SetPoint("RIGHT", r.buyBtn, "LEFT", -10, 7)
        r.price:SetWidth(76)
        r.price:SetJustifyH("RIGHT")

        r.unit = UI.MakeLabel(r, 10, 0.62, 0.70, 0.80, 0.85)
        r.unit:SetPoint("RIGHT", r.buyBtn, "LEFT", -10, -8)
        r.unit:SetWidth(76)
        r.unit:SetJustifyH("RIGHT")

        r.qtyTop = UI.MakeLabel(r, 12, 1.0, 0.88, 0.42, 0.96)
        r.qtyTop:SetPoint("RIGHT", r.price, "LEFT", -10, 7)
        r.qtyTop:SetWidth(86)
        r.qtyTop:SetJustifyH("RIGHT")

        r.qtyBot = UI.MakeLabel(r, 10, 0.62, 0.70, 0.80, 0.86)
        r.qtyBot:SetPoint("RIGHT", r.price, "LEFT", -10, -8)
        r.qtyBot:SetWidth(86)
        r.qtyBot:SetJustifyH("RIGHT")

        r.line1 = UI.MakeLabel(r, 12, 0.96, 0.98, 1.0, 0.96)
        r.line1:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -2)
        r.line1:SetPoint("RIGHT", r.qtyTop, "LEFT", -8, 0)
        r.line1:SetJustifyH("LEFT")
        r.line1:SetWordWrap(false)

        r.line2 = UI.MakeLabel(r, 11, 0.68, 0.76, 0.86, 0.88)
        r.line2:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
        r.line2:SetPoint("RIGHT", r.qtyBot, "LEFT", -8, 0)
        r.line2:SetJustifyH("LEFT")
        r.line2:SetWordWrap(false)

        r:SetScript("OnEnter", function(self)
            local c = UI.P.rowHover
            self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
            local ar, ag, ab = UI.Accent()
            self.bar:SetColorTexture(ar, ag, ab, 0.92)
            self.bar:Show()
            local d = self._row
            if d then
                G.HideAllTooltips()
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if d.link and d.kind == "gear" then
                    GameTooltip:SetHyperlink(d.link)
                elseif d.id then
                    GameTooltip:SetItemByID(d.id)
                else
                    GameTooltip:SetText(d.name or "", 1, 1, 1)
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddDoubleLine(
                    ("总需 ×%d  ·  背包 %d%s"):format(d.totalQty or 1, d.bagCount or 0, (d.bankCount or 0) > 0 and (" · 银 " .. d.bankCount) or ""),
                    d.bop and "|cffffb857拾绑自备|r" or (d.needQty > 0 and ((d.vendor and "商人购买 ×" or "需买 ×") .. d.needQty) or "|cff57e094库存充足|r"),
                    0.76, 0.84, 0.92, 1, 1, 1
                )
                if d.sources and #d.sources > 0 then
                    GameTooltip:AddLine("汇总来源：", 0.50, 0.78, 1.0)
                    for _, s in ipairs(d.sources) do
                        GameTooltip:AddLine(("  · %s ×%d"):format(s.label, s.qty or 1), 0.86, 0.90, 0.96)
                    end
                end
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self)
            local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
            self.bg:SetColorTexture(z[1], z[2], z[3], z[4])
            self.bar:Hide()
            G.HideAllTooltips()
        end)
        r:SetScript("OnClick", function(self, btn)
            local d = self._row
            if not d then return end
            if IsShiftKeyDown() and d.link and ChatEdit_InsertLink then
                ChatEdit_InsertLink(d.link)
                return
            end
            if btn == "RightButton" and not d.bop and not d.vendor and d.needQty > 0 then
                G.SearchSingleItem(d, (d.kind ~= "gear" or d.needQty > 1) and d.needQty or nil)
            end
        end)
        r.buyBtn:SetScript("OnClick", function()
            local d = r._row
            if d and not d.bop and not d.vendor and d.needQty > 0 then
                G.SearchSingleItem(d, ((d.kind ~= "gear" and d.kind ~= "wardrobe") or d.needQty > 1) and d.needQty or nil)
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
end

function M.Refresh()
    if not ui.bar then return end
    local db = G.EnsurePrepDB()
    local plan = G.GetUnifiedPlan()

    ui.swDeduct:SetChecked(db.prepDeductOwned, false)
    ui.swBank:SetChecked(db.prepIncludeBank, false)
    ui.clearAllBtn:SetEnabled(#plan.rows > 0 or plan.enchantCount > 0 or plan.raidCount > 0 or plan.gearCount > 0)

    local vendors = #(plan.vendors or {})
    local purchase = ("拍卖行 |c%s%d|r 项 · %s"):format(UI.HEX.gold, #plan.buyable, UI.ShoppingAmount(plan.buyable, plan.totalCost))
    if vendors > 0 then
        purchase = ("商人 |c%s%d|r 项"):format(UI.HEX.gold, vendors) .. (#plan.buyable > 0 and (" · " .. purchase) or "")
    end
    ui.topSummary:SetText(("已勾 |c%s%d|r 附魔 · |c%s%d|r 补给 · |c%s%d|r 装备   →   %s"):format(
        UI.AccentHex(0.24), plan.enchantCount,
        UI.HEX.gold, plan.supplyCount or plan.raidCount,
        UI.HEX.up, plan.gearCount, purchase))

    -- Left Card: Selected Sources
    local srcs = BuildSelectedSourceItems()
    ui.srcCount:SetText(("共 %d 项"):format(#srcs))
    ui.srcEmpty:SetShown(#srcs == 0)
    local visSrc = VisibleSrcRows()
    local maxSrcOff = math.max(0, #srcs - visSrc)
    ui.drawSources(srcScroll, maxSrcOff, function(offset)
        srcScroll = offset

        for i = 1, MAX_SRC_ROWS do
            local sr = ui.srcRows[i]
            local item = (i <= visSrc) and srcs[srcScroll + i] or nil
            if item then
                sr:ClearAllPoints()
                sr:SetPoint("TOPLEFT", 0, -(i - 1) * SRC_ROW_H)
                sr:SetPoint("TOPRIGHT", 0, -(i - 1) * SRC_ROW_H)
                local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                sr.bg:SetColorTexture(z[1], z[2], z[3], z[4] * 0.60)
                sr.txt:SetText(("|c%s%s|r %s"):format(item.tagHex, item.tag, item.label))
                sr._onRemove = item.onRemove
                sr:Show()
            else
                sr._onRemove = nil
                sr:Hide()
            end
        end
    end)

    -- Left Card Bottom: Inline Enchanter LFW Text
    local lfw = G.BuildEnchanterMacroText and G.BuildEnchanterMacroText() or nil
    if lfw then
        ui.lfwBox:SetText(lfw)
        ui.lfwBox:SetTextColor(0.96, 0.98, 1.0, 0.96)
        ui.copyBtn:SetEnabled(true)
    else
        ui.lfwBox:SetText("（勾选需要附魔师代工的附魔后，此处自动生成交易/公会喊话文本）")
        ui.lfwBox:SetTextColor(0.56, 0.64, 0.74, 0.75)
        ui.copyBtn:SetEnabled(false)
    end

    -- Right Card: Merged Shopping Rows
    local rows = plan.rows or {}
    ui.mainSub:SetText(("拍卖行 |c%s%d|r 项（%s） · |c%s库存已齐 %d|r · |c%s拾绑自备 %d|r · 商人 %d"):format(
        UI.HEX.gold, #plan.buyable, UI.ShoppingAmount(plan.buyable, plan.totalCost),
        UI.HEX.up, #(plan.satisfied or {}),
        UI.HEX.warn, #(plan.bop or {}), #(plan.vendors or {})))

    local visMain = VisibleMainRows()
    local maxMainOff = math.max(0, #rows - visMain)
    ui.drawRows(mainScroll, maxMainOff, function(offset)
        mainScroll = offset
        if #rows == 0 then
            ui.emptyLabel:SetText(#srcs > 0 and "当前所选项目无需从拍卖行采购。"
                or "购物清单为空。可在附魔、补给、配装或幻化页面勾选需要的物品。")
        end
        ui.emptyLabel:SetShown(#rows == 0)

        for i = 1, MAX_ROWS do
            local r = ui.rows[i]
            local d = (i <= visMain) and rows[mainScroll + i] or nil
            if d then
                r._row = d
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
                r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
                local z = (i % 2 == 0) and UI.P.zebra or UI.P.zebraAlt
                r.bg:SetColorTexture(z[1], z[2], z[3], z[4])

                r.icon:SetItem(d.id, d.link, d.icon, d.quality, d.bop or d.needQty <= 0)
                r.line1:SetText(("%s  %s"):format(UI.ColoredItemName(d), KindTag(d.kind)))
                r.line2:SetText(FormatSourcesLine(d))

                if d.vendor and d.needQty>0 then
                    r.qtyTop:SetText(("|c%s商人 ×%d|r"):format(UI.HEX.gold,d.needQty))
                    r.qtyBot:SetText(("补至 %d · 已有 %d"):format(d.totalQty,d.effOwned))
                    r.price:SetText("—")
                    r.unit:SetText("")
                    r.buyBtn:SetEnabled(false)
                    r.buyBtn.label:SetText("商人")
                elseif d.bop then
                    r.qtyTop:SetText(("|c%s拾绑自备 ×%d|r"):format(UI.HEX.warn, d.totalQty or 1))
                    r.qtyBot:SetText(("已有 %d（不搜AH）"):format(d.effOwned or 0))
                    r.price:SetText(("|c%s—|r"):format(UI.HEX.dim))
                    r.unit:SetText("")
                    r.buyBtn:SetEnabled(false)
                    r.buyBtn.label:SetText("拾绑")
                elseif d.needQty <= 0 then
                    r.qtyTop:SetText(("|c%s库存充足|r"):format(UI.HEX.up))
                    r.qtyBot:SetText(("需 %d · 有 %d"):format(d.totalQty or 1, d.effOwned or 0))
                    r.price:SetText(("|c%s0g|r"):format(UI.HEX.up))
                    r.unit:SetText("")
                    r.buyBtn:SetEnabled(false)
                    r.buyBtn.label:SetText("已齐")
                else
                    r.qtyTop:SetText(("买 |c%s×%d|r"):format(UI.HEX.gold, d.needQty))
                    if (d.effOwned or 0) > 0 then
                        r.qtyBot:SetText(("需 %d · 已有 %d"):format(d.totalQty or d.needQty, d.effOwned))
                    else
                        r.qtyBot:SetText(("总需 ×%d"):format(d.totalQty or d.needQty))
                    end
                    r.price:SetText(d.hasPrice and UI.Money(d.subtotal, true) or ("|c%s暂无行情|r"):format(UI.HEX.dim))
                    r.unit:SetText((d.hasPrice and d.needQty > 1) and ("单 " .. UI.Money(d.unitPrice, true)) or "")
                    r.buyBtn:SetEnabled(true)
                    r.buyBtn.label:SetText("单买")
                end
                r:Show()
            else
                r._row = nil
                r:Hide()
            end
        end

        ui.footLeft:SetText(#rows > 0 and ("第 %d-%d / %d 项%s"):format(mainScroll + 1, math.min(#rows, mainScroll + visMain), #rows, maxMainOff > 0 and " · 滚轮翻页" or "") or "0 项")
    end)
end
