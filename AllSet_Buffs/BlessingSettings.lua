local _,B=...
local G,UI,P=AllSetCore,AllSetCore.UI,B.Blessings
local labels={might="力量",wisdom="智慧",kings="王者",skip="跳过"}
local order={"might","wisdom","kings","skip"}
local status={missing="|cffffab58缺失|r",soon="|cffffce5a临期|r",ready="|cff68e3b5已覆盖|r",
    skip="跳过",unknown="无法读取",dead="已死亡",offline="离线",far="距离过远",unlearned="尚未学会"}
local limit=8
local function redraw()
    if B.running then B.Invalidate() else B.RefreshSettings() end
end

function P.BuildSettings(parent,label,button,protect)
    local f=CreateFrame("Frame",nil,parent)
    P.panel=f
    f:SetPoint("TOPLEFT",0,-48)
    f:SetPoint("BOTTOMRIGHT")
    local bar=UI.MakeGlassCard(f)
    bar:SetPoint("TOPLEFT");bar:SetPoint("TOPRIGHT");bar:SetHeight(42)
    local function option(x,key,title)
        label(bar,x,13,12,title)
        local sw=UI.MakeSwitch(bar,protect(function(on)
            P.Config()[key]=on
            redraw()
        end))
        sw:SetPoint("TOPLEFT",x+78,-12)
        f[key]=sw
    end
    option(14,"enabled","显示祝福条")
    option(145,"preferGreater","优先强效")
    option(276,"pinned","补齐后保留")
    f.summary=label(bar,417,13,12)
    f.summary:SetPoint("TOPRIGHT",-14,-13)
    f.summary:SetJustifyH("RIGHT")

    local left=UI.MakeGlassCard(f)
    left:SetPoint("TOPLEFT",0,-51);left:SetPoint("BOTTOMLEFT")
    left:SetWidth(398)
    UI.MakeSectionTitle(left,15,-14,"职业默认")
    label(left,14,39,11,"按职业分配，队员的单独设置优先。",true)
    f.classes={}
    for i,class in ipairs(P.classes) do
        local y=62+(i-1)*36
        local row={}
        f.classes[class]=row
        row.name=label(left,14,y+6,13,P.names[class])
        local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if color then row.name:SetTextColor(color.r,color.g,color.b) end
        row.count=label(left,82,y+7,11,"",true)
        for j,key in ipairs(order) do
            row[key]=button(left,117+(j-1)*67,y,63,labels[key],protect(function()
                P.Assign(class,key)
            end))
        end
    end
    label(left,14,392,11,"同职业至少两人待补且分配一致时才考虑强效。",true)

    local right=UI.MakeGlassCard(f)
    right:SetPoint("TOPLEFT",left,"TOPRIGHT",10,0);right:SetPoint("BOTTOMRIGHT")
    UI.MakeSectionTitle(right,15,-14,"队员分配")
    f.detail=label(right,145,15,11,"",true)
    f.detail:SetPoint("TOPRIGHT",-16,-15)
    f.detail:SetJustifyH("RIGHT")
    label(right,16,43,11,"队员",true)
    label(right,151,43,11,"职业",true)
    label(right,233,43,11,"状态",true)
    local h=label(right,0,0,11,"本机负责",true)
    h:ClearAllPoints();h:SetPoint("TOPRIGHT",-44,-43)
    f.page=1
    local function turn(n)
        f.page=f.page+n
        P.RefreshSettings()
    end
    right:EnableMouseWheel(true)
    right:SetScript("OnMouseWheel",function(_,v) turn(v<0 and 1 or -1) end)
    f.members={}
    for i=1,limit do
        local line=CreateFrame("Frame",nil,right)
        f.members[i]=line
        local y=62+(i-1)*39
        line:SetPoint("TOPLEFT",9,-y);line:SetPoint("TOPRIGHT",-9,-y);line:SetHeight(37)
        local bg=line:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints();bg:SetColorTexture(.63,.79,.97,i%2==1 and .066 or .022)
        line.name=label(line,7,5,12);line.name:SetWidth(128)
        line.active=label(line,7,21,10,"",true);line.active:SetWidth(128)
        line.class=label(line,142,12,12)
        line.state=label(line,224,12,12)
        local pick=UI.AddChevron(UI.MakeButton(line,116,25,"跟随","default"))
        line.choice=pick
        pick:SetPoint("RIGHT",-6,0)
        pick:SetScript("OnClick",protect(function()
            local member=line.data
            local function entry(text,value)
                return {text=text,checked=member.override==value,onClick=protect(function()
                    P.Assign(member.guid,value,true)
                end)}
            end
            local options={entry("跟随职业 · "..labels[P.Default(member.class)],nil)}
            for _,key in ipairs(order) do options[#options+1]=entry(labels[key],key) end
            UI.ShowDropdown(pick,options,195,"TOPLEFT")
        end))
    end
    f.pageText=UI.MakeLabel(right,12)
    f.pageText:SetPoint("BOTTOMRIGHT",-54,16)
    f.prev=UI.MakeButton(right,29,24,"<","subtle")
    f.prev:SetPoint("BOTTOMRIGHT",-107,10)
    f.prev:SetScript("OnClick",function() turn(-1) end)
    f.next=UI.MakeButton(right,29,24,">","subtle")
    f.next:SetPoint("BOTTOMRIGHT",-12,10)
    f.next:SetScript("OnClick",function() turn(1) end)
    local foot=UI.MakeLabel(right,11,.68,.77,.87)
    foot:SetPoint("BOTTOMLEFT",16,17);foot:SetPoint("BOTTOMRIGHT",-142,17)
    foot:SetJustifyH("LEFT");foot:SetWordWrap(false)
    foot:SetText("点击悬浮条补祝福，数字为待补人数。")
end

function P.RefreshSettings()
    local f=P.panel
    local plan=P.Survey()
    if not plan then return end
    f.enabled:SetChecked(P.Enabled(),false)
    f.preferGreater:SetChecked(plan.config.preferGreater~=false,false)
    f.pinned:SetChecked(plan.config.pinned==true,false)
    local reagent=plan.free and "免材料" or "王者印记 ×"..plan.symbols
    f.summary:SetText(("待补   力量 %d    智慧 %d    王者 %d     ·     %s"):format(
        plan.might.due,plan.wisdom.due,plan.kings.due,reagent))
    for _,class in ipairs(P.classes) do
        local row=f.classes[class]
        row.count:SetText("×"..#(plan.groups[class] or {}))
        for _,key in ipairs(order) do
            row[key]:SetKind(P.Default(class,plan)==key and "primary" or "subtle")
        end
    end
    local n=#plan.members
    local pages=math.max(1,math.ceil(n/limit))
    f.page=math.max(1,math.min(f.page,pages))
    f.detail:SetText(("共 %d 人 · 其他骑士同类祝福也计入覆盖"):format(n))
    f.pageText:SetText(f.page.." / "..pages)
    f.prev:SetEnabled(f.page>1);f.next:SetEnabled(f.page<pages)
    for index,line in ipairs(f.members) do
        local m=plan.members[(f.page-1)*limit+index]
        line.data=m
        line:SetShown(m~=nil)
        if m then
            line.name:SetText(m.name)
            line.active:SetText(m.active and ("已有 "..m.active) or (m.unit=="player" and "自己" or "—"))
            line.class:SetText(P.names[m.class] or m.class)
            line.state:SetText(status[m.status] or "—")
            line.choice.label:SetText((m.override and "单独 · " or "跟随 · ")..labels[m.key])
            line.choice:SetKind(m.override and "primary" or "default")
        end
    end
end
