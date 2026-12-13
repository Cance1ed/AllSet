local _, G = ...
local Workshop = G.Workshop
local zh = GetLocale() == "zhCN" or GetLocale() == "zhTW"
local L = zh and {
    title = "交易附魔", wait = "请对方把装备放入第 7 格", loading = "正在读取装备…",
    unsupported = "这件物品没有匹配的附魔配方",
    sync = "同步配方", none = "没有适用的已学配方", first = "打开自己的附魔专业，同步已学配方",
    counts = "可附 %d   缺料 %d   缺工具 %d", ready = "可附魔", tool = "缺工具",
    lack = "缺 %d 种", bound = "拾取绑定", need = "还缺 %d", two = "双手 · ",
    cart = "购物清单", add = "+ 清单", added = "已加入",
    summary = "背包 / 所需", addedMsg = "已将「%s」缺少的 %d 种材料加入 AllSet。用 /prep cart 查看。",
    stale = "装备或材料已变动，已重新检查。", noBuy = "缺少的材料为拾取绑定，无法购买。",
    open = "请打开角色自己的附魔专业以同步配方。", hint = "点击将缺少的可购买材料加入 AllSet。",
    needTool = "还需要 %s", refresh = "打开附魔专业以刷新已学配方",
    cache = "未完整同步，点「同步配方」核对", allset = "查看 AllSet 购物清单",
} or {
    title = "Trade enchants", wait = "Waiting for their item in slot 7", loading = "Reading item…",
    unsupported = "No enchantment fits this item.",
    sync = "Sync", none = "No matching learned enchants", first = "Open your own Enchanting book to sync.",
    counts = "Ready %d   Short %d   Tools %d", ready = "Ready", tool = "Tool", lack = "Short %d",
    bound = "BoP", need = "Need %d", two = "2H · ", cart = "Shopping", add = "+ List", added = "Added",
    summary = "Bags / Required", addedMsg = "AllSet added %s materials (%d). See /prep cart.",
    stale = "The item or materials changed. List refreshed.",
    noBuy = "Only bind-on-pickup reagents are missing.", open = "Open your own Enchanting profession to sync.",
    hint = "Click to add missing tradable reagents to AllSet.", needTool = "Requires %s",
    refresh = "Open Enchanting to refresh your learned recipes", cache = "Partial list. Click Sync to verify.",
    allset = "Show AllSet shopping list",
}

