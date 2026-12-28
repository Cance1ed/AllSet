local _,B=...
local G,UI,P=AllSetCore,AllSetCore.UI,B.Blessings
local labels={might="力量",wisdom="智慧",kings="王者",skip="跳过"}
local order={"might","wisdom","kings","skip"}
local status={missing="|cffffab58缺失|r",soon="|cffffce5a临期|r",ready="|cff68e3b5已覆盖|r",upgrade="|cffffd968可升强效|r",
    skip="跳过",unknown="无法读取",dead="已死亡",offline="离线",far="距离过远",unlearned="尚未学会"}
local limit=8

-- The hover panel is read-only. Its rows use the last roster survey and
-- never register actions, change assignments, or re-query other units.
local hover,owner,tick
local function buildCoverage()
    local f=CreateFrame("Frame","AllSetBlessingCoverage",UIParent)
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    f:EnableMouse(false)
    f:SetWidth(332)
    UI.RegisterSurface(f,"compact",{alpha=.98})
    local function line(y,size)
        local t=UI.MakeLabel(f,size)
        t:SetPoint("TOPLEFT",12,-y)
        t:SetPoint("TOPRIGHT",-12,-y)
        t:SetWordWrap(false)
        t:SetJustifyH("LEFT")
        return t
    end
    f.title=line(11,14)
    UI.RegisterTitle(f.title)
    f.total=UI.MakeLabel(f,13,.55,.94,1)
    f.total:SetPoint("TOPRIGHT",-12,-12)
    f.assignment=line(34,12)
    f.note=line(53,11)
    f.note:SetTextColor(.72,.80,.9)
    f.tiles={}
    for i=1,#P.classes do
        local tile=CreateFrame("Frame",nil,f)
        f.tiles[i]=tile
        tile:EnableMouse(false)
        tile:SetSize(100,46)
        tile:SetPoint("TOPLEFT",11+104*((i-1)%3),-74-50*math.floor((i-1)/3))
        local bg=tile:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.55,.75,1,.08)
        tile.edge=tile:CreateTexture(nil,"BORDER")
        tile.edge:SetPoint("LEFT",4,0)
        tile.edge:SetSize(39,39)
        tile.icon=tile:CreateTexture(nil,"ARTWORK")
        tile.icon:SetPoint("CENTER",tile.edge)
        tile.icon:SetSize(36,36)
        tile.icon:SetTexCoord(.08,.92,.08,.92)
        local shade=tile:CreateTexture(nil,"OVERLAY")
        shade:SetPoint("BOTTOMLEFT",tile.icon)
        shade:SetPoint("BOTTOMRIGHT",tile.icon)
        shade:SetHeight(16)
        shade:SetColorTexture(0,0,0,.72)
        tile.timer=UI.MakeLabel(tile,11)
        tile.timer:SetPoint("BOTTOM",tile.icon,0,2)
        tile.name=UI.MakeLabel(tile,12)
        tile.name:SetPoint("TOPLEFT",49,-8)
        tile.count=UI.MakeLabel(tile,11)
        tile.count:SetPoint("BOTTOMLEFT",49,8)
    end
    f.nextTarget=UI.MakeLabel(f,12)
    f.nextTarget:SetPoint("BOTTOMLEFT",12,33)
    f.nextTarget:SetPoint("BOTTOMRIGHT",-12,33)
    f.nextTarget:SetWordWrap(false)
    f.nextTarget:SetJustifyH("LEFT")
    f.footer=UI.MakeLabel(f,11,.71,.83,.96)
    f.footer:SetPoint("BOTTOMLEFT",12,12)
    return f
end

function P.HideCoverage(cell)
    if not owner or (cell and owner~=cell) then return end
    owner=nil
    if tick then tick:Cancel();tick=nil end
    hover:Hide()
end

local function updateTime()
    tick=nil
    P.RefreshCoverage()
end

function P.RefreshCoverage()
    if not owner then return end
    local r=owner.row
    if not r or not r.bless or not P.last or InCombatLockdown() then P.HideCoverage();return end
    local data=P.Coverage(P.last,r.bless)
    local f=hover
    f:SetHeight(129+50*math.ceil(#data.classes/3))
    f.title:SetText(r.label.."祝福")
    f.total:SetText(("实际覆盖  %d / %d"):format(data.covered,data.total))
    f.assignment:SetText(r.total==0 and "未分配给我" or ("我负责 %d 人  ·  待补 %d 人"):format(r.total,r.count))
    f.note:SetText("按职业显示最短剩余时间，含其他骑士"..(data.unknown>0 and (" · %d 人未知"):format(data.unknown) or ""))
    for i,tile in ipairs(f.tiles) do
        local row=data.classes[i]
        tile:SetShown(row~=nil)
        if row then
            local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
            tile.name:SetText(P.names[row.class])
            tile.name:SetTextColor(color and color.r or 1,color and color.g or 1,color and color.b or 1)
            tile.icon:SetTexture(B.Icon({iconSpell=row.spell or r.iconSpell}))
            tile.icon:SetDesaturated(row.covered==0)
            local label=row.remaining and B.Time(row.remaining)
                or (row.covered>0 and "生效" or row.missing>0 and "缺失" or "未知")
            tile.timer:SetText(label)
            tile.count:SetText(("%d/%d%s"):format(row.covered,row.total,row.unknown>0 and " ?" or ""))
            local a,b,c=.35,.9,.69
            if row.missing>0 then a,b,c=1,.54,.34
            elseif row.soon then a,b,c=1,.78,.29
            elseif row.unknown>0 then a,b,c=.65,.72,.83 end
            tile.edge:SetColorTexture(a,b,c,1)
            tile.count:SetTextColor(a,b,c)
        end
    end
    local info
    if r.unit then
        local class=P.names[r.class] or r.class
        if r.isGreater then
            info=("%s强效%s祝福 · 全体%s · %s"):format(r.upgrade and "升级为" or "",r.label,class,r.name)
        else
            info=("单体 · %s · %s · %s"):format(r.singleReason or r.label,class,r.name)
        end
    elseif r.total==0 then info="右键可调整本机分配"
    elseif not r.learned then info="尚未学会该祝福"
    elseif r.count>0 then info="当前没有可施放的目标"
    else info="已补齐负责的祝福" end
    f.nextTarget:SetText(info)
    f.footer:SetText((r.free and "已免材料" or "王者印记 ×"..r.symbols).."  ·  左键补祝福  ·  右键分配")
    if not tick and C_Timer and C_Timer.NewTimer then tick=C_Timer.NewTimer(1,updateTime) end
end

function P.ShowCoverage(cell)
    if InCombatLockdown() or not P.last then return end
    if not hover then hover=buildCoverage() end
    owner=cell
    local cells=cell.blessingBar.cells
    local right=cells[#P.order]
    local edge=right:GetRight()
    hover:ClearAllPoints()
    if edge and edge+hover:GetWidth()+10>UIParent:GetWidth() then
        hover:SetPoint("TOPRIGHT",cells[1],"TOPLEFT",-9,0)
    else
        hover:SetPoint("TOPLEFT",right,"TOPRIGHT",9,0)
    end
    P.RefreshCoverage()
    if owner then hover:Show() end
end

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
    label(left,14,392,11,"优先强效时，同职业分配一致即可升级普通祝福。",true)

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
    foot:SetText("「强」表示整职业施放，数字含待升级人数。")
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
