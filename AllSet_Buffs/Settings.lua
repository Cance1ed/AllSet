local _,B=...
local G,UI=AllSetCore,AllSetCore.UI
local P=B.Blessings
local D=B.Debuffs
local V=B.WorldVoice
-- A client still using the previous TOC can keep the existing tabs usable
-- until it picks up the newly installed raid files.
local R=B.Raid and B.Raid.Apply and B.Raid or {audit={},cd={}}
local panel,c,tab,page
local tabs={"已追踪","消耗品","武器","职业","团队","战斗","自定义","更多"}
local pageSize=7
local function optionsFor(key)
    if key=="always" or key=="stockOnly" or key=="threshold" or key=="team" then return B.Options() end
    return B.DB()
end

local function label(p,x,y,size,text,muted)
    local f=muted and UI.MakeLabel(p,size,.68,.76,.84) or UI.MakeLabel(p,size)
    f:SetPoint("TOPLEFT",x,-y)
    f:SetText(text or "")
    f:SetJustifyH("LEFT")
    f:SetWordWrap(false)
    return f
end
local function button(p,x,y,w,name,fn)
    local b=UI.MakeButton(p,w,25,name,"default")
    b:SetPoint("TOPLEFT",x,-y)
    b:SetScript("OnClick",fn)
    return b
end
local function protect(fn)
    return function(...)
        if InCombatLockdown() then G.Toast("脱战后可调整增益管理。","warn");B.RefreshSettings();return end
        fn(...)
        B.RefreshSettings()
    end
end
local function update()
    if B.running then B.Invalidate() end
end

-- Only an explicit settings action starts placement. Login, profile changes
-- and combat refreshes also call ApplyEnabled and must never open a guide.
local function needsPosition(cfg)
    return not cfg.positioned and cfg.x==nil and cfg.y==nil
end

function B.UpdatePositionButton(btn,cfg,active)
    local ready=active and not InCombatLockdown()
    btn:SetEnabled(ready)
    btn:SetKind(ready and needsPosition(cfg) and "primary" or "default")
end

local function positionGuide()
    if B.positionGuide then return B.positionGuide end
    local guide=UI.MakeGlassCard(UIParent,.98)
    guide:SetFrameStrata("DIALOG")
    guide:SetSize(414,44)
    guide:SetPoint("TOP",UIParent,"TOP",0,-65)
    guide:SetClampedToScreen(true)
    label(guide,15,15,13,"位置预览 · 左键拖动标题条，右键锁定")
    guide.done=UI.MakeButton(guide,110,26,"锁定并返回","primary")
    guide.done:SetPoint("RIGHT",-10,0)
    guide.done:SetScript("OnClick",function() B.LockPosition() end)
    guide:SetScript("OnEvent",function() B.LockPosition(nil,true) end)
    AllSetWindow:HookScript("OnShow",function()
        if guide:IsShown() then B.LockPosition(nil,true) end
    end)
    B.positionGuide=guide
    return guide
end

function B.BeginPositioning(which,manual)
    if InCombatLockdown() or not G.IsModuleEnabled("buffs") or not AllSetWindow or not AllSetWindow:IsShown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        if manual then G.Toast("复活后可调整提醒位置。","warn") end
        return
    end
    local cfg,target=B.DB(),D.Config()
    local personal=which~="debuffs" and B.running and (manual or needsPosition(cfg))
    local debuffs=which~="personal" and target.enabled~=false and (manual or needsPosition(target)) and #D.Selected()>0
    if not personal and not debuffs then return end
    local guide=positionGuide()
    AllSetWindow:Hide()
    guide:RegisterEvent("PLAYER_REGEN_DISABLED")
    guide:RegisterEvent("PLAYER_DEAD")
    guide:RegisterEvent("PLAYER_LEAVING_WORLD")
    guide:Show()
    if personal then B.unlocked=true; B.Invalidate() end
    if debuffs then D.Unlock(true) end
end

