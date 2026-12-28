-- The strip is a view of the checked rows, never a second shopping list.
local G=AllSetCore
local T,UI=G.Town
local pageSize=6
local function label(parent,size,muted)
    local text=muted and UI.MakeLabel(parent,size,.70,.79,.88) or UI.MakeLabel(parent,size)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function itemTip(cell)
    local r=cell.data
    if not r then return end
    local tip=GameTooltip
    tip:SetOwner(cell,"ANCHOR_RIGHT")
    if r.item.ready then tip:SetHyperlink(r.item.link) else tip:SetText(r.item.name) end
    tip:AddLine(("已勾选 %d · 随身 %d · 银行 / 邮件 %d"):format(r.target,r.bag,r.storage),.91,.85,.63)
    tip:AddLine(r.source.." · "..T.Advice(r),.62,.93,.89)
    if r.buy>0 then tip:AddLine("左键搜索此物品的缺口",.78,.85,1) end
    tip:AddLine(r.ignored and "右键恢复提醒" or "右键本次忽略，保留购物清单勾选",.78,.85,1)
    tip:Show()
end

function T.Open()
    local strip=T.strip
    if not strip or not G.IsModuleEnabled("supply") then return false end
    strip.page=1
    strip:Show()
    G.RefreshUI()
    return true
end

function T.BuildStrip(card,head,cart)
    UI=G.UI
    local p=UI.MakeGlassCard(card,.68)
    T.strip=p
    p:Hide()
    p.page,p.cells=1,{}
    local toggle=UI.MakeButton(head,110,24,"回城补给","subtle")
    p.toggle=toggle
    toggle.label:SetFontObject(UI.Font(11))
    toggle:SetPoint("RIGHT",cart,"LEFT",-6,0)
    toggle._tooltipFn=function(tip)
        tip:SetText("回城补给")
        tip:AddLine("只检查团本备战和升级强化实际勾选的物品，数量在下方列表调整。",.72,.83,.94,true)
    end
    toggle:SetScript("OnClick",function()
        if p:IsShown() then p:Hide();G.RefreshUI() else T.Open() end
    end)
    local function switch(key,x,name)
        local caption=label(p,11)
        caption:SetPoint("TOPLEFT",x,-11);caption:SetText(name)
        local sw=UI.MakeSwitch(p,function(on)
            if InCombatLockdown() then G.Toast("脱战后可调整回城提醒。","warn");return end
            local cfg=T.Config()
            cfg[key]=on
            if key=="enabled" then
                if on and cfg.popup==false and not cfg.chat then cfg.popup=true end
                T.Apply()
            elseif (key=="popup" or key=="chat") and not on and cfg.popup==false and not cfg.chat then
                cfg.enabled=false
                T.Apply()
            end
            G.RefreshUI()
        end)
        sw:SetPoint("LEFT",caption,"RIGHT",8,0)
        p[key]=sw
    end
    switch("enabled",13,"回城提醒")
    switch("popup",124,"进城弹窗")
    switch("chat",235,"聊天提醒")
    switch("storage",346,"先取银行 / 邮件")
    p.enabled._tipTitle="回城提醒"
    p.enabled._tipBody="返回主城后检查当前已勾选的补给。关闭后仍可以在此手动查看。"
    p.storage._tipTitle="先取银行 / 邮件"
    p.storage._tipBody="回城缺口优先扣除可取库存。购物清单仍按主工具栏的扣减设置计算。"
    p.search=UI.MakeButton(p,117,23,"搜索缺口","default")
    p.search:SetPoint("TOPRIGHT",-10,-6)
    p.search:SetScript("OnClick",function() T.Search() end)
    p.summary=label(p,11,true)
    p.summary:SetPoint("TOPLEFT",13,-39);p.summary:SetPoint("TOPRIGHT",-128,-39)
    local function turn(delta)
        p.page=p.page+delta
        T.RefreshStrip(p.offset)
    end
    p.pageText=label(p,11)
    p.pageText:SetPoint("TOPRIGHT",-39,-40)
    p.pageText:SetWidth(56);p.pageText:SetJustifyH("CENTER")
    p.prev=UI.MakeButton(p,24,20,"<","subtle")
    p.prev:SetPoint("TOPRIGHT",-100,-35)
    p.prev:SetScript("OnClick",function()turn(-1)end)
    p.next=UI.MakeButton(p,24,20,">","subtle")
    p.next:SetPoint("TOPRIGHT",-10,-35)
    p.next:SetScript("OnClick",function()turn(1)end)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel",function(_,delta)turn(delta<0 and 1 or -1)end)
    for i=1,pageSize do
        local cell=CreateFrame("Button",nil,p)
        p.cells[i]=cell
        cell:SetHeight(39)
        local bg=cell:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints();bg:SetColorTexture(.58,.74,.93,.07)
        local icon=cell:CreateTexture(nil,"ARTWORK")
        cell.icon=icon
        icon:SetSize(30,30);icon:SetPoint("LEFT",5,0)
        icon:SetTexCoord(.08,.92,.08,.92)
        cell.name=label(cell,12)
        cell.name:SetPoint("TOPLEFT",42,-4);cell.name:SetPoint("TOPRIGHT",-4,-4)
        cell.need=label(cell,11,true)
        cell.need:SetPoint("TOPLEFT",42,-21);cell.need:SetPoint("TOPRIGHT",-4,-21)
        cell:RegisterForClicks("LeftButtonUp","RightButtonUp")
        cell:SetScript("OnEnter",itemTip)
        cell:SetScript("OnLeave",function()GameTooltip:Hide()end)
        cell:SetScript("OnClick",function(self,button)
            local r=self.data
            if not r then return end
            if button=="RightButton" then
                GameTooltip:Hide()
                T.Ignore(r.id)
                G.RefreshUI()
            elseif r.buy>0 then T.Search(r.id) end
        end)
    end
    return toggle
