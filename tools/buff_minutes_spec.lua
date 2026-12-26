-- The Blizzard button formats and colors its own text before our secure post-hook.
local G={}
AllSetDB={}
local secret={}
function issecretvalue(v) return v==secret end
local hooks,restyles=0,{}
local function flush()
    while #restyles>0 do table.remove(restyles,1)() end
end
function hooksecurefunc(obj,key,hook)
    local old=assert(obj[key])
    hooks=hooks+1
    obj[key]=function(...)
        local a,b=old(...)
        hook(...)
        return a,b
    end
end
local function icon(kind)
    local label={text="",color="normal",shown=true}
    function label:GetText()return self.text end
    function label:IsShown() return self.shown end
    function label:SetText(text)self.text=text end
    local b={Duration=label,auraType=kind}
    function b:UpdateDuration(seconds,original)
        self.timeLeft=seconds
        label.text=original
        label.color=seconds~=secret and seconds<60 and "warning" or "normal"
    end
    return b,label
end
local buff,label=icon("Buff")
local temp=icon("TempEnchant")
local debuff=icon("Debuff")
BuffFrame={auraFrames={buff,temp,{}}}
DebuffFrame={auraFrames={debuff}}
local events={}
function CreateFrame()
    return {
        RegisterEvent=function(_,ev) events[ev]=true end,
        RegisterUnitEvent=function(_,ev) events[ev]=true end,
        UnregisterAllEvents=function() events={} end,
        SetScript=function(_,name,fn) if name=="OnEvent" then G.onEvent=fn end end
    }