function B.LockPosition(which,interrupted)
    interrupted=interrupted or InCombatLockdown()
    if which~="debuffs" and B.unlocked then
        if not interrupted then B.DB().positioned=true end
        B.unlocked=false
        B.HideMover()
        if not InCombatLockdown() then B.Invalidate() end
    end
    if which~="personal" and D.unlocked then
        if not interrupted then D.Config().positioned=true end
        D.Unlock(false)
    end
    if B.unlocked or D.unlocked then return end
    local guide=B.positionGuide
    if not guide or not guide:IsShown() then return end
    guide:UnregisterAllEvents()
    guide:Hide()
    if not interrupted and not AllSetWindow:IsShown() then G.ToggleWindow("buffs") end
end

local styles={border="静态亮边",pulse="柔和呼吸",off="关闭高亮"}
B.gaps={0,1,2,3,4,5,6,7,8}
function B.HighlightControls(parent,controls,y,target)
    local config=target and D.Config or B.DB
    local function repaint()
        local cfg=config()
        controls.color.swatch:SetColorTexture(B.HighlightColor(cfg,target))
        if target then D.RefreshColors() else B.RefreshColors() end
    end
    label(parent,16,y+6,12,"缺失高亮")
    controls.highlight=UI.AddChevron(button(parent,94,y,110,"",function(self)
        local choices={}
        for _,key in ipairs({"border","pulse","off"}) do
            choices[#choices+1]={text=styles[key],checked=(config().highlight or "border")==key,
                onClick=protect(function() config().highlight=key; repaint() end)}
        end
        UI.ShowDropdown(self,choices,142,"TOPLEFT")
    end))
    local color=button(parent,211,y,77,"颜色",function(self,mouse)
        if InCombatLockdown() then return G.Toast("脱战后可调整增益管理。","warn") end
        local cfg=config()
        local original=cfg.highlightColor
        local function apply(hex)
            cfg.highlightColor=hex
            repaint()
        end
        if mouse=="RightButton" then apply(nil);return end
        local picker=ColorPickerFrame
        if not (picker and picker.SetupColorPickerAndShow) then
            local choices={}
            for _,pair in ipairs({{"金色","FFD046"},{"红色","FF493E"},{"青色","40E6CE"},{"蓝色","5CBDFF"},{"白色","FFFFFF"}}) do
                choices[#choices+1]={text=pair[1],onClick=function() apply(pair[2]) end}
            end
            UI.ShowDropdown(self,choices,130,"TOPLEFT")
            return
        end
        local r,g,b=B.HighlightColor(cfg,target)
        local function byte(v) return math.floor(math.max(0,math.min(1,v))*255+.5) end
        picker:SetupColorPickerAndShow({r=r,g=g,b=b,hasOpacity=false,
            swatchFunc=function()
                local red,green,blue=picker:GetColorRGB()
                apply(("%02X%02X%02X"):format(byte(red),byte(green),byte(blue)))
            end,
            cancelFunc=function() apply(original) end})
    end)
    controls.color=color
    color:RegisterForClicks("LeftButtonUp","RightButtonUp")
    color.label:SetPoint("CENTER",9,0)
    color.swatch=color._content:CreateTexture(nil,"ARTWORK")
    color.swatch:SetSize(13,13)
    color.swatch:SetPoint("LEFT",9,0)
    color:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(target and "缺失减益颜色" or "缺失增益颜色")
        GameTooltip:AddLine("左键选色 · 右键恢复默认颜色",.8,.9,1)
        GameTooltip:Show()
    end)
    color:HookScript("OnLeave",function() GameTooltip:Hide() end)
    controls.refreshStyle=function()
        local cfg=config()
        controls.highlight.label:SetText(styles[cfg.highlight] or styles.border)
        controls.highlight:SetEnabled(not InCombatLockdown())
        color.swatch:SetColorTexture(B.HighlightColor(cfg,target))
        color:SetEnabled(not InCombatLockdown() and cfg.highlight~="off")
        color.swatch:SetAlpha(cfg.highlight=="off" and .35 or 1)
    end
end

