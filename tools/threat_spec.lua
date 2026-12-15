-- Standalone Forever combat events. Third return is progress toward pulling,
-- fourth is relative to the current tank, fifth is already in threat points.
local enabled,combat,role,main,clock,reads,sounds=true,false,"DAMAGER",false,0,0,0
local frame,shown,hidden,timers,units,plates=nil,nil,nil,{},{},{}
local unknown={}
function wipe(t) for k in pairs(t) do t[k]=nil end end
function issecretvalue(v) return v==unknown end
function UnitExists(u) return units[u]~=nil end
function UnitCanAttack(_,u) return not units[u].friendly end
function UnitIsPlayer(u) return units[u].player end
function UnitIsDeadOrGhost(u) return units[u] and units[u].dead end
function UnitIsUnit(a,b)
    local u=a:match("^(.-)target$")
    return u and units[u] and units[u].aim==b or false
end
function UnitAffectingCombat(u) return units[u] and not units[u].idle end
function UnitThreatSituation(who,u)
    assert(who=="player" and combat)
    return units[u].situation
end
function UnitGroupRolesAssigned() return role end
function GetPartyAssignment(k) return k=="MAINTANK" and main end
function GetTime() return clock end
function InCombatLockdown() return combat end
function UnitName(u) return units[u].name end
function UnitGUID(u) return units[u].id or u end
function UnitDetailedThreatSituation(who,u)
    assert(who=="player" and combat)
    reads=reads+1
    local m=units[u]
    if m.error then error("unavailable") end
    return m.tanking,m.status,m.pct,m.raw,m.value
end
C_NamePlate={GetNamePlates=function()return plates end}
C_Timer={After=function(delay,fn)table.insert(timers,{at=clock+delay,fn=fn})end}
local function advance(elapsed)
    local untilAt=clock+elapsed
    for i=1,100 do
        table.sort(timers,function(a,b)return a.at<b.at end)
        local t=timers[1]
        if not t or t.at>untilAt then clock=untilAt;return end
        clock=table.remove(timers,1).at
        t.fn()
    end
    error("timer loop")
end
function CreateFrame()
    frame={events={}}
    function frame:SetScript(k,f) self[k]=f end
    function frame:RegisterEvent(k) self.events[k]=true end
    function frame:RegisterUnitEvent(k,u) assert(u=="player"); self.events[k]=true end
    function frame:UnregisterAllEvents() self.events={} end
    return frame
end
local function fire(k,...) if frame.events[k] then frame:OnEvent(k,...) end end
function PlaySound()sounds=sounds+1 end
SOUNDKIT={RAID_WARNING=1}
local spec="damage"
AllSetDB={}
AllSetCore={IsModuleEnabled=function(k)return enabled and k=="threat" end,
    DetectBestGearSpecKey=function()return spec end,GEAR_SPEC_BY_KEY={tank={role="tank"},damage={role="melee"}}}
local T={}
function T.Display(pct,value,name,aggro,guid,gap,seconds,signal)
    shown={pct=pct,value=value,name=name,aggro=aggro,guid=guid,gap=gap,seconds=seconds,signal=signal}
end
function T.Clear(immediate) hidden=immediate;shown=nil end
function T.EndPreview() end
assert(loadfile("AllSet_Threat/Threat.lua"))("AllSet_Threat",T)
T.ApplyEnabled()
local cfg=T.Options()
assert(cfg.threshold==75 and cfg.scope==1 and cfg.amount and cfg.hideTank and not cfg.sound)
assert(cfg.minThreat==2000 and cfg.forecast==2)
local m={pct=75,raw=97.5,value=12680,name="守卫"}
units.target=m
local function threat()
    fire("UNIT_THREAT_LIST_UPDATE","target")
    advance(.15)
