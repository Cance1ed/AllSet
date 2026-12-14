local addonName, M = ...
local G = AllSetCore
local Workshop, UI = G.Workshop, G.UI
Workshop.TRADE_ENCHANT_WIDTH = 368
local zh = GetLocale() == "zhCN" or GetLocale() == "zhTW"
local L = zh and {
    title = "交易附魔", wait = "请对方把装备放入第 7 格", loading = "正在读取装备…",
    unsupported = "这件物品没有匹配的附魔配方",
    sync = "同步配方", none = "没有适用的已学配方", first = "打开自己的附魔专业，同步已学配方",
    counts = "可附 %d   缺料 %d   缺工具 %d", ready = "材料齐全", tool = "缺工具",
    cast = "附魔", castTip = "左键点击此行，给对方第 7 格的装备附魔。交易仍需双方确认。",
    retry = "请等自己的附魔配方加载完毕，再点击「附魔」。",
    failed = "未能开始附魔，请打开自己的附魔专业核对配方、材料和工具。",
    busy = "请先完成当前施法或取消目标选择。", manual = "请点击对方第 7 格的装备完成目标选择。",
    pending = "已提交附魔，请核对交易栏并手动确认交易。",
    lack = "缺 %d 种", bound = "拾取绑定", need = "还缺 %d", two = "双手 · ",
    cart = "购物清单", add = "+ 清单", added = "已加入",
    summary = "背包 / 所需", addedMsg = "已将「%s」缺少的 %d 种材料加入 AllSet。用 /prep cart 查看。",
    stale = "装备或材料已变动，已重新检查。", noBuy = "缺少的材料为拾取绑定，无法购买。",
    open = "请打开角色自己的附魔专业以同步配方。", hint = "点击将缺少的可购买材料加入 AllSet。",
    needTool = "还需要 %s", refresh = "打开附魔专业以刷新已学配方",
    cache = "点「同步配方」核对已学配方", allset = "查看 AllSet 购物清单",
    synced = "点击配方附魔，缺料可加清单",
} or {
    title = "Trade enchants", wait = "Waiting for their item in slot 7", loading = "Reading item…",
    unsupported = "No enchantment fits this item.",
    sync = "Sync", none = "No matching learned enchants", first = "Open your own Enchanting book to sync.",
    counts = "Ready %d   Short %d   Tools %d", ready = "Ready", tool = "Tool", lack = "Short %d",
    cast = "Enchant", castTip = "Left-click the row to enchant their item in slot 7. Confirm the trade separately.",
    retry = "Wait for your own Enchanting recipes to load, then click Enchant again.",
    failed = "Could not start the enchant. Check your recipe, reagents and tools in Enchanting.",
    busy = "Finish casting or cancel targeting first.", manual = "Click their item in slot 7 to finish targeting.",
    pending = "Enchant queued. Review the trade and confirm it manually.",
    bound = "BoP", need = "Need %d", two = "2H · ", cart = "Shopping", add = "+ List", added = "Added",
    summary = "Bags / Required", addedMsg = "AllSet added %s materials (%d). See /prep cart.",
    stale = "The item or materials changed. List refreshed.",
    noBuy = "Only bind-on-pickup reagents are missing.", open = "Open your own Enchanting profession to sync.",
    hint = "Click to add missing tradable reagents to AllSet.", needTool = "Requires %s",
    refresh = "Open Enchanting to refresh your learned recipes", cache = "Partial list. Click Sync to verify.",
    allset = "Show AllSet shopping list", synced = "Click a recipe to enchant or list reagents.",
}

local box, target, rows, page = nil, nil, {}, 1
local PER_PAGE = 6
local pendingNames = {}
local MINT, GOLD = "|c" .. UI.HEX.up, "|c" .. UI.HEX.warn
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

-- The slot, page and inventory can change between mouse down and release.
local function CurrentRecipe(key, id)
    if not Workshop.professionsActive or not Workshop.db.tradeEnchant or not Workshop:HasEnchanting() then return end
    local slot = TradeFrame:IsShown() and Workshop:InspectTradeTargetSlot(7)
    local item = slot and not slot.isLocked and Workshop:EnchantTarget(slot)
    if item and item.key == key then
        return Workshop:EnchantOptions(item, id)[1], slot.enchantment
    end