local switches={
    {"bar","显示可点击的增益条",true},
    {"combatAlerts","战斗中显示提醒和快捷补给",true},
    {"buffMinutes","右上角小时转分钟  ·  2h → 120m",false},
    {"always","脱战时也显示已生效的增益",false},
    {"stockOnly","只提醒背包中有的物品",false},
    {"team","团队增益提醒与覆盖统计",true},
    {"labels","图标下方显示名称",false},
}
local function selectValue(parent,key,title,y,values,unit)
    label(parent,16,y+5,12,title)
    local b
    b=button(parent,178,y,118,"",function()
        local choices={}
        for _,n in ipairs(values) do
            choices[#choices+1]={text=tostring(n)..unit,checked=b.current==n,
                onClick=protect(function()
                    optionsFor(key)[key]=key=="threshold" and n*60 or n
                    update()
                end)}
        end
        UI.ShowDropdown(b,choices,146,"TOPLEFT")
    end)
    c[key]=UI.AddChevron(b)
end

local function status(r)
    if B.Mutes()[r.key] then return "|cff9aabbc已忽略|r" end
    if not r.enabled then return "|cff9aabbc未追踪|r" end
    if r.missingCount then return ("|cffffcf64待补 %d 人|r"):format(r.missingCount) end
    if r.state=="satisfied" then return "|cff60e4b4已满足|r" end
    if r.support then
        if r.state=="unavailable" then return "暂不适用" end
        if r.state=="missing" then
            return r.group.profession and "冷却就绪" or r.infoOnly and "待处理" or "可补充"
        end
    end
    if r.key=="tent" then
        if r.state=="camping" then return "|cff60e4b4休息中|r" end
        if r.state=="rested" then return "|cff60e4b4已达标|r" end
        if r.state=="locked" then return r.recheck and B.Time(r.recheck).." 后可领" or "已领取" end
        if r.state=="unavailable" then return "暂不适用" end
        if r.state=="missing" then
            if r.toyRemaining then return "玩具冷却" end
            if not r.toy then return "用小队帐篷" end
            return r.nearFire and "|cff60e4b4可搭建|r" or "需营火"
        end
    end
    if r.state=="cooldown" then return "冷却 "..B.Time(r.cooldown) end
    if r.key=="sleepingBag" then
        if r.atRest then return "休息区暂停" end
        if r.state=="missing" then return "|cffffcf64可使用|r" end
        if r.state=="active" then return "|cff60e4b4已满层|r" end
    end
    if r.state=="partial" then return "|cffffcf64待叠层|r" end
    if r.state=="unavailable" then return r.count==0 and "未携带" or "仅野外" end
    if r.state=="quick" then return r.count>0 and "战斗常驻" or "|cffec967b缺货|r" end
    if r.state=="sleeping" then return "睡眠中" end
    if r.state=="eating" then return "进食中" end
    if r.state=="unknown" then return "暂不可读" end
    if r.state=="soon" then return "|cffffb343"..B.Time(r.remaining).." 到期|r" end
    if r.state=="active" then return "|cff60e4b4"..(r.remaining and B.Time(r.remaining) or "已生效").."|r" end
    if r.item and r.count==0 then return "|cffec967b缺货|r" end
    if not r.item and not r.spell then return "需队友" end
    return "|cffffcf64缺失|r"
end

local function ruleMenu(owner)
    local opts=B.Options()
    local entries={}
    local function setting(key,text,sub,default)
        local on=opts[key]
        if on==nil then on=default end
        entries[#entries+1]={text=text,sub=sub,checked=on,onClick=protect(function()
            opts[key]=not on
            B.ClearRoster()
            update()
        end)}
    end
    setting("teamGaps","队友缺少我的增益时提醒","脱战后，点击为范围内的队友补齐",true)
    setting("groupCast","多人待补时使用群体法术","需开启队友提醒，可能消耗施法材料",false)
    if B.Mode()=="level" and B.Level()<60 then
        setting("bagCooldown","睡袋冷却时保留提醒","缺层或临期时显示只读冷却倒计时",false)
    end
    if select(2,UnitClass("player"))=="DRUID" then
        setting("thornsTank","优先给坦克补荆棘术","队伍有坦克时，提示为坦克施放",false)
    end
    for _,n in ipairs({5,10,15,20,30}) do
        entries[#entries+1]={text=("短效增益提前 %d 秒"):format(n),
            checked=(opts.shortSeconds or 20)==n,onClick=protect(function()
                opts.shortSeconds=n
                update()
            end)}
    end
    UI.ShowDropdown(owner,entries,298)