end

function T.RefreshStrip(offset)
    local p=T.strip
    if not p then return 0 end
    local stock=T.Snapshot(G.GetUnifiedPlan())
    p.stock,p.offset=stock,offset
    p.toggle.label:SetText(stock.low>0 and ("回城补给 (%d)"):format(stock.low) or "回城补给")
    p.toggle:SetKind(p:IsShown() and "primary" or "subtle")
    if not p:IsShown() then return 0 end
    local cfg=T.Config()
    p.enabled:SetChecked(T.Enabled(),false)
    p.popup:SetChecked(cfg.popup~=false,false)
    p.chat:SetChecked(cfg.chat==true,false)
    p.popup:SetEnabled(T.Enabled());p.chat:SetEnabled(T.Enabled())
    p.storage:SetChecked(cfg.storage~=false,false)
    p.search:SetEnabled(stock.orders>0)
    p.search.label:SetText(("搜索缺口 (%d)"):format(stock.orders))
    local pages=math.max(1,math.ceil(#stock/pageSize))
    p.page=math.max(1,math.min(pages,p.page))
    p.pageText:SetText(p.page.." / "..pages)
    p.prev:SetEnabled(p.page>1);p.next:SetEnabled(p.page<pages)
    for _,b in ipairs({p.prev,p.next,p.pageText}) do b:SetShown(pages>1) end
    local height=62+math.ceil(math.min(pageSize,#stock)/3)*42
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT",1,-offset);p:SetPoint("TOPRIGHT",-1,-offset)
    p:SetHeight(height)
    p.summary:SetText(#stock==0 and "尚未勾选补给。直接在下方列表勾选物品并调整数量。"
        or ("已选 %d 种    待补 %d    可取 %d    商人 %d    ·    左键搜索，右键忽略本次提醒"):format(#stock,stock.low,stock.withdraw,stock.merchants))
    local width=math.max(1,math.floor((p:GetWidth()-26)/3))
    for i,cell in ipairs(p.cells) do
        local r=stock[(p.page-1)*pageSize+i]
        cell.data=r
        cell:SetShown(r~=nil)
        if r then
            cell:SetWidth(width)
            cell:SetPoint("TOPLEFT",10+((i-1)%3)*(width+3),-59-math.floor((i-1)/3)*42)
            cell.icon:SetTexture(r.item.icon)
            cell.icon:SetDesaturated(r.ignored)
            cell.name:SetText(r.item.name)
            cell.name:SetTextColor(UI.QualityColor(r.item.quality))
            local color=r.ignored and "9EABBB" or r.low and "FFCD66" or "65E5B4"
            cell.need:SetText(("%d / %d   |cff%s%s|r"):format(r.bag,r.target,color,T.Advice(r)))
        end
    end
    return height
end
