local G = AllSetCore
local W, UI = G.Workshop, G.UI
local Gifts = W.Gifts
local zh = GetLocale():match("^zh")
local L = zh and {
    MAGE={"做水", "发水", "魔法水"}, WARLOCK={"做糖", "发糖", "治疗石"},
    target="%s · %d 级", partner="交易对象", rank="%s · %d级",
    stock="背包最高 %d 级 · 本次 %d 瓶", stone="背包最高 %d 级 · 本次 1 颗",
    lower="背包仅有 %d 级，可制作 %d 级", none="背包暂无适用成品，请先制作",
    unknown="未读到对方等级，请选中交易对象", ready="已备好 %d 级成品",
    unlearned="尚未学会对方可用的等级", full="交易栏已满，请先留出一个空格",
    offered="交易栏已放入治疗石", cursor="请先放下鼠标上的物品。",
    changed="目标或物品已变化，请重新点击。", failed="未能放入交易栏，请检查物品状态。",
    disabled="请先在工坊设置中开启交易发水或发糖。",
    makeHint="按使用等级选择已学的最高档，每次点击施法一次。",
    giveHint="放入普通交易格，交易由双方确认。每次放一组水或一颗治疗石。",
} or {
    MAGE={"Conjure", "Give water", "Water"}, WARLOCK={"Create", "Give stone", "Healthstone"},
    target="%s · Lv %d", partner="Trade partner", rank="%s · R%d",
    stock="Best in bags R%d · Give %d", stone="Best in bags R%d · Give 1",
    lower="In bags R%d · Can make R%d", none="Make an item first",
    unknown="Level unknown. Target the recipient.", ready="Ready in bags: R%d",
    unlearned="No suitable spell learned", full="Free a trade slot first",
    offered="A healthstone is already offered", cursor="Clear your cursor first.",
    changed="Recipient or items changed. Click again.", failed="Couldn't offer the item.",
    disabled="Enable trade supplies in Workshop settings first.",
    makeHint="Cast your highest learned rank usable by the recipient.",
    giveHint="Offer one stack of water or one stone. Both players confirm the trade.",
}
local card, prep
local function Draw(box)
    if InCombatLockdown() then return end
    local plan = Gifts.Plan(box.trade)
    box.plan = plan
    local make, give = box.make, box.give
    make:SetAttribute("type", nil)
    make:SetAttribute("spell", nil)
    if not plan then box:Hide() return end
    local labels, stock, recipe = L[plan.role], plan.stock, plan.recipe
    local title = labels[3]
    if plan.who and plan.level then
        title = L.target:format(box.trade and L.partner or plan.name or labels[3], plan.level)
    end
    box.title:SetText(title)
    box.icon:SetTexture(recipe and W:GetSpellTexture(recipe.spell) or (plan.role == "MAGE" and 132805 or 135230))
    local note = plan.reason and L[plan.reason]
    if not note and stock then
        if not box.trade then note = L.ready:format(stock.rank)
        elseif recipe and stock.rank < recipe.rank then note = L.lower:format(stock.rank, recipe.rank)
        elseif plan.role == "MAGE" then note = L.stock:format(stock.rank, stock.count)
        else note = L.stone:format(stock.rank) end
    end
    box.hint:SetText(note or (recipe and L.none or L.unlearned))
    make.label:SetText(recipe and L.rank:format(labels[1], recipe.rank) or labels[1])
    make:SetEnabled(recipe ~= nil)
    if recipe then
        make:SetAttribute("spell", recipe.spell)
        make:SetAttribute("type", "spell")
    end
    if give then
        local text = stock and L.rank:format(labels[2], stock.rank) or labels[2]
        if plan.role == "MAGE" and stock then text = text .. " ×" .. stock.count end
        give.label:SetText(text)
        give:SetEnabled(stock ~= nil and plan.space ~= nil and not box.pending)
        give:SetKind(stock and plan.space and "primary" or "default")
        make:SetKind(not stock and "primary" or "default")
    end
    box:Show()
end

