-- Simulate the actual event loop. The same player aura snapshot feeds both
-- the existing icon bar and the world buff announcements.
local G,B={UI={}},{ }
AllSetDB={buffManagerEnabled=true}
AllSetGlobalDB={}
local now,level,zone,dead,blocked=100,46,"none",false,false
local current,played,timers,callbacks={}, {},{},{}
function UnitClass()return "德鲁伊","DRUID" end
function UnitLevel()return level end
function IsInInstance()return zone~="none",zone end
function InCombatLockdown()return false end
function UnitIsDeadOrGhost()return dead end
function GetTime()return now end
function CreateFrame()
    return {SetScript=function(_,_,f)callbacks.event=f end,RegisterEvent=function()end,
        RegisterUnitEvent=function()end,UnregisterAllEvents=function()end}
end
function PlaySoundFile(path,channel)
    played[#played+1]={path=path,channel=channel,time=now}
    return true,#played
end
local function timer(delay,fn)
    local t={at=now+delay,run=fn,Cancel=function(self) self.canceled=true end}
    timers[#timers+1]=t
    return t
end
C_Timer={NewTimer=timer,After=timer}
local function advance(duration)
    local limit=now+duration
    for i=1,100 do
        local job
        for _,t in ipairs(timers) do
            if not t.canceled and t.at<=limit and (not job or t.at<job.at) then job=t end
        end
        if not job then now=limit;return end
        job.canceled=true;now=job.at;job.run()
    end
    error("announcement loop")
end
local function trigger(event,unit)
    callbacks.event(nil,event,unit)
    advance(.25)
end
local function aura(id,left)
    local duration=(id==22888 or id==1304452 or id==355363) and 7200 or 3600
    return {spellId=id,expirationTime=now+(left or duration),duration=duration}
end
local function applied(...)
    current={...}
    trigger("UNIT_AURA","player")
end
local function line(n,name)
    assert(played[n] and played[n].path=="Interface\\AddOns\\AllSet_Buffs\\Voices\\"..name..".ogg",
        "Expected "..name.." at "..n..", got "..(played[n] and played[n].path or "silence"))
end
C_Secrets={ShouldAurasBeSecret=function()return blocked end}
C_UnitAuras={GetAuraDataByIndex=function(_,index)assert(not blocked);return current[index] end}
C_Item={GetItemCount=function()return 0 end}
for _,file in ipairs({"Modules","Gear","Data_Prep","Prep"}) do
    assert(loadfile(file..".lua"))("AllSet",G)
end
G.RaidWeaponHands=function()end
G.ApplyBuffMinutes=function()end
G.DetectPrepSpecKey=function()return "DRUID:balance" end
G.prepActivePack={key="test",itemSet={}}
for _,file in ipairs({"Catalog","Tracker","WorldVoice","Events"}) do
    assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B)
end
function B.Render()end
function B.HideBars()end
B.ApplyEnabled()
assert(not B.WorldVoice.Selected() and not B.WorldVoice.Enabled(),"world buff speech must be opt-in even with the bar on")
trigger("PLAYER_ENTERING_WORLD")
advance(4)
applied(aura(460939))
advance(3302)
assert(#played==0 and B.WorldVoice.Config().enabled==nil,"gain and warning must be silent before opt-in")
current={}
B.WorldVoice.Config().enabled=true
B.ApplyEnabled()
assert(B.WorldVoice.Enabled(),"keep an explicit opt-in")
trigger("PLAYER_ENTERING_WORLD")
advance(3)
local dragon=aura(22888,7200)
applied(dragon)
line(1,"sweet_dragon_gain")
assert(played[1].channel=="Master")
applied(dragon)
advance(15)
assert(#played==1)
advance(dragon.expirationTime-now-301)
assert(#played==1,"too early")
advance(2)
line(2,"sweet_dragon_warn")
applied(dragon)
advance(15)
assert(#played==2,"no repeated warning")
print("world buff gain and threshold")
local V=B.WorldVoice
-- Reload, unrelated events, a brief secret snapshot and equivalent IDs.
trigger("PLAYER_ENTERING_WORLD")
trigger("ZONE_CHANGED_NEW_AREA")
applied(aura(355363,dragon.expirationTime-now))
blocked=true;applied()
blocked=false;applied(dragon)
assert(#played==2)
advance(3)
local chief,storm=aura(1304594,3600),aura(460939,3600)
applied(dragon,chief,storm)
line(3,"sweet_chief_gain")
assert(#played==3)
advance(2.5)
line(4,"sweet_storm_gain")
assert(played[4].time-played[3].time>=2.25)
advance(3)
-- One scan may drop a buff when changing subzones.
applied(chief,storm)
applied(dragon,chief,storm)
assert(#played==4,"a one-frame absence must not replay the buff")
advance(3)
dragon=aura(1304452,7200)
applied(dragon,chief,storm)
line(5,"sweet_dragon_gain")
advance(3)
V.Config().chief_warn=false
advance(chief.expirationTime-now-299)
line(6,"sweet_storm_warn")
assert(#played==6)
level=60
trigger("PLAYER_LEVEL_UP",60)
applied(aura(16609,3600),aura(460940,3600))
advance(15)
assert(#played==6)
print("grouping")
-- Audio is independent of the two visual bars if explicitly enabled.
level,zone,current,B.newLevel=37,"none",{},nil -- fresh lower-level character
B.DB().bar=false;B.DB().combatAlerts=false
V.Config().enabled=true
V.Config().voice="lady"
V.Config().channel="SFX"
V.Config().minutes=2
B.ApplyEnabled()
trigger("PLAYER_ENTERING_WORLD")
advance(4)
local city=aura(1304678,3600)
applied(city)
line(7,"lady_storm_gain")
assert(played[7].channel=="SFX" and not B.running)
advance(city.expirationTime-now-122)
assert(#played==7)
advance(3);line(8,"lady_storm_warn")
advance(3)
V.Config().enabled=false
B.ApplyEnabled()
applied(aura(16609,3600))
advance(3)
assert(#played==8)
V.Config().enabled=true
B.ApplyEnabled()
advance(4)
assert(#played==8,"enabling with an existing buff must be silent")
zone="raid";trigger("ZONE_CHANGED_NEW_AREA")
applied(aura(460940,3600))
assert(#played==8)
zone="none";trigger("ZONE_CHANGED_NEW_AREA")
advance(3)
assert(#played==8)
print("voice only")
-- Verify all three spell variants for each effect, independently of
-- player faction, with the real listeners and per-character preferences.
for _,voice in ipairs({"sweet","lady","valet","boss"}) do
    for _,g in ipairs(V.buffs) do
        for _,id in ipairs(g.ids) do
            current,played={},{}
            V.Config().voice=voice
            V.Config()[g.key.."_warn"]=true
            B.ApplyEnabled()
            advance(3)
            local gained=aura(id) -- fresh application, not half of a dragon buff
            applied(gained)
            line(1,voice.."_"..g.key.."_gain")
            trigger("UNIT_AURA","player")
            advance(gained.expirationTime-now-119)
            line(2,voice.."_"..g.key.."_warn")
            trigger("PLAYER_ENTERING_WORLD")
            advance(5)
            assert(#played==2)
        end
    end
end
played,current={},{}
V.Config().voice="sweet"
V.Config().dragon_gain=false
B.ApplyEnabled()
advance(3)
local finalDragon=aura(22888,125)
applied(finalDragon)
assert(#played==0)
advance(6)
line(1,"sweet_dragon_warn")
advance(3)
applied(aura(16609,3600),aura(460939,3600))
line(2,"sweet_chief_gain")
AllSetDB.buffManagerEnabled=false
B.ApplyEnabled()
advance(5)
assert(#played==2,"a queued voice should stop with the module")
print("all variants")
-- A login can return an empty list before the server restores buffs.
AllSetDB.buffManagerEnabled=true
V.Config().dragon_gain=true
V.Config().minutes=5
B.DB().bar=true
played,current={},{}
B.ApplyEnabled()
trigger("PLAYER_ENTERING_WORLD")
local restored=aura(22888,753)
applied(restored)
assert(#played==0,"do not announce an old aura loaded after the login scan")
advance(454)
line(1,"sweet_dragon_warn")
advance(4)
current={}
trigger("PLAYER_ENTERING_WORLD")
applied(aura(1304452,7200))
line(2,"sweet_dragon_gain")
-- Dropping a buff before its warning time must cancel that warning.
advance(3)
applied()
advance(7201)
assert(#played==2)
print("delayed login state")

-- Entering the world may restore each aura in a different update. The
-- server can take arbitrarily long, even when the client is responsive.
for _,bars in ipairs({true,false}) do
    B.DB().bar=bars
    current,played={},{}
    B.ApplyEnabled()
    trigger("PLAYER_ENTERING_WORLD")
    advance(3.5)
    local oldDragon=aura(22888,750)
    applied(oldDragon)
    assert(#played==0,"late dragon from an earlier session must be silent")
    advance(9)
    local oldCity={spellId=460939,expirationTime=now+175,duration=3600}
    applied(oldDragon,oldCity)
    advance(30)
    local oldChief={spellId=16609,expirationTime=now+1800}
    applied(oldDragon,oldCity,oldChief)
    assert(#played==0,"no login speech for staggered buffs or missing duration")
    advance(oldDragon.expirationTime-now-299)
    assert(#played==1,"a restored buff must still warn at the actual threshold")
    line(1,"sweet_dragon_warn")
    advance(4)
    applied(aura(22888,7200),oldChief)
    line(2,"sweet_dragon_gain")
end
print("staggered restoration")

-- An aura may be restored without its timer. Learning the remaining time
-- later is not a crossing, even when it is already lower than the warning.
B.DB().bar=true
played,current={},{{spellId=16609,expirationTime=0}}
B.ApplyEnabled()
trigger("PLAYER_ENTERING_WORLD")
advance(6)
applied(aura(16609,120))
advance(8)
assert(#played==0,"restoring an already-due timer must not speak")
-- A correction to the old remaining time is also not a gain or warning.
applied(aura(16609,1700))
advance(4)
applied(aura(16609,240))
assert(#played==0,"correcting an old timer must not speak")
local old=aura(22888,1300)
applied(old)
advance(5)
applied()
advance(8)
applied(old)
assert(#played==0,"late restoration after temporary loss must not replay a gain")
advance(old.expirationTime-now-299)
line(1,"sweet_dragon_warn")
print("timer recovery")

-- If a genuinely new buff is reported before its timer, defer the
-- announcement until its actual start can be verified.
played,current={},{}
trigger("PLAYER_ENTERING_WORLD")
advance(4)
local freshCity=aura(1304678)
applied({spellId=1304678,expirationTime=0})
assert(#played==0)
advance(1)
applied(freshCity)
line(1,"sweet_storm_gain")
advance(3)
applied(freshCity)
assert(#played==1)
print("new buff delayed timer")

-- A city hand-in refreshes the duration even when the gain audio is
-- suppressed. Compare against the previous expiry at the moment of the
-- refresh (the listener coalesces aura events for 0.18 s).
for _,id in ipairs({460939,460940,1304678}) do
    for _,left in ipairs({3500,2701,2700,2699}) do
        current,played={},{}
        B.ApplyEnabled()
        local storm=aura(id)
        applied(storm)
        line(1,"sweet_storm_gain")
        advance(storm.expirationTime-now-left)
        assert(#played==1,"the 45 minute cutoff is not a countdown warning")
        local fresh=aura(id)
        applied(fresh)
        local expected=left<2700 and 2 or 1
        assert(#played==expected,"Stormwind gain with "..left.." seconds left before refresh")
        if expected==2 then line(2,"sweet_storm_gain") end
        advance(fresh.expirationTime-now-301)
        assert(#played==expected,"discard the previous expiry even after a silent refresh")
        advance(2)
        line(expected+1,"sweet_storm_warn")
    end
end
print("Stormwind cutoff")

-- Judge each hand-in against the most recent one, including same-name
-- spell variants. Do not announce simply because 45 minutes remain.
current,played={},{}
B.ApplyEnabled()
applied(aura(460939))
advance(600)
applied(aura(1304678))
advance(600)
applied(aura(460940))
advance(901)
assert(#played==1,"repeated quiet refreshes must reset the comparison")
applied(aura(460939))
line(2,"sweet_storm_gain")
advance(3)
applied()
advance(3)
applied(aura(460939))
line(3,"sweet_storm_gain")
for _,other in ipairs({{16609,"chief"},{22888,"dragon"}}) do
    current,played={},{}
    B.ApplyEnabled()
    applied(aura(other[1]))
    advance(60)
    applied(aura(other[1]))
    line(2,"sweet_"..other[2].."_gain")
end
print("independent refresh policies")
