-- Read-only target tracking, exercised with native and compatibility clients.
local G,B={UI={}},{}
AllSetCore,AllSetDB=G,{buffManagerEnabled=true}
local mode,target,dead,attackable,locked,now="party",true,false,true,false,100
function UnitClass() return "潜行者","ROGUE" end
function UnitLevel() return 60 end
function UnitExists(unit) assert(unit=="target");return target end
function UnitCanAttack(a,b) assert(a=="player" and b=="target");return attackable end
function UnitIsDeadOrGhost(unit) assert(unit=="target");return dead end
function IsInInstance() return mode~="none",mode end
function G.IsModuleEnabled(key) return key=="buffs" and AllSetDB.buffManagerEnabled end
function InCombatLockdown() return locked end
function GetTime() return now end
local function loadPart(file)
    assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B)
end
loadPart("Tracker")
loadPart("Display")
loadPart("TargetDebuffs")
local D=B.Debuffs
local defs=D.Selected()
assert(#defs==10 and #D.effects>=20)
local seeds={11597,9907,11556,11581,24977,11717,1311680,13224,20346,20355}
for i,id in ipairs(seeds) do assert(defs[i].ids[id],"Fojji group "..i) end
assert(D.Wanted())
mode="raid";assert(D.Wanted())
for _,zone in ipairs({"none","pvp","arena","scenario"}) do
    mode=zone;assert(not D.Wanted(),zone)
end
mode="party";attackable=false;assert(not D.Wanted())
attackable=true;dead=true;assert(not D.Wanted())
dead=false;target=false;assert(not D.Wanted())
target=true;locked=true;assert(D.Wanted())
locked=false
D.Config().scope="raid";assert(not D.Wanted())
D.Config().scope="all";mode="none";assert(D.Wanted())
mode="party";D.Config().scope=nil
D.Config().enabled=false;assert(not D.Wanted())
D.Config().enabled=true
AllSetDB.buffManagerEnabled=false;assert(not D.Wanted())
AllSetDB.buffManagerEnabled=true
D.SetEffect("armor",false)
D.SetEffect("mark",true)
assert(not D.Selected()[1].ids[11597] and #D.Selected()==10)
D.SetEffect("armor",nil);D.SetEffect("mark",nil)
assert(#D.Selected()==10 and D.Selected()[1].ids[11597])


local sentinel={}
function issecretvalue(v) return rawequal(v,sentinel) end
local data={}
local scans=0
C_UnitAuras={GetAuraDataByIndex=function(unit,i,filter)
    assert(unit=="target" and filter=="HARMFUL")
    scans=scans+1
    return data[i]
end}
local function debuff(id,t,n)
    return {spellId=id,expirationTime=t and now+t or 0,applications=n,sourceUnit="raid7",icon=42}
end
data={debuff(11597,18,4),debuff(11198,7),debuff(11717,65),debuff(440667,12),debuff(24977,3),debuff(1311680,nil,1)}
local rows=D.Read(defs,now)
assert(scans==#data+1,"one pass over the current target")
assert(rows.armor.id==11597 and rows.armor.count==4 and rows.armor.expires==118)
assert(rows.reckless.id==11717 and rows.faerie.id==11717 and rows.power.id==440667)
assert(rows.elements.expires==0 and rows.hit.expires==103 and rows.wisdom==nil)
assert(D.Time(18)=="18" and D.Time(65)=="1:05" and D.Time(.1)=="1")
data={debuff(8647,60,1),debuff(11597,5,1),debuff(13224,9,3)}
local nextTarget=D.Read(defs,now)
assert(nextTarget.armor.id==8647 and nextTarget.wound.count==3 and not nextTarget.reckless)
data={{spellId=sentinel,applications=sentinel,expirationTime=sentinel},debuff(11597,12,2)}
rows=D.Read(defs,now)
assert(rows.unknown and rows.armor.id==11597)
C_Secrets={ShouldAurasBeSecret=function()return true end}
scans=0
assert(D.Read(defs,now).unknown and scans==0)
C_Secrets=nil
data={}


-- Test the real event, filter, fallback countdown and hide paths.
local views,frameScripts={},{}
local stub={}
local function noop() end
local function frame(name,parent)
    local f={scripts={},shown=true,parent=parent}
    if name then views[name]=f end
    return setmetatable(f,{__index=function(_,k)
        if stub[k] then return stub[k] end
        if k:match("^Set") or k:match("^Enable") or k:match("^Register") or k:match("^Unregister") or k:match("^Clear") then return noop end
    end})
end
function stub:SetScript(ev,fn) self.scripts[ev]=fn;if ev=="OnEvent" then frameScripts.event=fn end end
function stub:CreateTexture() return frame(nil,self) end
function stub:Show() self.shown=true end
function stub:Hide() self.shown=false end
function stub:IsShown() return self.shown end
function stub:IsVisible() return self.shown end
function stub:SetText(v) self.text=v end
function stub:GetFrameLevel() return 4 end
function stub:SetShown(v) self.shown=v end
function stub:SetTexture(v) self.iconID=v end
function stub:SetSize(w,h) self.w,self.h=w,h end
function stub:SetPoint(p,rel,rp,x,y) if p=="CENTER" then self.x,self.y,self.relative=x,y,rel end end
function stub:SetColorTexture(r,g,b,a) self.rgb={r,g,b,a} end
function stub:CreateAnimationGroup()
    local g=frame(nil,self)
    self.motion=g
    function g:CreateAnimation(kind) assert(kind=="Alpha");return frame() end
    function g:Play() self.playing=true end
    function g:IsPlaying() return self.playing end
    function g:Stop() self.playing=false end
    return g
end
function stub:SetDesaturated(v) self.grey=v end
function CreateFrame(kind,name,parent) return frame(name,parent) end
UIParent=frame()
G.UI.MakeLabel=function(p) return frame(nil,p) end
G.UI.Accent=function() return 0,1,1 end
G.UI.RegisterSurface=noop
local scheduled
C_Timer={NewTimer=function(delay,fn)
    local t={run=fn,delay=delay,Cancel=function(self) self.cancelled=true end}
    scheduled=t;return t
end}
local function event(e,unit) frameScripts.event(nil,e,unit) end
data={debuff(11597,4,5)}
D.Apply()
local bar=assert(views.AllSetTargetDebuffs)
assert(bar.shown and bar.cells[1].time.text=="4" and bar.cells[1].stacks.text=="5")
local firstTimer=assert(scheduled)
data={}
event("PLAYER_TARGET_CHANGED")
assert(bar.shown and bar.cells[1].icon.grey and bar.cells[1].time.text=="" and bar.cells[1].stacks.text=="")
assert(firstTimer.cancelled)
local cfg=D.Config()
cfg.highlight,cfg.highlightColor,cfg.gap="pulse","32CDFF",4
D.Apply()
local edge=bar.cells[1].edge
assert(edge.rgb[3]==1 and edge.rgb[1]==50/255 and edge.motion.playing)
G.UI.IsReducedMotion=function() return true end
D.RefreshColors()
assert(not edge.motion.playing and edge.rgb[3]==1,"reduced motion uses a static edge")
G.UI.IsReducedMotion=nil
D.RefreshColors()
assert(edge.motion.playing)
assert(bar.cells[2].x-bar.cells[1].x==36)
data={debuff(11198,56,0)}
event("UNIT_AURA","target")
assert(bar.cells[1].time.text=="56" and not bar.cells[1].icon.grey)
assert(not edge.motion.playing and edge.rgb[3]<1,"stop pulsing immediately when covered")
data={}
now=now+57
scheduled.run()
assert(bar.cells[1].icon.grey)
assert(edge.motion.playing)
data={{spellId=sentinel}}
event("UNIT_AURA","target")
assert(not edge.motion.playing and bar.cells[1].time.text=="?","unknown is not missing")
data={}
cfg.highlight="off"
D.Apply()
assert(not edge.motion.playing and edge.rgb[3]<1 and edge.rgb[4]==1,"neutral frame stays visible")
cfg.highlight,cfg.highlightColor,cfg.gap=nil,nil,nil
dead=true;event("UNIT_HEALTH","target");assert(not bar.shown)
dead=false;event("PLAYER_TARGET_CHANGED");assert(bar.shown)
attackable=false;event("UNIT_FACTION","target");assert(not bar.shown)
attackable=true;mode="none";event("PLAYER_ENTERING_WORLD");assert(not bar.shown)
mode="party";event("ZONE_CHANGED_NEW_AREA");assert(bar.shown)
do
    data={debuff(11597,28,5)}
    event("UNIT_AURA","target")
    D.Unlock(true)
    local mover=views.AllSetDebuffMover
    local first=mover.cells[1]
    assert(first.time.text=="28" and first.stacks.text=="5","preserve the visible target effects in the moving preview")
    mover.StartMoving,mover.StopMovingOrSizing=noop,noop
    mover.scripts.OnDragStart(mover)
    mover.x,mover.y=140,210
    D.Apply()
    assert(first.relative==mover and mover.x==140 and mover.y==210 and first.y==-40,"do not snap to the saved position mid-drag")
    assert(cfg.x==nil and cfg.y==nil and mover.shown and not bar.shown)
    D.Unlock(false)
    data={}
end
AllSetDB.buffManagerEnabled=false
D.Apply()
assert(not bar.shown)


-- Native target slots draw restricted effects without returning aura data to Lua.
local native,added=nil,0
local create=CreateFrame
AuraContainerInbound={}
function CreateFrame(kind,...)
    local f=create(kind,...)
    if kind=="AuraContainer" then
        assert(not locked)
        native=f
        f.slots={}
        f.SetUnit=function(self,u) assert(u=="target");self.unit=u end
        f.SetAuraSlotEnabled=function(self,k,on) assert(not locked);self.slots[k].enabled=on end
        f.AddAuraSlot=function(self,k,filter,options)
            assert(filter=="HARMFUL" and not locked)
            local slot=frame()
            slot.ids=options.candidateFilters.includeSpellIDs
            slot.SetIcon=function(self,v) self.image=v end
            slot.SetDurationCooldown=function(self,v) self.cooldown=v end
            slot.SetDurationText=function(self,v,o) self.time=v;self.formatter=o.textFormatter end
            slot.SetApplicationCount=function(self,v) self.stacks=v end
            self.slots[k]=slot
            options.initializeFrame(slot)
            added=added+1
            return slot
        end
    end
    return f
end
C_StringUtil={CreateNumericRuleFormatter=function() return {SetBreakpoints=noop} end}
Enum={NumericRuleFormatRounding={Up=1}}
AllSetDB.buffManagerEnabled=true
scans=0
D.Apply()
assert(native and native.unit=="target" and added==10 and scans==0,"native path needs no Lua reads")
local armor=native.slots.armor
assert(armor.ids[11597] and armor.ids[11198] and armor.image and armor.cooldown and armor.stacks and armor.time)
assert(native.slots.faerie.ids[11717] and native.slots.reckless.ids[11717])
locked=true
C_Secrets={ShouldAurasBeSecret=function()return true end}
event("UNIT_AURA","target")
target=false;event("PLAYER_TARGET_CHANGED")
assert(not bar.shown)
target=true;event("PLAYER_TARGET_CHANGED")
assert(bar.shown and scans==0 and added==10)
assert(not D.SetEffect("armor",false))
locked=false
D.SetEffect("armor",false);D.SetEffect("mark",true);D.Apply()
assert(native.slots.armor.enabled==false and native.slots.mark.ids[14325] and added==11)
D.Apply()
assert(added==11 and native.slots.armor.enabled==false,"layout changes reuse native slots")
AllSetDB.buffManagerEnabled=false
D.Apply()
assert(not bar.shown)


-- Moving is visual and only possible outside lockdown. A zone change keeps
-- the saved anchor but must never leave a preview open in combat.
AllSetDB.buffManagerEnabled=true
mode="none"
D.Apply()
assert(not bar.shown)
D.Unlock(true)
local handle=assert(views.AllSetDebuffMover)
assert(handle.shown and not bar.shown)
local function checkStrip(strip)
    local a,b=strip.cells[1],strip.cells[2]
    assert(a.w==32 and b.x-a.x==34,"a 2px gap even when labels are enabled")
    assert(a.caption.text~="" and a.caption.text==bar.cells[1].caption.text,"matching compact labels")
    assert(a.edge.rgb[1]==1 and a.edge.rgb[2]<.5 and a.icon.grey,"missing effect has a red edge")
end
checkStrip(bar)
checkStrip(handle)
cfg.gap,cfg.size,cfg.labels,cfg.cols=0,24,false,4
D.Apply()
assert(handle.shown and D.unlocked and handle.cells[1].caption.text=="")
assert(handle.cells[2].x-handle.cells[1].x==24 and handle.cells[5].y==handle.cells[1].y-24)
assert(handle.cells[9].x==-12 and handle.cells[10].x==12,"center the last partial row")
cfg.highlightColor="00FF00"
D.RefreshColors()
assert(handle.cells[1].edge.rgb[2]==1 and bar.cells[1].edge.rgb[2]==1)
cfg.gap,cfg.size,cfg.labels,cfg.cols,cfg.highlightColor=nil,nil,nil,nil,nil
D.Apply()
mode="party";event("ZONE_CHANGED_NEW_AREA")
assert(handle.shown and not bar.shown,"no double rendering while the handle is open")
handle.StartMoving=noop
handle.StopMovingOrSizing=noop
UIParent.GetCenter=function() return 500,300 end
handle.GetCenter=function() return 620,280 end
handle.scripts.OnDragStart(handle)
handle.scripts.OnDragStop(handle)
assert(D.Config().x==120 and D.Config().y==-60)
locked=true;event("PLAYER_REGEN_DISABLED")
assert(not handle.shown and not D.unlocked and bar.shown)
locked=false
D.Config().enabled=false
D.Apply()
assert(native.slots.mark.enabled==false,"turning off the target bar must release native watches")