end
threat()
assert(reads==0 and not shown)
combat=true
fire("PLAYER_REGEN_DISABLED")
advance(.15)
assert(not shown and reads>0,"75 exactly must stay hidden")
m.pct=75.1
-- The same mob may be reported as a nameplate instead of "target".
fire("UNIT_THREAT_LIST_UPDATE","nameplate7")
advance(.15)
assert(shown and shown.pct==75.1 and shown.value==12680 and not shown.aggro)
assert(shown.gap==4204 and not shown.seconds)
m.value=2000
threat()
assert(not shown,"filter includes the configured minimum")
m.tanking,m.pct,m.value=true,0,73
threat()
assert(shown and shown.aggro and shown.pct==100 and shown.value==73,"confirmed aggro bypasses the minimum")
m.tanking,m.pct,m.situation=false,nil,3
threat()
assert(shown and shown.aggro and not shown.gap,"EUI's aggro state overrides stale details")
m.error=true
threat()
assert(shown and shown.aggro and not shown.value,"status survives a failed detailed query")
m.error,m.situation,m.status,m.tanking=false,nil,3,false
threat()
assert(shown and shown.aggro,"detailed status can also confirm aggro")
m.status,m.situation,m.value=nil,2,unknown
threat()
assert(shown and shown.signal=="near" and not shown.aggro and not shown.pct,"EUI near state alone is not confirmed OT")
m.situation=unknown
threat()
assert(not shown)
m.aim="player"
fire("UNIT_TARGET","target")
advance(.2)
assert(shown and shown.signal=="targeted" and not shown.aggro and not shown.pct,"being targeted does not imply 100%")
m.aim="party1"
fire("UNIT_TARGET","target")
advance(.2)
assert(not shown)
m.situation=3
fire("UNIT_HEALTH","player")
advance(.15)
assert(shown and shown.aggro,"player health changes wake a missed target update")
m.aim="player"
m.situation,m.idle=nil,true
threat()
assert(not shown,"idle NPCs do not trigger a target warning")
m.idle=nil
m.situation,m.tanking,m.aim,m.pct=nil,nil,nil,75.1
m.value=2001
threat()
assert(shown and shown.value==2001)
cfg.minThreat=0
m.value=20
threat()
assert(shown and shown.value==20,"zero disables the filter")
cfg.minThreat=2000
m.value=12680
local n=reads
for i=1,100 do fire("UNIT_THREAT_LIST_UPDATE","target") end
advance(.13)
assert(reads<=n+2,"coalesce bursts")
m.pct=74
threat()
assert(not shown and not hidden,"normal drop uses a fade")
for _,bad in ipairs({unknown,0/0,-1}) do
    m.pct=bad
    threat()
    assert(not shown)