end
C_Timer={After=function(_,fn) restyles[#restyles+1]=fn end}
AllSetCore=G
assert(loadfile("AllSet_Buffs/BuffMinutes.lua"))("AllSet_Buffs",{})
local function toggle(on)
    AllSetDB.buffMinutes=on
    G.ApplyBuffMinutes()
    flush()
end
buff:UpdateDuration(6000,"2H")
G.ApplyBuffMinutes()
assert(label.text=="2H" and hooks==0,"new characters leave the display untouched")
toggle(true)
assert(label.text=="100m","use the actual remaining time, not rounded hours")
buff:UpdateDuration(7200,"2h")
assert(label.text=="120m")
buff:UpdateDuration(7140,"2小时")
assert(label.text=="119m")
buff:UpdateDuration(5401,"2h")
assert(label.text=="91m" and label.color=="normal")
buff:UpdateDuration(5400,"90m")
assert(label.text=="90m")
buff:UpdateDuration(59,"59")
assert(label.text=="59" and label.color=="warning")
buff:UpdateDuration(129650,"2d")
assert(label.text=="2d")
temp:UpdateDuration(7200,"2H")
debuff:UpdateDuration(7200,"2H")
assert(temp.Duration.text=="2H" and debuff.Duration.text=="2H")
buff:UpdateDuration(secret,secret)
assert(label.text==secret)
buff:UpdateDuration(7200,"2H")
toggle(false)
assert(label.text=="2H","restore current hours without reload")
local n=hooks
toggle(true)
assert(hooks==n and label.text=="120m")
local later=icon("Buff")
function later:UpdateDuration() self.Duration:SetText("2h") end
later.timeLeft=7200
later:UpdateDuration()
BuffFrame.auraFrames[4]=later
assert(events.UNIT_AURA and events.PLAYER_ENTERING_WORLD)
G.onEvent(nil,"UNIT_AURA","player")
flush()
assert(later.Duration.text=="120m","native buttons created after login")
later.timeLeft=6900
later:UpdateDuration()
assert(later.Duration.text=="115m","stock path can read timeLeft when no argument was supplied")
local inFight=false
function InCombatLockdown() return inFight end
inFight=true
local combatButton=icon("Buff")
combatButton:UpdateDuration(7200,"2h")
BuffFrame.auraFrames[5]=combatButton
G.onEvent(nil,"UNIT_AURA","player")
flush()
assert(combatButton.Duration.text=="2h","defer attaching new buttons in combat")
inFight=false
G.onEvent(nil,"PLAYER_REGEN_ENABLED")
flush()
assert(combatButton.Duration.text=="120m")
toggle(false)
assert(later.Duration.text=="2h" and not next(events))
-- Simulate the engine consuming a rule formatter and a separate color binding.
local up,down,nearest=1,2,3
Enum={NumericRuleFormatRounding={Up=up,Down=down,Nearest=nearest}}
local function formatter()
    return {SetBreakpoints=function(self,p)
        for i=2,#p do assert(p[i].threshold>p[i-1].threshold) end
        self.points=p
    end}
end
C_StringUtil={CreateNumericRuleFormatter=formatter}
local function render(fmt,t)
    local rule
    for _,point in ipairs(fmt.points) do
        if t>=point.threshold then rule=point end
    end
    local step=rule.step or 1
    if rule.rounding==up then t=math.ceil(t/step)*step
    elseif rule.rounding==down then t=math.floor(t/step)*step end
    if not rule.components then return rule.format:format(t) end
    local pieces={}
    for i,c in ipairs(rule.components) do
        pieces[i]=c.div and math.floor(t/c.div) or t%c.mod
    end
    return rule.format:format(unpack(pieces))
end
local key="playerAuraBars_buffs"
local style={applyExtra=function() end,durationColorCurve={}}
local original={}
local AK={styles={[key]=style}}
EllesmereUI={AuraKit=AK}
EllesmereUIDB={}
function AK.GetDurationFormatter()return original end
function AK.BuildDurationTextOpts(fmt,curve,interval)
    return {textFormatter=fmt,textColor=curve,interval=interval}
end
local restricted=false
function AK.CanTouchButton()return not restricted end
function AK.DeferRestyle(k) AK.deferred=k end
local function cell(k)
    local b={opts={textFormatter=original}}
    function b:SetDurationText(fs,opts)
        assert(fs==self.data.duration and not restricted)
        self.opts=opts
    end
    b.data={styleKey=k,duration={},durationFmtS="b",akGroup={}}
    return b
end
local main=cell(key)
local negative=cell("playerAuraBars_debuffs")
AK.styles[negative.data.styleKey]={applyExtra=function()end}
local buttons={main,negative}
function AK.RestyleSoon(k)
    restyles[#restyles+1]=function()
        for _,b in ipairs(buttons) do
            if b.data.styleKey==k then AK.styles[k].applyExtra(b,b.data,AK.styles[k]) end
        end
    end
end
function AK.SetDurationTextSafe(b,f,opts) b:SetDurationText(f,opts); return true,true end
function AK.MakeInitializer(k)
    return function(b)
        buttons[#buttons+1]=b
        local st=AK.styles[k]
        b.data.durationFmtS=nil
        st.applyExtra(b,b.data,st)
        AK.SetDurationTextSafe(b,b.data.duration,AK.BuildDurationTextOpts(original,st.durationColorCurve))
        b.data.durationFmtS="b"
    end
end
-- The player buff style can load later than All Set.
EllesmereUI=nil
toggle(true)
EllesmereUI={AuraKit=AK}
G.onEvent(nil,"ADDON_LOADED","EllesmereUIUnitFrames")
flush()
assert(main.opts.textFormatter~=original,"EUI must bind the default player buff bar")
assert(main.opts.textColor==style.durationColorCurve and negative.opts.textFormatter==original)
local fmt=main.opts.textFormatter
assert(render(fmt,7200)=="120m" and render(fmt,6000)=="100m" and render(fmt,5999)=="100m")
assert(render(fmt,89)=="89" and render(fmt,90)=="2m" and render(fmt,129601)=="2d")
local new=cell(key)
AK.MakeInitializer(key)(new)
assert(new.opts.textFormatter==fmt and new.opts.textColor==style.durationColorCurve)
toggle(false)
assert(main.opts.textFormatter==original and new.opts.textFormatter==original)
-- EUI can rebuild a style on profile switches and defer access in combat.
toggle(true)
local replacement={applyExtra=function()end,durationColorCurve={},durationShowSeconds=true,
    durationPrecisionThreshold=300,durationDecimalThreshold=5,durationUpdateInterval=.1}
AK.styles[key]=replacement
AK.RestyleSoon(key)
flush()
fmt=main.opts.textFormatter
assert(main.opts.interval==.1 and main.opts.textColor==replacement.durationColorCurve)
assert(render(fmt,2.5)=="2.5s" and render(fmt,59)=="59s")
assert(render(fmt,299)=="4:59" and render(fmt,301)=="6m" and render(fmt,7140)=="119m")
restricted=true
toggle(false)
assert(AK.deferred==key and main.opts.textFormatter==fmt)
AK.styles[key]={applyExtra=function()end,durationColorCurve={}}
restricted=false
AK.RestyleSoon(AK.deferred)
flush()
assert(main.opts.textFormatter==original,"restore on a newly replaced style after combat")
assert(main.opts.textColor==AK.styles[key].durationColorCurve)
