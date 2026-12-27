local _,B=...
local G,UI,D=AllSetCore,AllSetCore.UI,B.Debuffs
local scopeNames={instances="五人本和团本",raid="仅团本",all="所有场景"}
local controls,more={},false

-- Target effects are saved per character, separately from each supply pack.
function D.BuildSettings(parent,label,button,protect)
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOPLEFT",0,-48)
    f:SetPoint("BOTTOMRIGHT")
    f.controls=controls
    D.panel=f
    f:HookScript("OnHide",function() if D.unlocked then D.Unlock(false) end end)

    local left=UI.MakeGlassCard(f)
    left:SetPoint("TOPLEFT");left:SetPoint("BOTTOMLEFT");left:SetWidth(306)
    UI.MakeSectionTitle(left,16,-14,"目标减益条")
    local sample=CreateFrame("Frame",nil,left)
    sample:SetPoint("TOPLEFT",12,-37);sample:SetPoint("TOPRIGHT",-12,-37);sample:SetHeight(50)
    controls.preview=sample
    label(left,16,105,11,"灰色图标表示缺失，生效后显示时间和层数。",true)

    local function toggle(key,y,name)
        label(left,16,y+4,13,name)
        local sw=UI.MakeSwitch(left,protect(function(on)
            D.Config()[key]=on
            D.Apply()
            if key=="enabled" and on then B.BeginPositioning("debuffs") end
        end))
        sw:SetPoint("TOPRIGHT",-17,-y)
        controls[key]=sw
    end
    local function dropdown(key,y,title,list,format)
        label(left,16,y+6,13,title)
        local b=UI.AddChevron(button(left,138,y,150,"",protect(function(self)
            local options={}
            for _,value in ipairs(list) do
                options[#options+1]={text=format(value),checked=controls[key].current==value,onClick=protect(function()
                    D.Config()[key]=value
                    D.Apply()
                end)}
            end
            UI.ShowDropdown(self,options,182,"TOPLEFT")
        end)))
        controls[key]=b
        b.formatValue=format
    end
    toggle("enabled",134,"显示目标减益")
    toggle("labels",166,"显示效果名称")
    dropdown("scope",198,"显示范围",{"instances","raid","all"},function(k) return scopeNames[k] end)
    dropdown("size",230,"图标大小",{24,28,32,36,40,44,48},function(n) return n.." px" end)
    dropdown("cols",262,"每行图标",{4,5,6,8,10,12},function(n) return n.." 个" end)
    dropdown("gap",294,"图标间距",B.gaps,function(n) return n.." px" end)
    B.HighlightControls(left,controls,326,true)
    controls.unlock=button(left,16,363,133,"预览并调整位置",protect(function()
        B.BeginPositioning("debuffs",true)
    end))
    controls.reset=button(left,155,363,133,"重置位置",protect(function()
        local cfg=D.Config()
        cfg.x,cfg.y,cfg.positioned=nil,nil,nil
        D.Apply()
    end))
    label(left,16,401,11,"仅监控当前存活、可攻击的目标。",true)
    label(left,16,421,11,"不占用 Alt 点击条，不会自动施放技能。",true)

    local right=UI.MakeGlassCard(f)
    right:SetPoint("TOPLEFT",left,"TOPRIGHT",10,0)
    right:SetPoint("BOTTOMRIGHT")
    controls.common=button(right,14,12,94,"常用 10 组",function() more=false;D.RefreshSettings() end)
    controls.more=button(right,114,12,94,"更多 14 组",function() more=true;D.RefreshSettings() end)
    controls.defaults=UI.MakeButton(right,104,25,"恢复常用项","subtle")
    controls.defaults:SetPoint("TOPRIGHT",-15,-12)
    controls.defaults:SetScript("OnClick",protect(function()
        D.Config().picks={}
        more=false
        D.Apply()
    end))
    controls.count=label(right,219,18,12,"",true)
    local entries={}
    controls.entries=entries
    for i,e in ipairs(D.effects) do
        local j=i<=10 and i-1 or i-11
        local row=CreateFrame("Button",nil,right)
        entries[i]=row
        local y=-54-math.floor(j/2)*50
        if j%2==0 then
            row:SetPoint("TOPLEFT",10,y)
            row:SetPoint("TOPRIGHT",right,"TOP",-3,y)
        else
            row:SetPoint("TOPLEFT",right,"TOP",3,y)
            row:SetPoint("TOPRIGHT",-10,y)
        end
        row:SetHeight(46)
        local bg=row:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.6,.76,.94,math.floor(j/2)%2==0 and .065 or .023)
        row.icon=B.ListIcon(row)
        row.icon:SetTexture(e.icon)
        label(row,48,6,13,e.label)
        local desc=label(row,48,26,11,e.description,true)
        desc:SetPoint("TOPRIGHT",-53,-26)
        local sw=UI.MakeSwitch(row,protect(function(on)
            if D.SetEffect(e.key,on) then D.Apply() end
        end))
        sw:SetPoint("RIGHT",-9,0)
        controls[e.key]=sw
        row:SetScript("OnClick",function() sw:Click() end)
        row:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(e.label,1,.85,.45)
            GameTooltip:AddLine(e.description,.85,.9,1,true)
            GameTooltip:AddLine("任一队员施加的同组效果均计入。",.64,.77,.9)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    local foot=UI.MakeLabel(right,11,.69,.78,.88)
    foot:SetPoint("BOTTOMLEFT",14,17)
    foot:SetPoint("BOTTOMRIGHT",-14,17)
    foot:SetWordWrap(false)
    foot:SetJustifyH("LEFT")
    foot:SetText("同组取剩余时间最长的一项。兼容模式下问号表示暂时无法读取。")
end

function D.RefreshSettings()
    local c,cfg=controls,D.Config()
    local locked=InCombatLockdown()
    local chosen=D.Selected()
    local selected={}
    for _,e in ipairs(chosen) do selected[e.key]=true end
    c.common:SetKind(more and "subtle" or "primary")
    c.more:SetKind(more and "primary" or "subtle")
    c.count:SetText(("已选 %d / %d"):format(#chosen,#D.effects))
    c.enabled:SetChecked(cfg.enabled~=false,false)
    c.labels:SetChecked(cfg.labels~=false,false)
    for key,value in pairs({scope=cfg.scope or "instances",size=cfg.size or 32,cols=cfg.cols or 10,gap=cfg.gap or 2}) do
        c[key].current=value
        c[key].label:SetText(c[key].formatValue(value))
    end
    c.refreshStyle()
    D.Preview(c.preview)
    B.UpdatePositionButton(c.unlock,cfg,#chosen>0 and cfg.enabled~=false and G.IsModuleEnabled("buffs"))
    for _,key in ipairs({"enabled","labels","scope","size","cols","gap","defaults","reset"}) do
        c[key]:SetEnabled(not locked)
    end
    for i,e in ipairs(D.effects) do
        c.entries[i]:SetShown(e.default~=more)
        c.entries[i]:SetEnabled(not locked)
        c.entries[i].icon:SetDesaturated(not selected[e.key])
        c[e.key]:SetChecked(selected[e.key]==true,false)
        c[e.key]:SetEnabled(not locked)
    end
end