local function Build(parent, trade)
    local box = UI.MakeGlassCard(parent)
    box.trade = trade
    local icon = UI.MakeIconBox(box, 32)
    icon:SetPoint("TOPLEFT", 10, -10)
    icon:EnableMouse(false)
    UI.RegisterSurface(icon, "emblem", {bgTex=icon.bg})
    box.icon = icon.tex
    local function Label(y, size, small)
        local label = UI.RegisterTitle(UI.MakeLabel(box, size), small)
        label:SetPoint("TOPLEFT", 51, -y)
        label:SetPoint("TOPRIGHT", trade and -8 or -34, -y)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        return label
    end
    box.title, box.hint = Label(10, 13), Label(29, 11, true)
    local secure = CreateFrame("Button", nil, box, "SecureActionButtonTemplate")
    local make = UI.MakeButton(box, 110, 28, "", "primary", secure)
    box.make = make
    make:SetPoint("BOTTOMLEFT", 10, 10)
    make:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    make:SetAttribute("useOnKeyDown", false)
    make._tipTitle, make._tipBody = L[Gifts.Role()][1], L.makeHint
    make:HookScript("OnMouseDown", function(self) self.pressed = box.plan end)
    make:SetScript("PreClick", function(self, _, down)
        if down or InCombatLockdown() then return end
        local shown = self.pressed or box.plan
        self.pressed = nil
        local now = Gifts.Plan(trade)
        if not Gifts.Same(shown, now) or not Gifts.Same(box.plan, now) then
            self:SetAttribute("type", nil)
            self:SetAttribute("spell", nil)
            W:Print(L.changed)
            return
        end
        -- A numeric spell ID preserves the selected rank even when all ranks
        -- share a localized spell name.
        self:SetAttribute("spell", now.recipe.spell)
        self:SetAttribute("type", "spell")
    end)
    make:SetScript("PostClick", function(_, _, down) if not down then Draw(box) end end)
    if trade then
        local give = UI.MakeButton(box, 136, 28, "", "primary")
        box.give = give
        give:SetPoint("BOTTOMLEFT", make, "BOTTOMRIGHT", 6, 0)
        give:SetPoint("BOTTOMRIGHT", -10, 10)
        give._tipTitle, give._tipBody = L[Gifts.Role()][2], L.giveHint
        give:HookScript("OnMouseDown", function(self) self.pressed = box.plan end)
        give:SetScript("OnClick", function(self)
            local shown = self.pressed or box.plan
            self.pressed = nil
            if InCombatLockdown() or box.pending or not W.classesActive then return end
            local ok, reason = Gifts.Place(shown)
            if not ok then
                W:Print(L[reason])
                Draw(box)
                return
            end
            -- Wait for inventory locks to settle before taking another stack.
            local ticket = {}
            box.pending = ticket
            self:SetEnabled(false)
            C_Timer.After(0.45, function()
                if box.pending ~= ticket then return end
                box.pending = nil
                if W.classesActive and TradeFrame and TradeFrame:IsShown() then W:RefreshTradeUI() end
            end)
        end)
    else
        make:SetPoint("BOTTOMRIGHT", -10, 10)
        local close = UI.MakeButton(box, 22, 22, "×", "subtle")
        close:SetPoint("TOPRIGHT", -6, -6)
        close:SetScript("OnClick", function() if not InCombatLockdown() then parent:Hide() end end)
    end
    return box
end

function Gifts.ResetTrade()
    if not card then return end
    card.plan, card.pending, card.make.pressed, card.give.pressed = nil, nil, nil, nil
    if not InCombatLockdown() then
        card.make:SetAttribute("type", nil)
        card.make:SetAttribute("spell", nil)
        card:Hide()
    end
end

function Gifts.TradeCard(parent)
    if not W.classesActive or not W.db.tradeGifts or not Gifts.Role() then
        Gifts.ResetTrade()
        return
    end
    if not card then card = Build(parent, true) end
    Draw(card)
    if card.plan then return card end
end

-- A separate secure frame keeps the main settings window unprotected.
function Gifts.HidePrep()
    if prep and not InCombatLockdown() then prep:Hide() end
end

function Gifts.OpenPrep()
    if not W.classesActive or not Gifts.Role() then return end
    if InCombatLockdown() then W:Print(W.L.ERR_IN_COMBAT) return end
    if TradeFrame and TradeFrame:IsShown() then
        if W.db.tradeGifts then W:RefreshTradeUI() else W:Print(L.disabled) end
        return
    end
    if not prep then
        prep = CreateFrame("Frame", "AllSetConjureFrame", UIParent, "SecureHandlerStateTemplate")
        prep:Hide()
        prep:SetSize(295, 90)
        prep:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
        prep:SetFrameStrata("DIALOG")
        prep:SetMovable(true)
        prep:SetClampedToScreen(true)
        prep:SetAttribute("_onstate-combat", [[if newstate == "on" then self:Hide() end]])
        RegisterStateDriver(prep, "combat", "[combat] on; off")
        local box = Build(prep, false)
        box:SetAllPoints()
        box:EnableMouse(true)
        box:RegisterForDrag("LeftButton")
        box:SetScript("OnDragStart", function() if not InCombatLockdown() then prep:StartMoving() end end)
        box:SetScript("OnDragStop", function() prep:StopMovingOrSizing() end)
        prep:SetScript("OnShow", function(self)
            for _, event in ipairs({"PLAYER_TARGET_CHANGED", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "TRADE_SHOW"}) do
                self:RegisterEvent(event)
            end
            Draw(box)
        end)
        prep:SetScript("OnEvent", function(self, event)
            if event == "TRADE_SHOW" then self:Hide() else Draw(box) end
        end)
        prep:SetScript("OnHide", function(self)
            self:UnregisterAllEvents()
            box.plan, box.make.pressed = nil, nil
        end)
    end
    prep:SetShown(not prep:IsShown())
end
