-- City notifications are independent of the supply tab and buff manager.
local G=AllSetCore
local T=G.Town
local listener=CreateFrame("Frame")
local inside,pending,scheduled
local cooldown=180

function T.Advice(r)
    if r.ignored then return "已忽略" end
    if not r.low then return "充足" end
    local take=r.take>0 and "取"..r.take or ""
    if r.shortage==0 then return take end
    local how=r.route=="vendor" and "商人" or r.route=="self" and "自备" or "买"
    return (take~="" and take.." · " or "")..(r.pending and "读取中" or how..r.shortage)
end

local function makeNotice()
    local UI=G.UI
    local f=UI.MakeGlassCard(UIParent,.97)
    f:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-65,-130)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    f.title=UI.MakeSectionTitle(f,13,-13,"回城补给")
    f.close=UI.MakeButton(f,25,22,"×","subtle")
    f.close:SetPoint("TOPRIGHT",-7,-7)
    f.close:SetScript("OnClick",function() f:Hide() end)
    f.rows={}
    for i=1,4 do
        local y=-35-(i-1)*29
        local icon=f:CreateTexture(nil,"ARTWORK")
        icon:SetSize(23,23)
        icon:SetPoint("TOPLEFT",12,y)
        icon:SetTexCoord(.08,.92,.08,.92)
        local text=UI.MakeLabel(f,12)
        text:SetPoint("TOPLEFT",42,y-4)
        text:SetWidth(161)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        local need=UI.MakeLabel(f,12,1,.81,.39)
        need:SetPoint("TOPRIGHT",-12,y-4)
        f.rows[i]={icon=icon,text=text,need=need}
    end
    f.open=UI.MakeButton(f,152,25,"查看补给","primary")
    f.open:SetPoint("BOTTOMLEFT",12,10)
    f.open:SetScript("OnClick",function()
        if InCombatLockdown() then return end
        f:Hide()
        G.OpenTownSupplies()
    end)
    f.cart=UI.MakeButton(f,152,25,"购物清单","default")
    f.cart:SetPoint("BOTTOMRIGHT",-12,10)
    f.cart:SetScript("OnClick",function()
        if InCombatLockdown() then return end
        f:Hide()
        if AllSetWindow and AllSetWindow:IsShown() then G.SelectTab("cart",false)
        else G.ToggleWindow("cart") end
    end)
    T.notice=f
    return f
end

local function showNotice(stock)
    local f=T.notice or makeNotice()
    f.title:SetText(("回城补给 · %d 种待补"):format(stock.low))
    local n=math.min(#f.rows,stock.low)
    f:SetSize(340,80+n*29)
    for i,row in ipairs(f.rows) do
        row.icon:SetShown(i<=n)
        row.text:SetShown(i<=n)
        row.need:SetShown(i<=n)
        if i<=n then
            local r=stock[i]
            row.icon:SetTexture(r.item.icon)
            row.text:SetText(r.item.name)
            row.need:SetText(T.Advice(r))
        end
    end
    f:Show()
end

local function visible()
    return T.notice and T.notice:IsShown()
end

local function suspend()
    if visible() then
        pending="resume"
        T.notice:Hide()
    end
end

-- Only an arrival may send a chat message or start a cooldown. Resuming
-- after combat rechecks the current list without replaying that arrival.
function T.CheckCity()
    if not T.Enabled() or not T.InCity() then
        if inside then T.ClearIgnored() end
        inside,pending=false,nil
        if visible() then T.notice:Hide() end
        return
    end
    if not inside then inside,pending=true,"arrival" end
    if InCombatLockdown() then suspend();return end
    if not pending and not visible() then return end
    local cfg=T.Config()
    local notify=pending=="arrival"
    pending=nil
    if cfg.popup==false then
        if visible() then T.notice:Hide() end
        if not notify or not cfg.chat then return end
    end
    local now=GetServerTime and GetServerTime() or time()
    local last=tonumber(cfg.lastNotice)
    if notify and last and now>=last and now-last<cooldown then return end
    local stock=T.Snapshot(G.GetUnifiedPlan(true))
    if stock.low==0 then
        if visible() then T.notice:Hide() end
        return
    end
    if notify then
        cfg.lastNotice=now
        if cfg.chat and DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage(("|cff62dbffAll Set · 回城补给|r  %d 种待补，%d 种可从银行或邮件取出。输入 /prep town 查看。"):format(stock.low,stock.withdraw))
        end
    end
    if cfg.popup~=false then showNotice(stock) end
end

-- Editing quantities, clearing the list or restocking can update an open
-- notice, but cannot reopen a dismissed one or start a new visit.
function T.RefreshNotice()
    if visible() then T.CheckCity() end
end

local inventory={BAG_UPDATE_DELAYED=true,PLAYERBANKSLOTS_CHANGED=true,MAIL_INBOX_UPDATE=true}
local function changed(_,event,id,success)
    if event=="PLAYER_REGEN_DISABLED" then suspend();return end
    if event=="GET_ITEM_INFO_RECEIVED" then
        if not visible() or not success or not T.waiting[id] then return end
        T.waiting[id]=nil
    elseif inventory[event] and not visible() then return end
    if scheduled then return end
    scheduled=true
    local function update()
        scheduled=nil
        if T.Enabled() then T.CheckCity() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(.35,update) else update() end
end

function T.Apply()
    if listener.UnregisterAllEvents then listener:UnregisterAllEvents() end
    if not T.Enabled() then T.CheckCity();return end
    listener:SetScript("OnEvent",changed)
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","ZONE_CHANGED_INDOORS",
        "PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","GET_ITEM_INFO_RECEIVED"}) do
        listener:RegisterEvent(event)
    end
    for event in pairs(inventory) do pcall(listener.RegisterEvent,listener,event) end
    changed()
end
