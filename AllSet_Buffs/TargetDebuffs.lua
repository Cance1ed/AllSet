local _,B=...
local G,UI=AllSetCore,AllSetCore.UI
local D={effects={},byKey={}}
B.Debuffs=D

-- Forever 1.60.1. Keep simultaneous coverage intentional: Recklessness
-- counts both for the minor armor slot and for its own curse slot.
local function effect(key,label,icon,spells,description)
    local row={key=key,label=label,icon=icon,ids={},description=description,default=#D.effects<10}
    for _,id in ipairs(spells) do row.ids[id]=true end
    D.effects[#D.effects+1]=row
    D.byKey[key]=row
end
effect("armor","破甲",132363,{7386,7405,8380,11596,11597,8647,8649,8650,11197,11198,1283390},"战士破甲攻击或潜行者破甲")
effect("faerie","精灵之火",136033,{770,778,9749,9907,16857,17390,17391,17392,704,7658,7659,11717,1225841,1265899,1265901,1265902,1265903,1265904},"精灵之火、鲁莽诅咒或宠物减甲")
effect("power","降攻强",132366,{99,1735,9490,9747,9898,1310515,1160,6190,11554,11555,11556,24423,24577,24578,24579,440667,440668},"挫志怒吼、挫志咆哮、尖啸或辩护")
effect("speed","降攻速",136105,{6343,8198,8204,8205,11580,11581,21992,16914,17401,17402,1278759,1278965,1278968},"雷霆一击、飓风等攻速减益")
effect("hit","降命中",132169,{3043,5570,24974,24975,24976,24977},"毒蝎钉刺或虫群")
effect("reckless","鲁莽",136225,{704,7658,7659,11717,1225841},"鲁莽诅咒")
effect("elements","元素",615099,{1311680,1311676,1311677,440892,402792,402791},"元素诅咒")
effect("wound","致死",132355,{12294,21551,21552,21553,13218,13222,13223,13224},"致死打击或致伤毒药")
effect("light","圣光",135917,{20185,20344,20345,20346,25752,28775},"圣光审判")
effect("wisdom","智慧",135960,{20186,20354,20355,25757},"智慧审判")
effect("crusader","十字军",135924,{21183,20188,20300,20301,20302,20303,25942},"十字军审判")
effect("justice","公正",135971,{20184,25945},"公正审判")
effect("weakness","虚弱",136138,{702,1108,6205,7646,11707,11708},"虚弱诅咒")
effect("tongues","语言",136140,{1714,11719},"语言诅咒")
effect("mark","猎人印记",132212,{1130,14323,14324,14325,1213268},"猎人印记")
effect("weaving","暗影之波",136123,{15257,15258},"暗影之波")
effect("vampiric","吸血鬼",136230,{15286,461966},"吸血鬼的拥抱")
effect("dark","暗影易伤",136197,{17794},"暗影易伤")
effect("chill","深冬",135836,{11180,12579},"深冬之寒")
effect("fire","火焰易伤",135827,{22959},"火焰易伤")
effect("spell","法术易伤",135900,{23605},"法术易伤")
effect("shatter","碎甲",132403,{16928},"护甲粉碎")
effect("puncture","刺破护甲",132109,{11791,17315,434837,1293005},"刺破护甲")
effect("arthas","阿尔萨斯",136066,{11374},"阿尔萨斯的礼物")

-- This is a separate, read-only target bar. Its visibility depends on the
-- actual instance, independent of the leveling / raid consumable preview.
function D.Config()
    local db=B.DB()
    db.targetDebuffs=db.targetDebuffs or {}
    local cfg=db.targetDebuffs
    cfg.picks=cfg.picks or {}
    return cfg
end

function D.Selected()
    local out,picks={},D.Config().picks
    for _,e in ipairs(D.effects) do
        if picks[e.key]==true or (picks[e.key]==nil and e.default) then out[#out+1]=e end
    end
    return out
end

function D.SetEffect(key,value)
    if InCombatLockdown() or not D.byKey[key] then return false end
    D.Config().picks[key]=value
    return true
end

local function readable(v)
    return not (issecretvalue and issecretvalue(v))
end

function D.Wanted()
    local cfg=D.Config()
    if not G.IsModuleEnabled("buffs") or cfg.enabled==false then return false end
    local zone=B.Zone()
    if cfg.scope~="all" and zone~="raid" and not (cfg.scope~="raid" and zone=="party") then return false end
    if not UnitExists or not UnitExists("target") then return false end
    local attack=UnitCanAttack("player","target")
    local dead=UnitIsDeadOrGhost("target")
    return readable(attack) and readable(dead) and attack and not dead
end

function D.Time(left)
    if not left or left<=0 then return "" end
    local n=math.ceil(left)
    if n<60 then return tostring(n) end
    return ("%d:%02d"):format(math.floor(n/60),n%60)
end

-- Only used when the native AuraContainer isn't available. Never treat a
-- partially hidden aura list as proof that a particular effect is missing.
local indexed,lookup
local function index(defs)
    if defs==indexed then return lookup end
    indexed,lookup=defs,{}
    for _,e in ipairs(defs) do
        for id in pairs(e.ids) do
            local keys=lookup[id] or {}
            keys[#keys+1]=e.key
            lookup[id]=keys
        end
    end
    return lookup
end

function D.Read(defs,now)
    local rows={}
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok,secret=pcall(C_Secrets.ShouldAurasBeSecret)
        if not ok or not readable(secret) or secret then return {unknown=true} end
    end
    local effects=index(defs)
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    for i=1,128 do
        local id,expires,count,icon
        if get then
            local ok,a=pcall(get,"target",i,"HARMFUL")
            if not ok or not readable(a) or (a and canaccesstable and not canaccesstable(a)) then rows.unknown=true;break end
            if not a then break end
            id,expires,count,icon=a.spellId,a.expirationTime,a.applications,a.icon
        elseif UnitDebuff then
            local ok,name,tex,n,_,_,untilTime,_,_,_,spell=pcall(UnitDebuff,"target",i)
            if not ok or not readable(name) then rows.unknown=true;break end
            if not name then break end
            id,expires,count,icon=spell,untilTime,n,tex
        else return {unknown=true} end
        if not readable(id) or type(id)~="number" then
            rows.unknown=true
        elseif effects[id] then
            local expiry=readable(expires) and type(expires)=="number" and expires or 0
            if expiry==0 or expiry>now then
                local n=readable(count) and type(count)=="number" and count or 0
                for _,key in ipairs(effects[id]) do
                    local old=rows[key]
                    if not old or (old.expires~=0 and (expiry==0 or expiry>old.expires)) then
                        rows[key]={id=id,expires=expiry,count=n,icon=readable(icon) and icon or nil}
                    end
                end
            end
        end
    end
    return rows
end

local bar,listener,defs,timer,mover
local revision,queued=0,nil
local function text(frame,size,point,x,y)
    local f=UI.MakeLabel(frame,size)
    f:SetPoint(point,x,y)
    f:SetShadowOffset(1,-1)
    f:SetShadowColor(0,0,0,1)
    f:SetWordWrap(false)
    return f
end

local function texture(frame,layer,inset)
    local t=frame:CreateTexture(nil,layer)
    t:SetPoint("TOPLEFT",inset,-inset)
    t:SetPoint("BOTTOMRIGHT",-inset,inset)
    return t
end

local function picture(frame)
    local t=texture(frame,"ARTWORK",2)
    t:SetTexCoord(.08,.92,.08,.92)
    return t
end

local function cellFor(holder,e)
    if holder.pool[e.key] then return holder.pool[e.key] end
    local f=CreateFrame("Frame",nil,holder)
    f:EnableMouse(false)
    B.MakeEdge(f)
    f.icon=picture(f)
    f.shade=texture(f,"OVERLAY",2)
    f.time=text(f,13,"CENTER",0,0)
    f.stacks=text(f,11,"BOTTOMRIGHT",-2,2)
    f.stacks:SetTextColor(1,.87,.29)
    f.caption=UI.MakeLabel(f,10)
    f.caption:SetWordWrap(false)
    f.caption:SetPoint("TOP",f,"BOTTOM",0,-2)
    holder.pool[e.key]=f
    return f
end

-- The client owns the icon, countdown and application count for the
-- matching harmful aura. Its opaque artwork covers the dim missing icon.
local formatter
local function countdownFormat()
    if formatter then return formatter end
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter and Enum and Enum.NumericRuleFormatRounding) then return end
    local up=Enum.NumericRuleFormatRounding.Up
    local fmt=C_StringUtil.CreateNumericRuleFormatter()
    fmt:SetBreakpoints({
        {threshold=0,format="%d",step=1,rounding=up},
        {threshold=60,format="%d:%02d",step=1,rounding=up,components={{div=60},{mod=60}}},
    })
    formatter=fmt
    return fmt
end

local safeTemplate="DisableUntrustedLayoutScriptsTemplate"
local function bindNative(button,cell)
    button:EnableMouse(false)
    button:ClearAllPoints()
    button:SetAllPoints(cell)
    button:SetFrameLevel(bar:GetFrameLevel()+5)
    texture(button,"BACKGROUND",0):SetColorTexture(.23,.29,.36,1)
    button:SetIcon(picture(button))
    local sweep=CreateFrame("Cooldown",nil,button,"CooldownFrameTemplate, "..safeTemplate)
    sweep:SetPoint("TOPLEFT",2,-2)
    sweep:SetPoint("BOTTOMRIGHT",-2,2)
    sweep:EnableMouse(false)
    sweep:SetReverse(true)
    sweep:SetDrawSwipe(true)
    sweep:SetDrawBling(false)
    sweep:SetDrawEdge(false)
    sweep.noCooldownCount=true
    button:SetDurationCooldown(sweep)
    local layer=CreateFrame("Frame",nil,button,safeTemplate)
    layer:SetAllPoints(button)
    layer:EnableMouse(false)
    layer:SetFrameLevel(sweep:GetFrameLevel()+1)
    local count=text(layer,11,"BOTTOMRIGHT",-2,2)
    count:SetTextColor(1,.86,.27)
    button:SetApplicationCount(count)
    local fmt=countdownFormat()
    if fmt and button.SetDurationText then
        button:SetDurationText(text(layer,13,"CENTER",0,1),{textFormatter=fmt})
        sweep:SetHideCountdownNumbers(true)
    else
        sweep:SetHideCountdownNumbers(false)
    end
end

local function nativeLayout()
    if not bar.container then
        local c=CreateFrame("AuraContainer",nil,bar,"CustomAuraContainerTemplate, "..safeTemplate)
        bar.container=c
        c:SetAllPoints(bar)
        c:EnableMouse(false)
        c:SetUnit("target")
    end
    local c=bar.container
    for _,e in ipairs(defs) do
        local cell=bar.pool[e.key]
        if not cell.registered then
            c:AddAuraSlot(e.key,"HARMFUL",{
                templateNames={safeTemplate},
                candidateFilters={includeSpellIDs=e.ids},
                sortMethod=AuraContainerSortMethod and AuraContainerSortMethod.ExpirationOnly or 4,
                sortDirection=AuraContainerSortDirection and AuraContainerSortDirection.Reverse or 1,
                initializeFrame=function(button) bindNative(button,cell) end,
            })
            cell.registered=true
        end
    end
    for key,cell in pairs(bar.pool) do
        if cell.registered then c:SetAuraSlotEnabled(key,cell:IsShown()) end
    end
    c:Show()
end

local function paint(f,e,active,unknown,now)
    local left=active and active.expires>0 and active.expires-now
    local present=active and (not left or left>0)
    f.icon:SetTexture(present and active.icon or e.icon)
    f.icon:SetDesaturated(not present)
    f.time:SetText(present and D.Time(left) or (unknown and "?" or ""))
    f.stacks:SetText(present and active.count>1 and tostring(active.count) or "")
    f.shade:SetColorTexture(0,0,0,present and .12 or .36)
    f.missing=not present and not unknown
    B.PaintEdge(f,D.Config(),f.missing,true)
    if present then
        local soon=left and left<=5
        f.time:SetTextColor(1,soon and .65 or 1,soon and .15 or 1)
    else
        f.time:SetTextColor(.75,.8,.87)
    end
end

local function stopTimer()
    if timer then timer:Cancel();timer=nil end
end

local function hide()
    revision=revision+1
    queued=nil
    stopTimer()
    if bar then bar.data=nil;bar:Hide() end
end

-- Only animate numeric labels on the compatibility path. The native path
-- has no polling, and neither path borrows the player's secure action bar.
local function displayRows()
    stopTimer()
    local now=GetTime()
    local nextTick
    for i,e in ipairs(defs) do
        local a=bar.data[e.key]
        paint(bar.cells[i],e,a,bar.data.unknown,now)
        if a and a.expires>now then
            local left=a.expires-now
            nextTick=math.min(nextTick or 1,left-(math.ceil(left)-1))
        end
    end
    if nextTick and C_Timer and C_Timer.NewTimer then
        local stamp=revision
        timer=C_Timer.NewTimer(math.max(.05,nextTick+.01),function()
            if stamp~=revision then return end
            timer=nil
            if D.Wanted() then displayRows() else hide() end
        end)
    end
end

local function refresh()
    if D.unlocked or #defs==0 or not D.Wanted() then hide();return end
    if not bar.native then
        bar.data=D.Read(defs,GetTime())
        displayRows()
    end
    bar:Show()
end

local function onEvent(_,event,unit)
    if event=="PLAYER_REGEN_DISABLED" then
        if D.unlocked then D.Unlock(false) end
    elseif event=="UNIT_AURA" then
        if unit~="target" or bar.native or not bar:IsShown() or queued then return end
        if not (C_Timer and C_Timer.After) then refresh();return end
        local stamp=revision
        queued=true
        C_Timer.After(.08,function()
            if stamp~=revision then return end
            queued=nil
            refresh()
        end)
    elseif event=="UNIT_HEALTH" or event=="UNIT_FLAGS" or event=="UNIT_FACTION" then
        if unit=="target" and bar:IsShown()~=(D.Wanted() and true or false) then refresh() end
    else
        if event=="PLAYER_TARGET_CHANGED" or event=="PLAYER_ENTERING_WORLD" then hide() end
        refresh()
    end
end

-- The handle and the live bar use the same cells and pitch. Longer names
-- use short captions rather than reserving extra space around every icon.
local short={faerie="精火",power="攻强",speed="攻速",hit="命中",crusader="十字",
    mark="印记",weaving="暗波",vampiric="吸血",dark="暗易",fire="火易",spell="法易",
    puncture="刺破",arthas="礼物"}
local function position(holder,items,offset,sample)
    local cfg=D.Config()
    local now=holder==mover and D.Wanted() and GetTime()
    local snapshot=now and D.Read(items,now)
    local size,cols=cfg.size or 32,sample and #items or cfg.cols or 10
    local dx=size+(cfg.gap or 2)
    local dy=dx+(cfg.labels==false and 0 or 14)
    holder.pool=holder.pool or {}
    for _,cell in pairs(holder.pool) do cell:Hide() end
    holder.cells={}
    for i,e in ipairs(items) do
        local f=cellFor(holder,e)
        holder.cells[i]=f
        local row=math.floor((i-1)/cols)
        local total=math.min(cols,#items-row*cols)
        f:ClearAllPoints()
        f:SetSize(size,size)
        f:SetPoint("CENTER",holder,"CENTER",((i-1)%cols-(total-1)/2)*dx,offset-row*dy)
        local label=e.label
        if short[e.key] then
            f.caption:SetText(label)
            local width=f.caption.GetUnboundedStringWidth and f.caption:GetUnboundedStringWidth()
            if (width or #label/3*10)>dx then label=short[e.key] end
        end
        f.caption:SetText(cfg.labels~=false and label or "")
        f.caption:SetWidth(dx)
        if snapshot then
            paint(f,e,snapshot[e.key],snapshot.unknown,now)
        else
            paint(f,e,sample and sample[i] or nil,false,0)
        end
        f:Show()
    end
end

function D.Apply()
    if InCombatLockdown() then return end
    hide()
    if listener then listener:UnregisterAllEvents() end
    if D.Config().enabled==false or not G.IsModuleEnabled("buffs") then
        if D.unlocked then D.Unlock(false) end
        if bar and bar.native then
            for key,cell in pairs(bar.pool) do
                if cell.registered then bar.container:SetAuraSlotEnabled(key,false) end
            end
            bar.container:Hide()
        end
        return
    end
    if not bar then
        bar=CreateFrame("Frame","AllSetTargetDebuffs",UIParent)
        bar:EnableMouse(false)
        bar:SetSize(1,1)
        bar:SetFrameStrata("MEDIUM")
        bar.pool={}
        listener=CreateFrame("Frame")
        listener:SetScript("OnEvent",onEvent)
    end
    defs=D.Selected()
    local cfg=D.Config()
    bar:ClearAllPoints()
    bar:SetPoint("CENTER",UIParent,"CENTER",cfg.x or 0,cfg.y or -88)
    position(bar,defs,0)
    bar.native=false
    if not AuraContainerInbound and C_AddOns and C_AddOns.LoadAddOn and C_AddOns.DoesAddOnExist
        and C_AddOns.DoesAddOnExist("Blizzard_AuraContainer") then
        pcall(C_AddOns.LoadAddOn,"Blizzard_AuraContainer")
    end
    if AuraContainerInbound and not bar.nativeFailed then
        bar.native=pcall(nativeLayout)
        if not bar.native then
            if bar.container then bar.container:Hide() end
            bar.nativeFailed=true
        end
    end
    listener:RegisterEvent("PLAYER_TARGET_CHANGED")
    listener:RegisterEvent("PLAYER_REGEN_DISABLED")
    listener:RegisterEvent("PLAYER_ENTERING_WORLD")
    listener:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    listener:RegisterUnitEvent("UNIT_HEALTH","target")
    listener:RegisterUnitEvent("UNIT_FLAGS","target")
    listener:RegisterUnitEvent("UNIT_FACTION","target")
    if not bar.native then listener:RegisterUnitEvent("UNIT_AURA","target") end
    pcall(listener.RegisterEvent,listener,"ADDON_RESTRICTION_STATE_CHANGED")
    if D.unlocked then D.Unlock(#defs>0) else refresh() end
end

-- A standalone handle with sample icons allows positioning outside instances.
function D.Unlock(on)
    if on and (InCombatLockdown() or not bar or not G.IsModuleEnabled("buffs") or D.Config().enabled==false) then return end
    if on and mover and mover.moving then return end
    D.unlocked=on
    if not on then
        if mover then
            if mover.moving then mover:StopMovingOrSizing();mover.moving=nil end
            mover:Hide()
        end
        if bar then refresh() end
        if D.panel and D.panel:IsShown() then D.RefreshSettings() end
        return
    end
    if not mover then
        mover=CreateFrame("Button","AllSetDebuffMover",UIParent)
        mover:SetFrameStrata("DIALOG")
        mover:SetSize(220,28)
        mover:SetMovable(true)
        mover:SetClampedToScreen(true)
        mover:RegisterForDrag("LeftButton")
        mover:RegisterForClicks("RightButtonUp")
        UI.RegisterSurface(mover,"compact",{alpha=.98})
        text(mover,12,"CENTER",0,0):SetText("拖动目标减益条 · 右键锁定")
        mover:SetScript("OnClick",function() B.LockPosition("debuffs") end)
        mover:SetScript("OnDragStart",function(self)
            if not InCombatLockdown() then self.moving=true;self:StartMoving() end
        end)
        mover:SetScript("OnDragStop",function(self)
            if not self.moving then return end
            self:StopMovingOrSizing()
            self.moving=nil
            if InCombatLockdown() then return end
            local x,y=self:GetCenter()
            local cx,cy=UIParent:GetCenter()
            if not x or not y or not cx or not cy then return end
            local cfg=D.Config()
            cfg.x,cfg.y=math.floor(x-cx+.5),math.floor(y-cy-40+.5)
            bar:ClearAllPoints()
            bar:SetPoint("CENTER",UIParent,"CENTER",cfg.x,cfg.y)
            position(self,defs,-40)
        end)
    end
    hide()
    local cfg=D.Config()
    mover:ClearAllPoints()
    mover:SetPoint("CENTER",UIParent,"CENTER",cfg.x or 0,(cfg.y or -88)+40)
    position(mover,defs,-40)
    mover:Show()
end

local examples={unpack(D.effects,1,5)}
local sample={[1]={expires=18,count=5},[3]={expires=4,count=0},[5]={expires=59,count=0}}
function D.Preview(parent)
    local cfg=D.Config()
    if parent.cells and parent.sampleSize==cfg.size and parent.sampleGap==cfg.gap and parent.sampleLabels==cfg.labels then return end
    parent.sampleSize,parent.sampleGap,parent.sampleLabels=cfg.size,cfg.gap,cfg.labels
    position(parent,examples,0,sample)
end

-- Color changes are visual only. Leave client-owned aura slots and the
-- current target untouched, including when the picker is cancelled.
function D.RefreshColors()
    local cfg=D.Config()
    local function repaint(holder)
        if not holder then return end
        for _,f in ipairs(holder.cells) do B.PaintEdge(f,cfg,f.missing,true) end
    end
    repaint(bar)
    repaint(mover)
    if D.panel then repaint(D.panel.controls.preview) end
end