end

local function buildList(right)
    c.title=label(right,16,13,14)
    UI.RegisterTitle(c.title,false)
    c.title:SetPoint("TOPRIGHT",right,"TOPRIGHT",-131,-13)
    c.total=label(right,0,14,11,nil,true)
    c.total:ClearAllPoints()
    c.total:SetPoint("TOPRIGHT",-16,-15)
    c.tabs={}
    for i,name in ipairs(tabs) do
        c.tabs[i]=button(right,14+(i-1)*69,39,65,name,function()
            tab,page=name,1
            B.RefreshSettings()
        end)
    end
    c.custom=CreateFrame("Frame",nil,right)
    c.custom:SetPoint("TOPLEFT",14,-72)
    c.custom:SetPoint("TOPRIGHT",-14,-72)
    c.custom:SetHeight(26)
    c.spell=UI.MakeGlassInput(c.custom,"增益法术 ID")
    c.spell:SetPoint("LEFT")
    c.spell:SetWidth(142)
    c.item=UI.MakeGlassInput(c.custom,"物品 ID（选填）")
    c.item:SetPoint("LEFT",c.spell,"RIGHT",6,0)
    c.item:SetWidth(158)
    c.add=button(c.custom,307,0,92,"添加提醒",protect(function()
        if not B.AddCustom(c.spell:GetText(),c.item:GetText()) then G.Toast("请检查增益法术 ID 和物品 ID。","warn");return end
        c.spell:SetText("");c.item:SetText("")
        c.spell:ClearFocus();c.item:ClearFocus()
    end))
    c.hint=label(right,16,78,11,nil,true)
    c.hint:SetPoint("TOPRIGHT",right,"TOPRIGHT",-126,-78)
    c.rules=UI.AddChevron(UI.MakeButton(right,104,25,"提醒规则","default"))
    c.rules:SetPoint("TOPRIGHT",-14,-72)
    c.rules:SetScript("OnClick",ruleMenu)
    c.rows={}
    c.list=CreateFrame("Frame",nil,right)
    c.list:SetPoint("TOPLEFT",10,-106)
    c.list:SetPoint("BOTTOMRIGHT",-10,44)
    c.list:EnableMouseWheel(true)
    c.list:SetScript("OnMouseWheel",function(_,delta) page=page+(delta<0 and 1 or -1);B.RefreshSettings() end)
    for i=1,pageSize do
        local row=CreateFrame("Frame",nil,c.list)
        c.rows[i]=row
        row:SetHeight(42)
        row:SetPoint("TOPLEFT",0,-(i-1)*43)
        row:SetPoint("TOPRIGHT",0,-(i-1)*43)
        local bg=row:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.6,.76,.94,i%2==1 and .056 or .016)
        row.icon=B.ListIcon(row)
        row.name=label(row,46,5,13)
        row.desc=label(row,46,23,11,nil,true)
        row.state=UI.MakeLabel(row,12)
        row.state:SetPoint("RIGHT",-148,0)
        row.name:SetPoint("TOPRIGHT",row,"TOPRIGHT",-220,-5)
        row.desc:SetPoint("TOPRIGHT",row,"TOPRIGHT",-220,-23)
        row:EnableMouse(true)
        row:SetScript("OnEnter",function() B.Tip(row,row.data,true) end)
        row:SetScript("OnLeave",function() GameTooltip:Hide() end)
        row.change=UI.MakeButton(row,65,24,"换选","subtle")
        row.change:SetPoint("RIGHT",-69,0)
        row.change:SetScript("OnClick",protect(function(self)
            if row.data.custom then B.RemoveCustom(row.data.custom)
            else B.Menu(self,row.data) end
        end))
        row.toggle=UI.MakeSwitch(row,protect(function(on)
            local r=row.data
            B.Mutes()[r.key]=nil
            if on and r.default then B.SetChoice(r.key,nil)
            elseif on then B.SetChoice(r.key,r.support or r.item or r.spell or true)
            else B.SetChoice(r.key,false) end
        end))
        row.toggle:SetPoint("RIGHT",-12,0)
        row.restore=UI.MakeButton(row,48,24,"恢复","default")
        row.restore:SetPoint("RIGHT",-10,0)
        row.restore:SetScript("OnClick",protect(function()
            B.Mutes()[row.data.key]=nil;update()
        end))
    end
    c.empty=UI.MakeLabel(c.list,13,.69,.79,.90)
    c.empty:SetPoint("CENTER")
    c.empty:SetText("此分类暂无追踪项")
    c.foot=UI.MakeLabel(right,11,.68,.76,.84)
    c.foot:SetPoint("BOTTOMLEFT",16,17)
    c.foot:SetPoint("BOTTOMRIGHT",right,"BOTTOMRIGHT",-144,17)
    c.foot:SetJustifyH("LEFT");c.foot:SetWordWrap(false)
    local function turn(by) page=page+by;B.RefreshSettings() end
    c.prev=UI.MakeButton(right,29,24,"<","subtle")
    c.prev:SetPoint("BOTTOMRIGHT",-100,10)
    c.prev:SetScript("OnClick",function() turn(-1) end)
    c.next=UI.MakeButton(right,29,24,">","subtle")
    c.next:SetPoint("BOTTOMRIGHT",-12,10)
    c.next:SetScript("OnClick",function() turn(1) end)
    c.page=UI.MakeLabel(right,12)
    c.page:SetPoint("BOTTOMRIGHT",-50,16)