end
m.pct,m.value,m.name=93,unknown,unknown
threat()
assert(shown and not shown.value and not shown.name and not shown.gap and not shown.seconds)
m.pct,m.tanking,m.value=100,false,41000
threat()
assert(not shown.aggro and sounds==0 and not shown.gap and not shown.seconds)
m.tanking=true
threat()
assert(shown.aggro and sounds==0 and not shown.gap)
cfg.sound,cfg.scope=true,2
m.tanking,m.pct,m.name=false,82,"当前目标"
units.boss1={pct=84,name="首领"}
units.nameplate1={pct=96,value=12900,name="巡逻兵"}
units.nameplate2={pct=100,tanking=true,player=true}
units.nameplate3={pct=99,dead=true}
plates={{namePlateUnitToken="nameplate1"},{namePlateUnitToken="nameplate2"},{namePlateUnitToken="nameplate3"}}
T.Reconfigure()
advance(.2)
assert(shown.name=="巡逻兵" and shown.value==12900)
units.nameplate4={pct=100,tanking=false,name="小怪",value=1800}
fire("NAME_PLATE_UNIT_ADDED","nameplate4")
advance(.2)
assert(shown.name=="巡逻兵" and sounds==0,"filter before ranking enemies or playing sound")
units.nameplate4.situation=3
threat()
assert(shown.name=="小怪" and shown.aggro and shown.value==1800 and sounds==1)
threat();threat()
assert(sounds==1,"no repeated sound while tanking")
fire("NAME_PLATE_UNIT_REMOVED","nameplate4")
advance(.2)
assert(shown.name=="巡逻兵")
units.nameplate1.friendly=true
threat()
assert(shown.name=="首领")
units.boss1.error=true
threat()
assert(shown.name=="当前目标")
cfg.scope=1
T.Reconfigure()
advance(.2)
assert(shown and shown.guid=="target")
units.nameplate7={name="追兵",value=100,pct=99,situation=1}
fire("NAME_PLATE_UNIT_ADDED","nameplate7")
advance(.2)
assert(shown.guid=="target","other mobs' ordinary percentages stay hidden")
local before=reads
threat()
assert(reads==before+1,"unrelated plates should not be polled for routine target updates")
units.nameplate7.situation=3
fire("UNIT_THREAT_SITUATION_UPDATE","nameplate7")
advance(.2)
assert(shown.aggro and shown.name=="追兵" and shown.value==100)
units.target=nil
fire("PLAYER_TARGET_CHANGED")
advance(.2)
assert(shown.aggro and shown.name=="追兵","losing selection must not lose the attacker")
units.target=m
cfg.scope=0
T.Reconfigure()
fire("UNIT_THREAT_LIST_UPDATE","nameplate7")
advance(.2)
assert(shown.guid=="target" and not shown.aggro,"strict mode respects selection")
cfg.scope=1
T.Reconfigure()
role="TANK"
fire("PLAYER_ROLES_ASSIGNED")
advance(.2)
assert(not shown)
role="NONE";spec="tank"
fire("PLAYER_ROLES_ASSIGNED")
advance(.2)
assert(not shown,"unassigned tank specialization")
spec="damage";main=true
fire("GROUP_ROSTER_UPDATE")
advance(.2)
assert(not shown)
cfg.hideTank=false
T.Reconfigure()
advance(.2)
assert(shown)
m.dead=true
threat()
assert(not shown)
m.dead=false
threat()
assert(shown)
fire("UNIT_THREAT_LIST_UPDATE","target")
combat=false
fire("PLAYER_REGEN_ENABLED")
assert(not shown and hidden)
n=reads
advance(5)
assert(reads==n and #timers==0,"no work after combat")
AllSetDB.threat.threshold=85
combat=true
fire("PLAYER_REGEN_DISABLED")
advance(.2)
assert(not shown)
m.situation=3
advance(.6)
assert(shown and shown.aggro,"recheck once when threat data arrives after combat starts")
m.situation=nil
m.pct=86
threat()
assert(shown)
-- Measure the change in the actual pull gap, not the player's TPS alone.
-- At 1.1 * 10000, the gap is 2000. Over 2s the player gains
-- 1600 and the tank gains 1000, so only 500 of the gap closes.
cfg.threshold=75
local function update(player,tank,factor)
    m.value=player
    m.raw=100*player/tank
    m.pct=m.raw/factor
    threat()
end
m.id="mob-A"
update(9000,10000,1.1)
assert(shown.gap==2000 and not shown.seconds)
advance(.85)
update(9800,10500,1.1)
advance(.85)
update(10600,11000,1.1)
assert(shown.gap==1500 and shown.seconds==6,"net 250 per second, six seconds remaining")
advance(.85)
update(10600,11200,1.1)
assert(shown.gap==1720 and not shown.seconds,"moving away from OT")
update(11440,11200,1.3)
assert(shown.gap==3120 and not shown.seconds,"range change resets estimate")
advance(1)
update(12000,11200,1.3)
assert(shown.seconds)
m.id="mob-B"
update(12200,11200,1.3)
assert(shown.gap==2360 and not shown.seconds,"never inherit another enemy's history")
advance(1.1)
update(12500,11200,1.3)
assert(shown.seconds)
advance(4.5)
assert(not shown.seconds,"do not keep a stale ETA")
update(11700,11100,1.3)
assert(not shown.seconds,"threat loss clears previous rate")
-- Slow swings should be able to produce an estimate. Individual combat
-- events between estimate updates should not blink the time on and off.
m.id="slow"
update(9000,10000,1.1)
advance(2.35)
update(9500,10000,1.1)
assert(shown.gap==1500 and shown.seconds==8,"2.5 second swing")
update(9500,10020,1.1)
assert(shown.seconds==8 and shown.gap==1522,"keep ETA steady between samples")
advance(1.2)
assert(not shown.seconds,"rising gap suppresses ETA")
m.id="gradual"
update(9000,10000,1.1)
for i=1,6 do
    advance(.85)
    update(9000+i*200,10000+i*100,1.1)
end
assert(shown.gap==1460 and shown.seconds==16,"steady trend over the smoothing window")
m.id="marginal"
update(9000,10000,1.1)
advance(1)
update(9115,10100,1.1)
assert(not shown.seconds,"unrealistically long estimates stay hidden")
cfg.forecast=1
cfg.amount=false
update(12000,11200,1.3)
assert(shown.gap==2560 and not shown.seconds and not shown.value)
cfg.forecast=0
update(12000,11200,1.3)
assert(not shown.gap and not shown.seconds)
enabled=false
T.ApplyEnabled()
assert(not shown and not next(frame.events))
advance(2)
assert(#timers==0)
AllSetDB.threat={multi=true,threshold=81}
assert(T.Options().scope==2 and T.Options().threshold==81)
AllSetDB.threat={multi=false,threshold=85}
assert(T.Options().scope==1 and T.Options().threshold==85)
print("PASS: threat thresholds, net pull gap and ETA, role, nameplates, secret values, combat and throttling")