end

local function AddToList(row)
    local cart = Cart()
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
    if row.ready then
        GameTooltip:AddLine(L.castTip, 0.30, 0.94, 0.78, true)
    elseif row.buyable > 0 then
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

local function Label(parent, w, x, y, align, muted)
    local f = UI.RegisterTitle(UI.MakeLabel(parent, 12), muted)
    f:SetPoint("TOPLEFT", x, y)
    f:SetSize(w, 20)
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(false)
    return f
end

local function Action(parent, caption, x, y, width, click, tip)
    local b = UI.MakeButton(parent, width, 24, caption, "default")
    b:SetPoint("TOPLEFT", x, y)
    b:SetScript("OnClick", click)
    b._tipTitle, b._tipAnchor = tip, "ANCHOR_RIGHT"
    return b
end

local function ViewCart()
    if AllSetWindow and AllSetWindow:IsShown() then G.SelectTab("cart", true) else G.ToggleWindow("cart") end
end

local function RefreshWith(message)
    Workshop:Print(message)
    Workshop:RefreshTradeUI()
end

-- Leave the template's OnClick intact. Its only secure action is the native
-- non-traded slot, and it is armed for a single mouse release only.
local function PrepareClick(self, mouse, down)
    if down or mouse ~= "LeftButton" or InCombatLockdown() then return end
    self:SetAttribute("type", nil)
    local id, key, ready = self.pressedSpell, self.pressedItem, self.pressedReady
    self.pressedSpell = nil
    if not id or not self:IsVisible() or not self.row or not Workshop.professionsActive then return end
    if not target or target.key ~= key or self.row.id ~= id or self.row.ready ~= ready then
        return RefreshWith(L.stale)
    end
    local row, pending = CurrentRecipe(key, id)
    if not row or row.ready ~= ready then return RefreshWith(L.stale) end
    if not ready then
        if row.buyable > 0 then
            if Added(row) then ViewCart() else AddToList(row) end
        end
        return
    end
    if pending and pending ~= "" then return Workshop:Print(L.pending) end
    if IsModifiedClick and IsModifiedClick() then return end
    if (SpellIsTargeting and SpellIsTargeting()) or (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then return Workshop:Print(L.busy) end
    if not Workshop:PrepareTradeEnchant(id) then return RefreshWith(L.retry) end
    -- Opening a profession can update the trade, recipe costs and the list.
    row, pending = CurrentRecipe(key, id)
    if not row or not row.ready or (pending and pending ~= "") or InCombatLockdown() then
        return RefreshWith(L.stale)
    end
    local slot = TradeRecipientItem7ItemButton
    if not slot or not slot:IsVisible() or not C_TradeSkillUI.CraftRecipe then return Workshop:Print(L.failed) end
    local ok, result = pcall(C_TradeSkillUI.CraftRecipe, id, 1)
    if not ok or result == false then return Workshop:Print(L.failed) end
    self:SetAttribute("clickbutton", slot)
    self:SetAttribute("type", "click")
end

local function FinishClick(self)
    if InCombatLockdown() or self:GetAttribute("type") ~= "click" then return end
    self:SetAttribute("type", nil)
    self:SetAttribute("clickbutton", nil)
    if SpellIsTargeting and SpellIsTargeting() then
        C_Timer.After(0.15, function()
            if Workshop.professionsActive and TradeFrame:IsShown() and SpellIsTargeting() then Workshop:Print(L.manual) end
        end)
    end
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
            local action = b.action
            action:SetShown(row.ready or row.buyable > 0)
            if row.ready then
                action.label:SetText(L.cast)
                action:SetKind("primary")
            elseif row.buyable > 0 then
                local added = Added(row)
                action.label:SetText(added and L.added or L.add)
                action:SetKind(added and "subtle" or "default")
            end
            b.bound:SetShown(row.missing > 0 and row.buyable == 0)
            b:Show()
            if GameTooltip:IsOwned(b) then ShowDetails(b) end
        else
            HideTip(b)
            b:Hide()
        end
    end
end

local function Turn(delta)
    if InCombatLockdown() then return end
    page = page + delta
    DrawPage()
end

local ROW_TOP, ROW_STEP = 70, 32
local function Build(panel)
    box = UI.MakeGlassCard(panel)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta) Turn(delta > 0 and -1 or 1) end)
    box.title = UI.MakeSectionTitle(box, 12, -17, L.title)
    box.title:SetWidth(222)
    box.title:SetJustifyH("LEFT")
    box.title:SetWordWrap(false)
    box.summary = Label(box, 220, 12, -42, "LEFT", true)
    box.sync = Action(box, L.sync, 256, -10, 82, function()
        if InCombatLockdown() then return end
        if not Workshop:OpenEnchantBook() then Workshop:Print(L.open) end
    end, L.refresh)
    box.prev = Action(box, "<", 238, -40, 24, function() Turn(-1) end)
    box.index = Label(box, 52, 262, -42, "CENTER")
    box.next = Action(box, ">", 314, -40, 24, function() Turn(1) end)
    local line = UI.MakeGlowRule(box, 110, 0.45)
    line:SetPoint("TOPLEFT", 10, -66)
    line:SetPoint("TOPRIGHT", -10, -66)
    box.line = line
    box.footer = Label(box, 236, 12, 0, "LEFT", true)
    box.footer:ClearAllPoints()
    box.footer:SetPoint("BOTTOMLEFT", 12, 12)
    box.cart = Action(box, L.cart, 0, 0, 82, ViewCart, L.allset)
    box.cart:ClearAllPoints()
    box.cart:SetPoint("BOTTOMRIGHT", -10, 10)
    box.buttons = {}
    for i = 1, PER_PAGE do
        local b = CreateFrame("Button", nil, box, "SecureActionButtonTemplate")
        b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        b:SetAttribute("useOnKeyDown", false)
        b:SetPoint("TOPLEFT", 10, -ROW_TOP - (i - 1) * ROW_STEP)
        b:SetSize(328, 30)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        local hover = b:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        UI.RegisterSurface(b, "listRow", { bgTex = bg, hoverTex = hover, alternate = i % 2 == 0 })
        b.name = Label(b, 154, 6, -5)
        b.state = Label(b, 78, 164, -5, "RIGHT")
        b.bound = Label(b, 74, 250, -5, "CENTER", true)
        b.bound:SetText(L.bound)
        -- The full row remains the secure click target, including over the action.
        b.action = UI.MakeButton(b, 74, 24, "", "default")
        b.action:SetPoint("RIGHT", -4, 0)
        b.action:EnableMouse(false)
        b:SetScript("OnEnter", function(self)
            self.action:Paint(true)
            ShowDetails(self)
        end)
        b:SetScript("OnLeave", function(self)
            self.action:Paint(false)
            HideTip(self)
        end)
        b:SetScript("OnMouseDown", function(self)
            self.pressedItem = target and target.key
            self.pressedSpell = self.row and self.row.id
            self.pressedReady = self.row and self.row.ready
        end)
        b:SetScript("PreClick", PrepareClick)
        b:SetScript("PostClick", FinishClick)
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
    local height = hasRows and ROW_TOP + math.min(PER_PAGE, #rows) * ROW_STEP + 44 or 72
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, y)
    box:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, y)
    box:SetHeight(height)
    box.title:SetText(L.title .. (slot and ("  " .. slot.name) or ""))
    box.summary:SetText(not item and (slot and L.loading or L.wait)
        or not applicable and L.unsupported
        or not hasRows and (synced and L.none or L.first)
        or L.counts:format(ready, missing, #rows - ready - missing))
    box.prev:SetShown(#rows > PER_PAGE)
    box.next:SetShown(#rows > PER_PAGE)
    box.index:SetShown(#rows > PER_PAGE)
    box.summary:SetWidth(#rows > PER_PAGE and 220 or 324)
    box.line:SetShown(hasRows)
    box.footer:SetText(synced and L.synced or L.cache)
    box.footer:SetShown(hasRows)
    box.cart:SetShown(hasRows)
    DrawPage()
    box:Show()
    return height
end

G.RegisterModule("professions", addonName)