end

function B.SelectSection(key)
    if not panel or (key=="blessings" and not P.IsPaladin()) then return false end
    if (key=="audit" or key=="raidcd") and not R.Apply then
        G.Toast("团队模块尚未加载，请重启游戏后再试。","warn")
        return false
    end
    if B.CloseReminderOptions then B.CloseReminderOptions() end
    local section=key=="debuffs" and D or key=="blessings" and P or key=="voice" and V
        or key=="audit" and R.audit or key=="raidcd" and R.cd or nil
    UI.HideDropdown()
    c.spell:ClearFocus()
    c.item:ClearFocus()
    if section and not section.panel then section.BuildSettings(panel,label,button,protect) end
    if P.panel then P.panel:SetShown(section==P) end
    if D.panel then D.panel:SetShown(section==D) end
    if V.panel then V.panel:SetShown(section==V) end
    if R.audit.panel then R.audit.panel:SetShown(section==R.audit) end
    if R.cd.panel then R.cd.panel:SetShown(section==R.cd) end
    c.left:SetShown(not section)
    c.right:SetShown(not section)
    if section==R.audit or section==R.cd then R.UpdateTeam() end
    B.RefreshSettings()
    return true
end

function B.OpenDebuffs()
    return G.OpenBuffPage("debuffs")
end

function B.OpenBlessings()
    return G.OpenBuffPage("blessings")
end

