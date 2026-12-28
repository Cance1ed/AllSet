local _,B=...
local G,R=AllSetCore,B.Raid
local UI=G.UI
R.audit,R.cd={},{}
local colors={ok="65E6BB",ready="65E6BB",soon="FFD368",estimate="FFD368",missing="FF826D",cooling="88D3FF"}
local states={ok="已有",ready="就绪",soon="临期",missing="缺失",offline="离线",dead="死亡",far="距离过远",eating="进食中",
    unknown="未知",paused="暂停",cooling="冷却",estimate="预估"}
local sources={self="本人",sync="队友同步",cast="施法推算"}
local function color(state,t) return "|cff"..(colors[state] or "ADBCCD")..tostring(t).."|r" end
local function player(m)
    local c=RAID_CLASS_COLORS and m.class and RAID_CLASS_COLORS[m.class]
    if not c then return m.name end
    return ("|cff%02x%02x%02x%s|r"):format(c.r*255,c.g*255,c.b*255,m.name)
end
local function timeLabel(left)
    if not left or left<=0 then return "" end
    left=math.ceil(left)
    return ("%d:%02d"):format(math.floor(left/60),left%60)
end
local function auraName(id)
    return R.Read(C_Spell and C_Spell.GetSpellName or GetSpellInfo,id) or ("法术 "..id)
end
local function auditTip(owner,r)
    if not r or not (r.missingText or r.effects or r.equivalent) then return end
    local t=GameTooltip
    t:SetOwner(owner,"ANCHOR_RIGHT")
    t:SetText(player(r.member))
    if r.missingText then
        for _,entry in ipairs({{"missing",r.missingText},{"soon",r.soonText},{"unknown",r.unknownText}}) do
            if entry[2]~="" then t:AddLine(color(entry[1],states[entry[1]]).."  "..entry[2],1,1,1,true) end
        end
        if r.state=="ok" then t:AddLine("所选项目均已覆盖") end
    elseif r.effects then
        local warn=B.Threshold()
        for _,effect in ipairs(r.effects) do
            local left=effect.left
            local text=left and color(left<=warn and "soon" or "ok",timeLabel(left)) or "时间未提供"
            t:AddDoubleLine(auraName(effect.id),text)
        end
        if r.partial then t:AddLine("部分光环不可读，仅列出已确认的增益。") end
    else
        t:AddLine("未检测到属性卷轴。")
        if r.equivalent~="" then t:AddLine("其他增益已达到 IV 级卷轴的数值  "..r.equivalent,1,1,1,true) end
    end
    t:Show()
end
local function line(p,x,y,w,text,size)
    local l=UI.MakeLabel(p,size or 12)
    l:SetPoint("TOPLEFT",x,-y);l:SetWidth(w);l:SetJustifyH("LEFT");l:SetWordWrap(false);l:SetText(text or "")
    return l
end
local function btn(p,x,y,w,text,action)
    local b=UI.MakeButton(p,w,25,text,"default")
    b:SetPoint("TOPLEFT",x,-y);b:SetScript("OnClick",action)
    return b
end
local function switch(p,x,title,key)
    line(p,x,15,116,title)
    local b=UI.MakeSwitch(p,function(on)
        R.Config()[key]=on
        if key=="sync" then R.PauseCooldowns() end
        R.Apply()
        R.Refresh(true)
    end)
    b:SetPoint("TOPLEFT",x+112,-13)
    p[key]=b