local box, target, rows, page = nil, nil, {}, 1
local PER_PAGE = 6
local pendingNames = {}
local MINT, GOLD, DIM = "|cff38d9a9", "|cffffcc70", "|cffadb5bd"
local function ItemName(id)
    local fn = C_Item and (C_Item.GetItemNameByID or C_Item.GetItemInfo) or GetItemInfo
    local name = fn and fn(id)
    if not name and not pendingNames[id] and C_Item and C_Item.RequestLoadItemDataByID then
        pendingNames[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
    return name or ("#" .. id)
end

-- Store a source per enchant. All Set consolidates different spells by item.
local function Cart()
    return AllSetDB.cart
end

local function CartKey(spell, item)
    return "Workshop:enchant:" .. spell .. ":" .. item
end

local function PlannedQty(mat)
    return AllSetDB.prepDeductOwned == false and mat.need or mat.qty
end

local function Added(row)
    local cart = Cart()
    if not cart or row.buyable == 0 then return false end
    for _, mat in ipairs(row.materials) do
        if mat.need > 0 and not mat.bound then
            local entry = cart[CartKey(row.id, mat.id)]
            if not entry or entry.id ~= mat.id or entry.qty ~= PlannedQty(mat) then return false end
        end
    end
    return true
end

local function AddToList(button)
    if InCombatLockdown() or not button:IsVisible() or not button.row then return end
    local cart = Cart()
    -- Guard the gap between the trade changing and its deferred UI refresh.
    local slot = TradeFrame:IsShown() and Workshop:InspectTradeTargetSlot(7)
    local item = slot and not slot.isLocked and Workshop:EnchantTarget(slot)
    local row
    if item and target and item.key == target.key and Workshop.db.tradeEnchant and Workshop:HasEnchanting() then
        row = Workshop:EnchantOptions(item, button.row.id)[1]
    end
    if not row or row.buyable == 0 then
        Workshop:Print(L.stale)
        Workshop:RefreshTradeUI()
        return
    end
    if not Added(row) then
        for _, mat in ipairs(row.materials) do
            if mat.need > 0 and not mat.bound then
                local key = CartKey(row.id, mat.id)
                cart[key] = { id = mat.id, kind = "supply", manual = true, qty = PlannedQty(mat),
                    name = ItemName(mat.id) .. " · " .. row.name, tradeEnchant = row.name }
            end
        end
        G.RefreshUI()
        Workshop:Print(L.addedMsg:format(row.name, row.buyable))
    end
    Workshop:RefreshTradeUI()
end

local function HideTip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function ShowDetails(self)
    local row = self.row
    if not row then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.name)
    local text = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(row.id)
    if text and text ~= "" then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.summary, 0.68, 0.75, 0.82)
    for _, m in ipairs(row.materials) do
        local lack = m.need > 0
        local name = ItemName(m.id) .. (m.bound and (" (" .. L.bound .. ")") or "")
        local count = m.have .. " / " .. m.qty .. (lack and ("   " .. L.need:format(m.need)) or "")
        GameTooltip:AddDoubleLine(name, (lack and GOLD or MINT) .. count .. "|r", 1, 1, 1, 1, 1, 1)
    end
    if row.tool then
        local tool = type(row.tool) == "number" and ItemName(row.tool) or row.tool
        GameTooltip:AddLine(L.needTool:format(tool), 1, 0.5, 0.35)
    end
    if row.buyable > 0 then
        GameTooltip:AddLine(Added(row) and L.allset or L.hint, 0.5, 0.85, 1, true)
    elseif row.missing > 0 then
        GameTooltip:AddLine(L.noBuy, 1, 0.7, 0.4, true)
    end
    GameTooltip:Show()
end

function Workshop:EnchantItemLoaded(id)
    if not pendingNames[id] then return end
    pendingNames[id] = nil
    if box and box:IsVisible() then
        for _, button in ipairs(box.buttons) do
            if GameTooltip:IsOwned(button) then ShowDetails(button) end
        end
    end
end

local function Label(parent, w, x, y, align)
    local f = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT", x, y)
    f:SetSize(w, 20)
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(false)
    return f
end