function B.BuildPage(parent)
    panel=parent
    B.panel,c,tab,page=panel,{},"已追踪",1
    panel.controls=c
    local bar=UI.MakeGlassCard(panel)
    bar:SetPoint("TOPLEFT",0,0)
    bar:SetPoint("TOPRIGHT",0,0)
    bar:SetHeight(39)
    for i,entry in ipairs({{"personal","个人增益"},{"debuffs","目标减益"},{"audit","团队检查"},{"raidcd","重要技能"},{"voice","练级语音"},{"blessings","祝福分配"}}) do
        local key=entry[1]
        c[key]=button(bar,8+(i-1)*76,7,72,entry[2],function() B.SelectSection(key) end)
    end
    c.modes={}
    for i,option in ipairs({{"auto","自动"},{"level","练级"},{"raid","团本"}}) do
        local key=option[1]
        c.modes[key]=button(bar,(i-1)*59,7,55,option[2],protect(function()
            tab,page="已追踪",1
            c.spell:ClearFocus();c.item:ClearFocus()
            B.SetMode(key)
        end))
    end
    c.note=label(bar,398,14,11,nil,true)
    c.note:SetPoint("TOPRIGHT",bar,"TOPRIGHT",-174,-14)
    c.enabled=UI.MakeSwitch(bar,function(on)
        local ok,problem=G.SetModuleEnabled("buffs",on)
        if not ok and problem then G.Toast(problem,"warn") end
        G.RefreshUI()
        if ok and on then B.BeginPositioning() end
    end)
    c.enabled:SetPoint("TOPRIGHT",-8,-13)
    local head=UI.MakeLabel(bar,13)
    c.head=head
    head:SetPoint("RIGHT",c.enabled,"LEFT",-9,0)
    head:SetText("启用增益管理")
    local left=UI.MakeGlassCard(panel)
    left:SetPoint("TOPLEFT",0,-48)
    left:SetPoint("BOTTOMLEFT",0,0)
    left:SetWidth(314)
    UI.MakeSectionTitle(left,16,-14,"点击条与提醒")
    c.options=button(left,174,7,123,"分类与提醒",protect(function()
        if B.OpenReminderOptions then B.OpenReminderOptions() else G.Toast("请重启游戏以加载新设置。","warn") end
    end))
    c.preview=CreateFrame("Frame",nil,left)
    c.preview:SetPoint("TOPLEFT",10,-37)
    c.preview:SetPoint("TOPRIGHT",-10,-37)
    c.preview:SetHeight(50)
    for i,info in ipairs(switches) do
        local key=info[1]
        local y=104+(i-1)*24
        label(left,16,y+3,12,info[2])
        local sw=UI.MakeSwitch(left,protect(function(on)
            if key=="buffMinutes" then
                AllSetDB.buffMinutes=on
                G.ApplyBuffMinutes()
            else
                optionsFor(key)[key]=on
                if key=="bar" or key=="combatAlerts" then
                    B.ApplyEnabled()
                    if on then B.BeginPositioning("personal") end
                else update() end
            end
        end))
        sw:SetPoint("TOPRIGHT",-18,-y)
        c[key]=sw
    end
    selectValue(left,"threshold","提前提醒",271,{1,2,3,5,10,15}," 分钟")
    selectValue(left,"size","图标大小",300,{28,32,36,40,44,48}," px")
    selectValue(left,"columns","每行图标",329,{4,5,6,8,10,12}," 个")
    selectValue(left,"gap","图标间距",358,B.gaps," px")
    B.HighlightControls(left,c,387,false)
    c.unlock=button(left,16,419,138,"预览并调整位置",protect(function()
        B.BeginPositioning("personal",true)
    end))
    c.reset=button(left,161,419,135,"重置位置",protect(function()
        local db=B.DB()
        db.x,db.y,db.positioned=nil,nil,nil
        update()
    end))
    local right=UI.MakeGlassCard(panel)
    right:SetPoint("TOPLEFT",left,"TOPRIGHT",10,0)
    right:SetPoint("BOTTOMRIGHT",0,0)
    c.left,c.right=left,right
    buildList(right)
    return panel
end