end
local function tip(owner,entry)
    if not entry then return end
    local t=GameTooltip
    t:SetOwner(owner,"ANCHOR_RIGHT")
    t:SetText(entry.def.label,1,.84,.36)
    if entry.detail then
        if entry.def.hint then t:AddLine(entry.def.hint,.8,.86,.95,true) end
        if not entry.enabled then t:AddLine("仅供查看，未计入成员总览。") end
        for _,key in ipairs({"missing","soon","ok","eating","unknown","offline","dead","far"}) do
            local names={}
            for _,r in ipairs(entry.detail) do
                if r.state==key then names[#names+1]=player(r.member)..(r.left and " "..B.Time(r.left) or "") end
            end
            if #names>0 then t:AddLine(color(key,states[key]).."  "..table.concat(names,"、"),1,1,1,true) end
        end
    else
        for _,r in ipairs(entry.list) do
            local desc=states[r.state]..(r.left and " "..timeLabel(r.left) or "")
            t:AddDoubleLine(player(r.member),color(r.state,desc))
        end
        if #entry.list==0 then t:AddLine("当前队伍无可追踪成员") end
    end
    t:Show()
end
local function hover(b)
    b:SetScript("OnEnter",function(self) tip(self,self.entry) end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local function page(f,side,step)
    f[side]=math.max(1,(f[side] or 1)+step)
    R.Refresh()
end
local function pager(f,parent,side)
    local prev=btn(parent,14,0,32,"<",function()page(f,side,-1)end)
    local nextPage=btn(parent,14,0,32,">",function()page(f,side,1)end)
    prev:ClearAllPoints();prev:SetPoint("BOTTOMRIGHT",-92,12)
    nextPage:ClearAllPoints();nextPage:SetPoint("BOTTOMRIGHT",-12,12)
    local msg=UI.MakeLabel(parent,11)
    msg:SetPoint("CENTER",prev,"RIGHT",24,0)
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel",function(_,d)page(f,side,d>0 and -1 or 1)end)
    return function(count,per)
        local last=math.max(1,math.ceil(count/per))
        f[side]=math.min(f[side] or 1,last)
        prev:SetEnabled(f[side]>1);nextPage:SetEnabled(f[side]<last)
        msg:SetText(f[side].."/"..last)
        return (f[side]-1)*per
    end
end
local function className(m) return B.Blessings.names[m.class] or m.class or "未知" end
local function makePage(parent,isCD)
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOPLEFT",0,-48);f:SetPoint("BOTTOMRIGHT")
    f.leftPage,f.rightPage=1,1
    local top=UI.MakeGlassCard(f)
    top:SetPoint("TOPLEFT");top:SetPoint("TOPRIGHT");top:SetHeight(42)
    if isCD then
        switch(top,14,"技能悬浮条","hud")
        switch(top,176,"队内同步冷却","sync")
        f.hud,f.sync=top.hud,top.sync
        btn(top,338,9,86,"重置位置",function()
            R.Config().skillsPos=nil
            if R.hud then R.Place(R.hud) end
        end)
    else
        switch(top,14,"就位确认时弹出","auto")
        f.auto=top.auto
        btn(top,178,9,82,"预览检查",function()R.ShowReady(true)end)
        btn(top,268,9,76,"刷新",function()R.UpdateTeam();R.Refresh(true)end)
        btn(top,352,9,86,"重置位置",function()
            R.Config().checkPos=nil
            if R.popup then R.Place(R.popup) end
        end)
    end
    f.summary=line(top,453,15,400,"",12)
    f.summary:SetPoint("TOPRIGHT",-12,-15);f.summary:SetJustifyH("RIGHT")
    local left,right=UI.MakeGlassCard(f),UI.MakeGlassCard(f)
    left:SetPoint("TOPLEFT",0,-52);left:SetPoint("BOTTOMLEFT");left:SetWidth(350)
    right:SetPoint("TOPLEFT",left,"TOPRIGHT",10,0);right:SetPoint("BOTTOMRIGHT")
    f.leftPager=pager(f,left,"leftPage");f.rightPager=pager(f,right,"rightPage")
    UI.MakeSectionTitle(left,14,-14,isCD and "技能选择" or "检查项目")
    line(left,158,15,176,isCD and "就绪 / 追踪      启用" or "覆盖 / 适用      启用",11):SetJustifyH("RIGHT")
    f.rows={}
    for i=1,9 do
        local row=UI.MakeButton(left,282,30,"","subtle")
        row:SetPoint("TOPLEFT",10,-40-(i-1)*33)
        row.icon=row:CreateTexture(nil,"ARTWORK")
        row.icon:SetSize(23,23);row.icon:SetPoint("LEFT",5,0);row.icon:SetTexCoord(.07,.93,.07,.93)
        row.title=line(row,34,8,164,"",12)
        row.value=line(row,196,8,78,"",12);row.value:SetJustifyH("RIGHT")
        row:SetScript("OnClick",function(self,which)
            if not self.entry then return end
            local d=self.entry.def
            if which=="RightButton" and d.custom then R.RemoveCheck(d.custom);f.selected=nil
            else f.selected=d.key or d.id end
            f.rightPage=1;R.Refresh()
        end)
        row:RegisterForClicks("LeftButtonUp","RightButtonUp")
        hover(row)
        row.switch=UI.MakeSwitch(left,function(on)
            local d=row.entry.def
            if isCD then R.Config().skills[d.id]=on else R.Config().checks[d.key]=on end
            R.Refresh()
        end)
        row.switch:SetPoint("LEFT",row,"RIGHT",11,0)
        f.rows[i]=row
    end
    if isCD then
        btn(left,12,344,76,"全部技能",function()f.selected=nil;f.rightPage=1;R.Refresh()end)
        f.view=btn(left,96,344,104,"只看冷却",function()f.only=not f.only;f.rightPage=1;R.Refresh()end)
        line(left,12,389,197,"滚轮翻页 · 按职业和技能筛选",11)
    else
        f.input=UI.MakeGlassInput(left,"额外增益法术 ID")
        f.input:SetPoint("TOPLEFT",12,-344);f.input:SetSize(179,25)
        btn(left,198,344,68,"添加",function()
            local id=tonumber(f.input:GetText())
            if not R.AddCheck(id) then G.Toast("请输入有效且未添加的法术 ID，最多自定义 12 项。","warn");return end
            f.input:SetText("");f.input:ClearFocus()
            f.selected="custom"..id;f.leftPage=math.ceil(#R.Checks()/9);f.rightPage=1;R.Refresh(true)
        end)
        line(left,12,389,197,"滚轮翻页 · 右键移除自定义项",11)
    end
    f.title=line(right,14,15,isCD and 285 or 224,"",14)
    UI.RegisterTitle(f.title)
    if not isCD then
        f.overview=btn(right,0,0,84,"成员总览",function()
            f.selected=nil;f.rightPage=1;R.Refresh()
        end)
        f.overview:ClearAllPoints();f.overview:SetPoint("TOPRIGHT",-212,-10)
        f.filters={}
        local function filter(key,label,x,w)
            local b=btn(right,0,0,w,label,function()
                if f.filtering==key then f.filtering=nil else f.filtering=key end
                f.rightPage=1;R.Refresh()
            end)
            b:ClearAllPoints();b:SetPoint("TOPRIGHT",x,-10)
            f.filters[key]=b
        end
        filter("missing","缺失",-150,56)
        filter("soon","临期",-88,56)
        filter("unknown","未确认",-12,70)
    else
        f.filter=btn(right,0,0,116,"隐藏未知",function()
            f.filtering=not f.filtering
            f.rightPage=1;R.Refresh()
        end)
        f.filter:ClearAllPoints();f.filter:SetPoint("TOPRIGHT",-12,-10)
    end
    f.items={}
    for i=1,11 do
        local b=CreateFrame("Frame",nil,right)
        b:SetPoint("TOPLEFT",12,-46-(i-1)*30);b:SetPoint("TOPRIGHT",-12,-46-(i-1)*30);b:SetHeight(29)
        local bg=b:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints();bg:SetColorTexture(.58,.8,.94,i%2==1 and .07 or .025)
        b.name=line(b,9,8,149)
        b.spell=line(b,164,8,136)
        b.state=line(b,296,8,110)
        b.extra=UI.MakeLabel(b,12,.72,.83,.92);b.extra:SetPoint("RIGHT",-9,0);b.extra:SetJustifyH("RIGHT")
        b.extra:SetWordWrap(false)
        b.extra:SetPoint("LEFT",b.state,"RIGHT",2,0)
        b:EnableMouse(true)
        b:SetScript("OnEnter",function(self) auditTip(self,self.data) end)
        b:SetScript("OnLeave",function()GameTooltip:Hide()end)
        f.items[i]=b
    end
    f.empty=UI.MakeLabel(right,13,.7,.82,.94);f.empty:SetPoint("CENTER")
    f.foot=line(right,14,389,359,"",11)
    f:HookScript("OnShow",function() if R.Wake then R.Wake() end end)
    return f
end
function R.audit.BuildSettings(parent) R.audit.panel=makePage(parent,false) end
function R.cd.BuildSettings(parent) R.cd.panel=makePage(parent,true) end

local function stats(d,list)
    return list.bySkill[d] or {def=d,list={},ok=0,total=0,active=0}
end
local function fill(f,entries,list,isCD)
    local start=f.leftPager(#entries,9)
    for i,row in ipairs(f.rows) do
        local e=entries[start+i]
        row.entry=e
        row:SetShown(e~=nil);row.switch:SetShown(e~=nil)
        if e then
            local d=e.def
            local active=isCD and R.Tracking(d) or not isCD and e.enabled
            row.icon:SetTexture(R.Read(C_Spell and C_Spell.GetSpellTexture or GetSpellTexture,d.icon or d.id) or 134400)
            row.icon:SetDesaturated(not active)
            row:SetKind(f.selected==(d.key or d.id) and "primary" or "subtle")
            row.title:SetText((d.category and d.category.." · " or "")..d.label)
            row.value:SetText(isCD and not active and "关闭" or (e.ok.." / "..e.total))
            row.switch:SetChecked(active,false)
        end
    end
    start=f.rightPager(#list,11)
    for i,b in ipairs(f.items) do
        local r=list[start+i]
        b.data=r
        b:SetShown(r~=nil)
        if r then
            b.name:SetText(player(r.member))
            b.spell:SetWidth(isCD and 126 or 75)
            b.spell:SetText(isCD and r.skill.label or className(r.member))
            b.state:ClearAllPoints()
            b.state:SetPoint("TOPLEFT",isCD and 296 or 246,-8)
            local state=r.state
            local text=""
            if isCD then
                text=(sources[r.source] or "")..(r.left and r.left>0 and " "..timeLabel(r.left) or "")
            elseif r.missingText then
                if f.filtering=="soon" and r.hasSoon then state="soon"
                elseif f.filtering=="unknown" and r.state=="missing" then state="unknown" end
                text=state=="missing" and r.missingText or state=="soon" and r.soonText or r.unknownText
            elseif r.primary then
                text=(r.left and B.Time(r.left).."  " or "")..auraName(r.primary.id)
            elseif r.equivalent and r.equivalent~="" then
                text="同档增益  "..r.equivalent
            elseif r.left then
                text=B.Time(r.left)
            end
            local label=r.missingText and state=="missing" and ("缺 "..r.missing.." 项") or states[state]
            if r.count and (r.count>1 or r.partial) then label=label.." · "..r.count..(r.partial and "+" or "").." 种" end
            b.state:SetText(color(state,label))
            b.extra:SetText(text)
        end
    end
    f.empty:SetShown(#list==0)
end

local priority={missing=1,soon=2,eating=3,unknown=4,far=5,dead=6,offline=7,ok=8}
local function updateAudit(f,data)
    f.auto:SetChecked(R.Config().auto~=false,false)
    for key,b in pairs(f.filters) do b:SetKind(f.filtering==key and "primary" or "default") end
    f.foot:SetText("临期计入覆盖 · 未确认不计入缺失")
    if not data then
        f.title:SetText("团队检查");f.summary:SetText("战斗或数据受限 · 暂停检查")
        f.empty:SetText("脱战且数据可读后自动刷新")
        fill(f,{},{},false);return
    end
    local e=data.byKey[f.selected]
    if e and not e.enabled then f.foot:SetText("仅供查看 · 打开左侧开关后计入成员总览")
    elseif e and e.def.hint then f.foot:SetText("悬停成员查看全部增益和剩余时间 · 临期计入覆盖") end
    if f.filtering then f.foot:SetText("再次点击已选筛选项可显示全部成员") end
    f.overview:SetKind(e and "default" or "primary")
    f.title:SetText(e and (e.def.label.."  ·  "..e.ok.." / "..e.total.." 人") or "成员总览  ·  悬停查看全部缺口")
    f.summary:SetText(e and ("%d 人  ·  缺失 %d  ·  临期 %d  ·  未确认 %d"):format(#data.team,e.missing,e.soon,e.unknown)
        or ("%d 人  ·  齐全 %d  ·  有缺失 %d  ·  临期或未确认 %d"):format(#data.team,data.complete,data.incomplete,#data.team-data.complete-data.incomplete))
    local list={}
    for _,r in ipairs(e and e.detail or data.members) do
        if not f.filtering or r.state==f.filtering or (f.filtering=="soon" and r.hasSoon)
            or (f.filtering=="unknown" and (r.hasUnknown or r.state=="far" or r.state=="offline"
                or r.state=="dead" or r.state=="eating")) then list[#list+1]=r end
    end
    table.sort(list,function(a,b)
        if a.state~=b.state then return priority[a.state]<priority[b.state] end
        if a.missing~=b.missing then return a.missing>b.missing end
        if a.left~=b.left then return (a.left or math.huge)<(b.left or math.huge) end
        return a.member.name<b.member.name
    end)
    f.empty:SetText(f.filtering and "没有符合筛选条件的成员" or "当前无适用成员")
    fill(f,data,list,false)
end
local function updateCD(f,rows)
    f.hud:SetChecked(R.Config().hud==true,false)
    f.sync:SetChecked(R.Config().sync~=false,false)
    f.view.label:SetText(f.only and "显示所有" or "只看冷却")
    f.filter.label:SetText(f.filtering and "显示未知" or "隐藏未知")
    local entries,list={},{}
    for _,d in ipairs(R.skills) do entries[#entries+1]=stats(d,rows) end
    local active,ready,unknown=0,0,0
    for _,r in ipairs(rows) do
        local timed=r.state=="estimate" or r.state=="cooling"
        if timed then active=active+1 elseif r.state=="ready" then ready=ready+1 else unknown=unknown+1 end
        if (not f.selected or f.selected==r.skill.id) and (not f.only or timed)
            and (not f.filtering or r.state~="unknown") then list[#list+1]=r end
    end
    local skill=R.skillsByID[f.selected]
    f.title:SetText(skill and skill.label or "全队重要技能")
    f.summary:SetText(R.Paused() and "数据受限 · 暂停监控与同步" or ("就绪 %d  ·  冷却 %d  ·  未确认 %d"):format(ready,active,unknown))
    f.foot:SetText(R.Config().hud and #R.team<2 and "组队后自动显示技能悬浮条" or "预估来自可见施法 · 仅同步本人的技能和剩余秒数")
    f.empty:SetText("没有匹配的记录 · 左侧可选择技能")
    fill(f,entries,list,true)
end

local function floating(check)
    local f=UI.MakeGlassCard(UIParent,.97)
    f.key=check and "checkPos" or "skillsPos"
    f:SetFrameStrata("HIGH");f:SetSize(check and 334 or 288,80)
    f:SetMovable(true);f:SetClampedToScreen(true)
    local h=CreateFrame("Button",nil,f)
    h:SetPoint("TOPLEFT",6,-4);h:SetPoint("TOPRIGHT",-40,-4);h:SetHeight(26)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart",function() f:StartMoving() end)
    h:SetScript("OnDragStop",function()
        f:StopMovingOrSizing()
        local x,y=f:GetCenter()
        local cx,cy=UIParent:GetCenter()
        if x and y and cx and cy then R.Config()[f.key]={x=x-cx,y=y-cy} end
    end)
    local function details()
        if not InCombatLockdown() then G.OpenBuffPage(check and "audit" or "raidcd") end
    end
    h:SetScript("OnClick",details)
    f.title=line(h,6,6,242,"",13);UI.RegisterTitle(f.title)
    f.close=UI.MakeButton(f,25,22,"×","subtle")
    f.close:SetPoint("TOPRIGHT",-6,-6)
    f.close:SetScript("OnClick",function()
        if not check then R.Config().hud=false end
        f:Hide();R.Refresh()
    end)
    f.lines={}
    for i=1,9 do
        local row=CreateFrame("Button",nil,f)
        row:SetPoint("TOPLEFT",9,-34-(i-1)*24);row:SetPoint("TOPRIGHT",-9,-34-(i-1)*24);row:SetHeight(23)
        row.name=line(row,4,4,112,"",12)
        row.value=UI.MakeLabel(row,12);row.value:SetPoint("RIGHT",-4,0)
        row:SetScript("OnClick",function(self)
            if InCombatLockdown() or not self.entry then return end
            local section=check and R.audit or R.cd
            details()
            if section.panel then
                section.panel.selected=self.entry.def.key or self.entry.def.id
                if check then
                    section.panel.filtering=nil
                    for index,def in ipairs(R.Checks()) do
                        if def.key==section.panel.selected then section.panel.leftPage=math.ceil(index/9);break end
                    end
                end
                section.panel.rightPage=1
                R.Refresh()
            end
        end)
        hover(row)
        f.lines[i]=row
    end
    f.foot=line(f,13,36,check and 310 or 268,"",11)
    R.Place(f)
    return f
end
function R.Place(f)
    local p=R.Config()[f.key]
    f:ClearAllPoints()
    if p then f:SetPoint("CENTER",UIParent,"CENTER",p.x,p.y)
    elseif f.key=="checkPos" then f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",36,-125)
    else f:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-60,-245) end
end
local function draw(f,title,list,check,paused)
    f.title:SetText(title)
    local n=paused and 0 or math.min(#f.lines,#list)
    for i,b in ipairs(f.lines) do
        local e=i<=n and list[i] or nil
        b.entry=e;b:SetShown(e~=nil)
        if e then
            b.name:SetText(e.def.label)
            if check then
                b.value:SetText(("%d/%d  %s  %s  %s"):format(e.ok,e.total,color("missing","缺"..e.missing),
                    color("soon","临"..e.soon),color("unknown","未"..e.unknown)))
            else
                local soonest
                for _,r in ipairs(e.list) do if r.left and r.left>0 then soonest=r;break end end
                b.value:SetText(color("ready","就绪 "..e.ok).."/"..e.total.."  "..(soonest and
                    (soonest.state=="estimate" and "~" or "")..timeLabel(soonest.left) or color("unknown","未知 "..(e.total-e.ok))))
            end
        end
    end
    f:SetHeight(62+n*24)
    f.foot:ClearAllPoints();f.foot:SetPoint("BOTTOMLEFT",13,9)
    f.foot:SetText(paused and "数据受限，恢复后自动刷新" or (#list>n and ("另有 "..(#list-n).." 项 · 点击标题查看") or
        n==0 and "暂无可显示项目" or "拖动标题定位 · 悬停看名单 · 点击查看"))
end
function R.ShowReady(preview)
    if not G.IsModuleEnabled("buffs") or R.Paused(true) then return end
    R.UpdateTeam()
    if not preview and (#R.team<2 or R.Config().auto==false) then return end
    if not R.popup then R.popup=floating(true) end
    R.popup:Show()
    R.closeAt=GetTime()+(preview and 22 or 45)
    R.Refresh(true)
    R.Wake()
end
function R.OpenHUD()
    if not R.hud then R.hud=floating(false) end
    R.hud:Show()
end
local function visible(section)
    return section.panel and section.panel:IsVisible()
end
function R.ShowingCheck() return visible(R.audit) or (R.popup and R.popup:IsShown()) end
function R.ShowingSkills() return visible(R.cd) or (R.hud and R.hud:IsShown()) end
function R.Refresh(force)
    local team=R.team or R.Roster()
    if R.ShowingCheck() then
        local data=R.Audit(team,force)
        if visible(R.audit) then updateAudit(R.audit.panel,data) end
        if R.popup and R.popup:IsShown() then
            local list={}
            for _,e in ipairs(data or {}) do if e.enabled and e.total>0 then list[#list+1]=e end end
            draw(R.popup,data and ("团队检查  ·  齐全 "..data.complete.."/"..#team) or "团队检查",list,true,not data)
        end
    end
    if R.ShowingSkills() then
        local rows=R.CooldownRows(team)
        if visible(R.cd) then updateCD(R.cd.panel,rows) end
        if R.hud and R.hud:IsShown() then
            local list={}
            for _,d in ipairs(R.skills) do
                if R.Tracking(d) and team.classes[d.class] then
                    local e=stats(d,rows)
                    if e.total>0 then list[#list+1]=e end
                end
            end
            table.sort(list,function(a,b)
                if a.active~=b.active then return a.active>b.active end
                if a.ok~=b.ok then return a.ok>b.ok end
                return a.def.id<b.def.id
            end)
            draw(R.hud,"团队技能  ·  "..#team.." 人",list,false,R.Paused())
        end
    end
end