local function Action(parent, caption, x, y, width, click, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", x, y)
    b:SetNormalFontObject("GameFontNormalSmall")
    b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetDisabledFontObject("GameFontDisableSmall")
    b:SetText(caption)
    b:SetScript("OnClick", click)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(tip)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", HideTip)
    end
    return b
end

local function ViewCart()
    if AllSetWindow and AllSetWindow:IsShown() then G.SelectTab("cart", true) else G.ToggleWindow("cart") end
end

local function ShortName(row)
    local name = row.name:gsub("^附魔.-%s*%-%s*", ""):gsub("^Enchant .- %- ", "")
    return (row.target == "2HWEAPON" and L.two or "") .. name
end

local function DrawPage()
    local n = math.max(1, math.ceil(#rows / PER_PAGE))
    page = math.max(1, math.min(n, page))
    box.prev:SetEnabled(page > 1)
    box.next:SetEnabled(page < n)
    box.index:SetText(page .. " / " .. n)
    for i, b in ipairs(box.buttons) do
        local row = rows[(page - 1) * PER_PAGE + i]
        b.row = row
        if row then
            b.name:SetText(ShortName(row))
            local state = row.missing > 0 and L.lack:format(row.missing) or L.tool
            b.state:SetText((row.ready and MINT .. L.ready or GOLD .. state) .. "|r")
            local action = ""
            if row.buyable > 0 then
                action = Added(row) and MINT .. L.added or "|cff82cfff" .. L.add
            elseif row.missing > 0 then
                action = DIM .. L.bound
            end
            b.action:SetText(action .. "|r")
            b:Show()
            if GameTooltip:IsOwned(b) then ShowDetails(b) end
        else
            HideTip(b)
            b:Hide()
        end
    end
end

local function Turn(delta)
    page = page + delta
    DrawPage()
end

local function Build(panel)
    box = CreateFrame("Frame", nil, panel)
    box:SetWidth(308)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta) Turn(delta > 0 and -1 or 1) end)
    box.title = Label(box, 238, 0, 0)
    box.summary = Label(box, 215, 0, -25)
    box.sync = Action(box, L.sync, 237, 0, 71, function()
        if InCombatLockdown() then return end
        local open = C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill
        if not open then Workshop:Print(L.open) return end
        local ok, result = pcall(open, 333)
        if not ok or result == false then Workshop:Print(L.open) end
    end, L.refresh)
    box.prev = Action(box, "<", 218, -24, 23, function() Turn(-1) end)
    box.index = Label(box, 44, 241, -25, "CENTER")
    box.next = Action(box, ">", 285, -24, 23, function() Turn(1) end)
    box.footer = Label(box, 235, 0, -50)
    box.cart = Action(box, L.cart, 237, -49, 71, ViewCart, L.allset)
    box.buttons = {}
    for i = 1, PER_PAGE do
        local b = CreateFrame("Button", nil, box)
        b:SetPoint("TOPLEFT", 0, -51 - (i - 1) * 28)
        b:SetSize(308, 26)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, i % 2 == 1 and 0.055 or 0.025)
        local hover = b:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(0.30, 0.74, 1, 0.14)
        b.name = Label(b, 168, 6, -3)
        b.state = Label(b, 60, 175, -3, "RIGHT")
        b.action = Label(b, 65, 237, -3, "RIGHT")
        b:SetScript("OnEnter", ShowDetails)
        b:SetScript("OnLeave", HideTip)
        b:SetScript("OnMouseDown", function(self)
            self.pressedItem = target and target.key
            self.pressedSpell = self.row and self.row.id
        end)
        b:SetScript("OnClick", function(self)
            if self.pressedSpell and (not target or target.key ~= self.pressedItem
                or not self.row or self.row.id ~= self.pressedSpell) then return end
            if not self.row or self.row.buyable == 0 then return end
            if Added(self.row) then ViewCart() else AddToList(self) end
        end)
        box.buttons[i] = b
    end
end

function Workshop:ResetTradeEnchant()
    target, rows, page = nil, {}, 1
    if box and not InCombatLockdown() then box:Hide() end
end

function Workshop:LayoutTradeEnchant(panel, slot, y)
    if not box then Build(panel) end
    local item = self:EnchantTarget(slot)
    if not item or not target or item.key ~= target.key then page = 1 end
    target = item
    local ready, missing, synced, applicable
    if item then
        rows, ready, missing, synced, applicable = self:EnchantOptions(item)
    else
        rows = {}
    end
    local hasRows = #rows > 0
    local height = hasRows and 78 + math.min(PER_PAGE, #rows) * 28 or 48
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, y)
    box:SetHeight(height)
    box.title:SetText(MINT .. L.title .. "|r" .. (slot and ("  " .. slot.name) or ""))
    box.summary:SetText(not item and (slot and L.loading or L.wait)
        or not applicable and L.unsupported
        or not hasRows and (synced and L.none or L.first)
        or L.counts:format(ready, missing, #rows - ready - missing))
    box.prev:SetShown(#rows > PER_PAGE)
    box.next:SetShown(#rows > PER_PAGE)
    box.index:SetShown(#rows > PER_PAGE)
    box.summary:SetWidth(#rows > PER_PAGE and 215 or 308)
    box.footer:ClearAllPoints()
    box.footer:SetPoint("TOPLEFT", 0, 23 - height)
    box.footer:SetText(DIM .. (synced and "All Set  ·  /prep cart" or L.cache) .. "|r")
    box.footer:SetShown(hasRows)
    box.cart:ClearAllPoints()
    box.cart:SetPoint("TOPLEFT", 237, 24 - height)
    box.cart:SetShown(hasRows)
    DrawPage()
    box:Show()
    return height
end