function B.RefreshSettings()
    if not panel then return end
    local cfg=B.DB()
    if B.RefreshReminderOptions then B.RefreshReminderOptions() end
    local levelMode=B.Mode()=="level"
    local rules,muted=B.Options(),B.Mutes()
    local paladin=P.IsPaladin()
    c.blessings:SetShown(paladin)
    local debuffs=D.panel and D.panel:IsShown()
    local assignments=P.panel and P.panel:IsShown()
    local voice=V.panel and V.panel:IsShown()
    local audit=R.audit.panel and R.audit.panel:IsShown()
    local raidcd=R.cd.panel and R.cd.panel:IsShown()
    c.audit:SetKind(audit and "primary" or "subtle")
    c.raidcd:SetKind(raidcd and "primary" or "subtle")
    c.personal:SetKind((not assignments and not debuffs and not voice and not audit and not raidcd) and "primary" or "subtle")
    c.voice:SetKind(voice and "primary" or "subtle")
    c.debuffs:SetKind(debuffs and "primary" or "subtle")
    c.blessings:SetKind(assignments and "primary" or "subtle")
    local last=paladin and c.blessings or c.voice
    c.modes.auto:SetPoint("TOPLEFT",last,"TOPRIGHT",14,0)
    c.modes.level:SetPoint("TOPLEFT",c.modes.auto,"TOPRIGHT",4,0)
    c.modes.raid:SetPoint("TOPLEFT",c.modes.level,"TOPRIGHT",4,0)
    local hideModes=debuffs or voice or audit or raidcd
    c.note:SetShown(hideModes or not paladin)
    c.note:SetPoint("TOPLEFT",hideModes and last or c.modes.raid,"TOPRIGHT",12,-7)
    for key,b in pairs(c.modes) do
        b:SetShown(not hideModes)
        b:SetKind((cfg.mode or "auto")==key and "primary" or "subtle")
    end
    c.enabled:SetChecked(G.IsModuleEnabled("buffs"),false)
    if audit or raidcd then
        c.note:SetText(not G.IsModuleEnabled("buffs") and "预览模式 · 右侧开启后生效"
            or audit and "按队伍职业检查 · 悬停看缺失名单" or "本机观测 · 队内同步 · 受限时暂停")
        R.Refresh()
        return
    end
    if voice then
        c.note:SetText(not G.IsModuleEnabled("buffs") and "可试听 · 右侧开启增益管理后生效"
            or not V.Selected() and "播报已关闭 · 可试听"
            or V.Eligible() and "练级语音已开启" or "当前不在练级场景 · 可试听")
        V.RefreshSettings()
        return
    end
    if debuffs then
        c.note:SetText(not G.IsModuleEnabled("buffs") and "预览模式 · 右侧开启后生效"
            or InCombatLockdown() and "脱战后可修改设置" or "同组效果共享一格 · 包含队友施加的减益")
        D.RefreshSettings()
        return
    end
    if assignments then
        c.note:SetText((not B.running or cfg.bar==false) and "预览 · 需开启增益管理与点击条"
            or InCombatLockdown() and "战斗中暂停分配，脱战后刷新"
            or (levelMode and "练级 · 本机分配" or "团本 · 本机分配"))
        P.RefreshSettings()
        return
    end
    for _,info in ipairs(switches) do
        local k=info[1]
        local value=optionsFor(k)[k]
        if k=="buffMinutes" then value=AllSetDB.buffMinutes==true end
        if value==nil then value=info[3] end
        c[k]:SetChecked(value,false)
    end
    B.UpdatePositionButton(c.unlock,cfg,B.running==true)
    c.threshold.current=B.Threshold(rules)/60
    c.size.current=cfg.size or 36
    c.columns.current=cfg.columns or 8
    c.gap.current=cfg.gap or 2
    c.threshold.label:SetText(c.threshold.current.." 分钟")
    c.size.label:SetText(c.size.current.." px")
    c.columns.label:SetText(c.columns.current.." 个")
    c.gap.label:SetText(c.gap.current.." px")
    c.refreshStyle()
    B.Preview(c.preview)
    local catalog=B.running and B.catalog
    if not catalog then local _;_,catalog=B.Plan() end
    local a,h=B.Snapshot(GetTime())
    local rows=B.Evaluate(catalog,a,h,GetTime())
    local chosen,missing,filtered=0,0,{}
    for _,r in ipairs(rows) do
        if r.enabled and not (r.group.team and rules.team==false) and not muted[r.key] then
            chosen=chosen+1
            if r.state=="missing" or r.state=="soon" or r.state=="partial" or r.conflict then missing=missing+1 end
        end
        if (tab=="已追踪" and r.enabled) or tab==r.group.category then filtered[#filtered+1]=r end
    end
    local pack=B.raidPack
    c.title:SetText(levelMode and ("练级 · Lv "..B.Level().." · 背包补给")
        or ("团本 · "..(pack and pack.meta and (pack.meta.name or pack.meta.short) or "当前补给套餐")))
    c.total:SetText(("待补 %d / %d"):format(missing,chosen))
    c.note:SetText(not G.IsModuleEnabled("buffs") and "预览模式 · 右侧开启后生效"
        or cfg.bar==false and (cfg.combatAlerts~=false and "仅战斗提醒 · 点击条已关闭" or "增益条与战斗提醒已关闭")
        or cfg.combatAlerts==false and "战斗提醒和快捷补给已关闭"
        or not cfg.mode and "满级或进团本自动切换" or "已固定 · 进战自动展开")
    c.hint:SetShown(tab~="自定义")
    c.rules:SetShown(tab~="自定义")
    c.custom:SetShown(tab=="自定义")
    c.hint:SetText(tab=="战斗" and "即时补给默认不显示。手动勾选后战斗中常驻，左键使用。"
        or tab=="团队" and "悬停查看覆盖人数。提醒规则可调整队友补齐和群体施法。"
        or tab=="更多" and "按需开启。悬停查看条件，标为「仅提示」的项目不会施法。"
        or levelMode and ("野外睡袋未满 3 层时提醒，满层提前 %d 分钟。点睡袋旁的「设置」调整。"):format(B.BagThreshold()/60)
        or "修改只影响本套餐的提醒，背包缺货时优先使用同类替代品。")
    c.foot:SetText(tab=="自定义" and "填写生效后的增益 ID，物品 ID 留空可仅追踪。" or "左键使用 · 右键换选 · 中键暂时忽略至重载")
    for i,b in ipairs(c.tabs) do b:SetKind(tab==tabs[i] and "primary" or "subtle") end
    local pages=math.max(1,math.ceil(#filtered/pageSize))
    page=math.max(1,math.min(page,pages))
    c.page:SetText(page.." / "..pages)
    c.next:SetEnabled(page<pages);c.prev:SetEnabled(page>1)
    c.empty:SetShown(#filtered==0)
    for i,row in ipairs(c.rows) do
        local r=filtered[(page-1)*pageSize+i]
        row.data=r
        row:SetShown(r~=nil)
        if r then
            row.icon:SetTexture(B.Icon(r))
            row.icon:SetDesaturated(not r.enabled)
            row.name:SetText(B.Name(r))
            local detail=r.item and (" · 背包 "..r.count) or ""
            if r.conflict then
                detail=" · 已有其他合剂，避免覆盖"
            elseif r.state=="eating" then
                detail=" · 正在进食"
            elseif r.key=="tent" and r.restedPercent then
                detail=(" · 休息经验 %d%% / 20%%"):format(r.restedPercent)
            elseif r.key=="sleepingBag" then
                detail=(" · %d/3 层"):format(r.stacks)..(r.remaining and (" · "..B.Time(r.remaining)) or "")
            end
            if tab=="团队" and not InCombatLockdown() then
                local n,missing=B.Coverage(r.group)
                if n>0 then detail=(" · 队友 %d/%d"):format(n-#missing,n) end
            end
            if r.support then
                row.desc:SetText((r.infoOnly and "仅提示 · " or "")..(r.note or r.group.help))
            else
                row.desc:SetText((r.custom and ("增益 #"..r.custom) or r.label)..detail..(r.manual and " · 自选" or ""))
            end
            row.state:SetText(r.conflict and "|cffffb353合剂不同|r" or status(r))
            row.change:SetShown(not r.support)
            row.change.label:SetText(r.custom and "删除" or (r.key=="sleepingBag" or r.key=="tent") and "设置" or "换选")
            row.toggle:SetChecked(r.enabled,false)
            row.toggle:SetShown(not r.custom and not muted[r.key])
            row.restore:SetShown(muted[r.key]==true)
        end
    end
end
