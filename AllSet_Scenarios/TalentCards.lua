local S,UI=AllSetCore.Scenarios,AllSetCore.UI

local function describe(card,tip,icon)
    local info=card.info
    if not info then return end
    tip:SetText(card.title,1,1,1)
    if not info.available then return end
    if info.points then tip:AddLine("天赋点数  "..info.points,0.78,0.87,0.96) end
    tip:AddLine(card.detail:GetText(),0.83,0.9,0.98,true)
    if card.active then tip:AddLine("角色正在使用这套天赋。",0.45,0.95,0.75) end
    if icon and not card.active then
        tip:AddLine("点击图标，切换到这套天赋。",1,0.83,0.48)
    else
        tip:AddLine("点击名称，配置这套天赋的装备方案。",1,0.83,0.48)
        if not card.active then tip:AddLine("点击左侧图标可切换天赋。",0.8,0.85,0.93) end
    end
end

-- The text selects the binding to edit. The portrait requests a talent
-- change. The game confirms which group is actually active.
function S.BuildTalentCards(parent,onSelect,onActivate)
    local cards={}
    for i=1,2 do
        local group=i
        local card=UI.MakeButton(parent,150,38,"","subtle")
        cards[i]=card
        card:SetPoint("TOPLEFT",10+(i-1)*156,-6)
        card.label:ClearAllPoints()
        card.label:SetPoint("TOPLEFT",39,-5)
        card.label:SetJustifyH("LEFT")
        card.label:SetWordWrap(false)
        card.current=UI.MakeLabel(card._content,10,0.51,1,0.79)
        card.current:SetPoint("TOPRIGHT",-5,-6)
        card.current:SetText("当前")
        card.detail=UI.MakeLabel(card._content,10)
        card.detail:SetPoint("BOTTOMLEFT",39,5)
        card.detail:SetWidth(105)
        card.detail:SetWordWrap(false)
        card.detail:SetJustifyH("LEFT")
        card._tooltipFn=function(tip) describe(card,tip,false) end
        card:SetScript("OnClick",function(self)
            if self:IsEnabled() then onSelect(group) end
        end)

        local icon=UI.MakeIconBox(card._content,30)
        card.iconButton=icon
        icon:SetPoint("LEFT",4,0)
        local hover=icon:CreateTexture(nil,"HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1,1,1,0.18)
        icon:SetScript("OnClick",function(self)
            if self:IsEnabled() then onActivate(group) end
        end)
        icon:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            describe(card,GameTooltip,true)
            GameTooltip:Show()
        end)
        icon:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    return cards
end

function S.RenderTalentCards(cards,infos,selected,active)
    for i,card in ipairs(cards) do
        local info,binding=infos[i],S.Saved("group:"..i)
        local available=info.available==true
        card.info,card.active=info,i==active
        card:SetEnabled(available)
        card:SetKind(i==selected and "primary" or "subtle")
        card.iconButton:SetEnabled(available)
        card.iconButton:SetItem(nil,nil,info.icon,nil,not available)
        card.current:SetShown(card.active)
        card.title=("天赋 %d · %s"):format(i,info.name)
        card.label:SetWidth(0)
        card.label:SetText(card.title)
        local width=card.active and 78 or 105
        if card.label:GetStringWidth()>width then card.label:SetText(i.." · "..info.name) end
        card.label:SetWidth(width)
        if not available then
            card.detail:SetText("暂不可用")
            card.detail:SetTextColor(0.5,0.57,0.66)
        elseif binding then
            local enabled=binding.enabled==true
            card.detail:SetText((enabled and "已启用 · " or "停用 · ")..(binding.label or binding.name or "穿戴快照"))
            if enabled then card.detail:SetTextColor(0.58,0.95,0.83)
            else card.detail:SetTextColor(1,0.81,0.52) end
        else
            card.detail:SetText(card.active and "当前穿戴 · 待保存" or "点击编辑配装")
            card.detail:SetTextColor(0.78,0.84,0.92)
        end
    end
end
