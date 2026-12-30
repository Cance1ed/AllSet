-- Exercise the same transitions the game events feed into the tracker.
local name = "AllSet_InstanceGuard"
AllSetCore, AllSetDB, AllSetInstanceDB = {}, {}, nil
local G, I = AllSetCore, {}
assert(loadfile("Modules.lua"))("AllSet",G)
local clock = 1000000
function GetServerTime() return clock end
function UnitName() return "牧师" end
function GetRealmName() return "服务器" end
local function loadTracker()
    I = {}
    assert(loadfile(name .. "/Tracker.lua"))(name, I)
end
loadTracker()
local brd = {map=230,name="黑石深渊",kind="party"}
local outside = {kind="none"}
local function visit(place, elapsed)
    clock = clock + (elapsed or 0)
    I.Visit(place)
    return I.Status()
end
assert(visit(outside).used == 0)
assert(visit(brd).used == 1)
assert(visit(brd, 10).used == 1, "duplicate zone event")
loadTracker()
assert(visit(brd, 20).used == 1, "reload in a dungeon")
assert(visit(outside, 600).used == 1)
assert(visit(brd, 90).used == 1, "same dungeon, no reset")
assert(visit({kind="raid",map=409,name="熔火之心"},15).used == 1)
assert(not I.Status().inside and I.Status().nextAt==clock+3600,"raid transition closes the dungeon")
assert(visit({kind="pvp",map=489,name="战歌峡谷"}).used == 1)
print("PASS: instance transitions, raids, repeated gates and reloads")

local function reset()
    AllSetDB,AllSetInstanceDB={},nil
    loadTracker()
end
do
    local team={kind="party",map=230,name="黑石深渊",difficulty=1,group={A=true,B=true}}
    local empty={kind="party",map=230,name=team.name,difficulty=1,group={}}
    local corpse={kind="party",map=230,name=team.name,difficulty=1,group={C=true},ghost=true}
    reset()
    visit(team);I.ObserveInstance("100")
    for i=1,4 do
        visit(outside,10);visit(i%2==0 and team or empty,10)
        I.ObserveInstance("100")
    end
    assert(I.Status().used==1 and I.Status().daily==1,"BRD: transient empty rosters must not duplicate a visit")
    visit(outside,1);visit(empty,1);I.ObserveInstance("noise")
    assert(I.Status().used==1 and I.Status().inside.uid=="100","no isolated ID split during a roster gap")
    visit(outside,10);visit(corpse,20)
    I.ObserveInstance("101")
    assert(I.Status().used==1 and I.Status().inside.uid=="100","no new copy on a corpse run")
    visit(outside,10);visit(team,20);I.ObserveInstance("100")
    assert(I.Status().used==1,"the original roster survives a corpse run")
    visit(outside,10)
    local firstExit=clock
    assert(I.Message("黑石深渊已被重置。")=="reset")
    visit(team,20);I.ObserveInstance("200")
    for i=1,3 do
        visit(outside,10);visit(team,10)
        I.ObserveInstance(tostring(200+i))
    end
    local state=I.Status()
    assert(state.used==2 and state.daily==2 and #state.history==2 and state.readyAt==firstExit+3600,
        "at capacity, repeated returns must preserve the first exit and use no additional slots")
    visit(outside,10)
    local secondExit=clock
    visit(team,20);I.ObserveInstance("100")
    state=I.Status()
    assert(state.used==2 and state.inside.uid=="100" and state.readyAt==secondExit+3600,
        "a known copy must reopen its own timer, not the other one")
    visit(outside,10);visit(team,10);I.ObserveInstance("200")
    assert(I.Status().used==2 and I.Status().inside.uid=="200")
    loadTracker()
    assert(visit(team,10).used==2)
    visit(outside,10)
    assert(I.Message("黑石深渊已被重置。")=="reset")
    assert(visit(team,10).used==3,"real resets remain visible even with a smaller configured limit")

    reset()
    visit(team);I.ObserveInstance("100");I.DungeonKill(1001)
    visit(outside,15)
    local exit=clock
    I.Correct(1)
    visit(team,10);I.ObserveInstance("101")
    assert(I.Status().used==2)
    assert(I.DungeonKill(1001) and I.Status().inside.uid=="101" and I.Status().used==3,
        "a fresh kill can confirm a change previously deferred at the cap")
    assert(I.Status().history[3].left==exit)

    reset()
    visit(team); I.ObserveInstance("700")
    visit(outside,10);visit(team,10);I.ObserveInstance("701")
    assert(I.Status().used==2,"a changed copy under the limit is still detected")
    reset()
    local other={kind="party",map=2994,name="奥卡兹监狱",difficulty=1,group=team.group}
    visit(team);I.ObserveInstance("700")
    visit(outside,10);visit(other,10);I.ObserveInstance("800")
    visit(outside,10);visit(team,10);I.ObserveInstance("700")
    assert(I.Status().daily==2 and I.Status().inside.uid=="700","return to an earlier instance")
end
print("PASS: Blackrock Depths reentry, missing rosters, alternating known copies and limit recovery")
do
    reset()
    local ledger,rule,cursor=I.DB()
    local function oldRun(id,uid,reason,player)
        return {id=id,uid=uid,name=brd.name,kind="party",map=230,owner=I.Character(),
            player=player or I.PlayerName(),reason=reason,entered=clock-100+id*10,left=clock-96+id*10}
    end
    ledger.runs={oldRun(1,"A","进入副本"),oldRun(2,"B","新实例"),oldRun(3,"A","新实例"),
        oldRun(4,"B","新实例"),oldRun(5,"A","队伍变化")}
    ledger.runs[5].left=nil
    ledger.nextID,cursor.lastID=6,5
    loadTracker()
    local state=I.Status()
    assert(state.used==2 and state.daily==2 and state.inside.uid=="A" and #state.history==2)
    assert(state.readyAt==ledger.runs[4].left+3600 and state.inside.entered==clock-90)
    rule.fromEnter=true
    assert(I.Status().readyAt==clock-90+3600)
    loadTracker()
    assert(I.Status().used==2,"reloading the same corrected history is idempotent")
    ledger.runs[6]=oldRun(6,"B","重置后进入")
    ledger.runs[7]=oldRun(7,"B","队伍变化","另一角色")
    loadTracker()
    assert(I.Status().daily==4,"no merges across resets or characters")
end
reset()
local hyjal={kind="raid",map=2981,name="海加尔峰",difficulty=242,group={A=true}}
local depths={kind="raid",map=3052,name="深穴",difficulty=243,group={B=true}}
for _,fromEnter in ipairs({false,true}) do
    reset()
    local ledger,options=I.DB()
    options.fromEnter=fromEnter
    local lock={name=hyjal.name,difficulty=242,lockout=51,expires=clock+7200}
    ledger.raids[I.PlayerName()]={lock}
    assert(visit(hyjal).used==0 and not I.Status().inside)
    I.Suspend()
    loadTracker()
    assert(visit(hyjal,5).used==0)
    visit(outside,120)
    hyjal.ghost=true
    visit(hyjal,20)
    hyjal.ghost=false
    lock.lockout=52
    visit(depths,30)
    visit({kind="arena",name="竞技场",map=1})
    local empty=I.Status()
    assert(#ledger.runs==0 and empty.daily==0 and not empty.canUndo and not empty.nextAt and not empty.readyAt)
    assert(not I.Correct(-1) and ledger.raids[I.PlayerName()][1]==lock)
    visit(brd)
    local entered=clock
    local reached=visit(hyjal,15)
    local expires=(fromEnter and entered or clock)+3600
    assert(reached.used==1 and not reached.inside and reached.nextAt==expires)
    assert(visit(depths,20).nextAt==expires and #ledger.runs==1)
    assert(visit(brd,10).used==1,"detour through a raid does not reset the dungeon")
    visit(outside,5)
    assert(I.Message("黑石深渊已被重置。"))
    assert(visit(depths,1).reset and visit(brd,1).used==2)
end
print("PASS: raids, corpse runs, lockouts and PvP never spend a dungeon entry")

reset()
do
    local ledger,_,v=I.DB()
    ledger.nextID=4
    ledger.runs={
        {id=1,owner=I.Character(),entered=clock-30,left=clock-20,name="旧小队本"},
        {id=2,owner="其他角色",kind="raid",entered=clock-15,left=clock-10,name="深穴"},
        {id=3,owner=I.Character(),kind="raid",entered=clock-10,name="海加尔峰",series="团本"}}
    v.lastID,v.reset,v.group,v.departed,v.reentry=3,true,{A=true},true,{}
    loadTracker()
    local s=I.Status()
    assert(s.used==1 and s.daily==1 and #s.history==1 and s.nextAt==clock+3580)
    assert(not s.inside and not s.reset and not s.series["团本"] and not v.lastID and not v.group and not v.reentry and not v.departed)
    assert(I.Correct(-1) and I.Status().used==0 and not I.Correct(-1))
    assert(I.Correct(1) and I.Status().used==1 and I.Status().history[1].name=="手动补记")
    assert(I.Correct(-1) and not I.Status().canUndo)
    ledger.blockedUntil=clock+300
    assert(visit(hyjal).blocked and I.Status().used==0)
end
print("PASS: legacy raid records ignored across characters, manual corrections still work")
reset()
visit(brd)
local s=visit(brd,3700)
assert(s.used==1 and not s.nextAt and s.inside,"a long run holds a slot until exit")
s=visit(outside,10)
assert(s.nextAt==clock+3600 and s.remaining==1)
visit(outside,600)
assert(I.Status().nextAt==clock+3000,"duplicate exit does not postpone recovery")
local dm={map=429,name="厄运之槌：东",kind="party",group={}}
s=visit(dm)
assert(s.used==2 and s.remaining==0 and s.readyAt==clock+3000)
s=visit(outside,300)
assert(s.nextAt==clock+2700)
assert(visit(outside,2700).used==1)
assert(visit(outside,899).used==1)
assert(visit(outside,1).used==0)
local db,cfg=I.DB()
cfg.fromEnter=true
cfg.limit=1
visit(brd)
s=visit(outside,1800)
assert(s.limit==1 and s.readyAt==clock+1800)
assert(visit(outside,1800).used==0)
local saved=AllSetDB
AllSetDB={}
function UnitName() return "德鲁伊" end
local _,other=I.DB()
assert(I.Status().daily==3 and #I.Status().history==3,"all visits are visible immediately on an alt")
assert(other==cfg and other.limit==1 and other.fromEnter,"the account owns the counting rule")
visit(dm)
function UnitName() return "牧师" end
AllSetDB=saved
assert(I.Status().used==1 and not I.Status().inside and I.Status().remaining==0)
assert(visit(outside,86400).daily==0,"stale sessions cannot lock another character forever")
print("PASS: account-wide rolling windows and configurable clocks")

reset()
local team = {kind="party",map=429,name="厄运之槌：东",group={A=true,B=true},wing="东"}
local corpse={kind="party",map=429,name=team.name,group={B=true,C=true},ghost=true,wing="东"}
local west={kind="party",map=429,name="厄运之槌：西",group=corpse.group,wing="西"}
visit(team)
I.ObserveInstance("402")
visit(outside,10)
assert(visit(corpse,120).used==1, "same team corpse run")
assert(not I.ObserveInstance("402"))
visit(outside,10)
s=visit(west,20)
assert(s.used==2 and s.series["厄运之槌"]==2,"another wing shares the family")
visit(outside,5)
I.Message("厄运之槌无法重置。")
assert(visit(west,60).used==2)
visit(outside,2)
I.Message("你的技能已重置。")
I.Message("黑石深渊已被重置。")
assert(visit(west,3).used==2,"unrelated messages do not mark a reset")
visit(outside,5)
I.Message("厄运之槌已被重置。")
I.Message("厄运之槌已被重置。")
loadTracker()
s=visit(west,10)
assert(s.used==3 and s.readyAt==s.history[2].left+3600,"one confirmed reset; over-limit wait")
select(2,I.DB()).limit=5 -- exercise distinct copies below the configured cap
I.ObserveInstance("525")
visit(outside,3)
assert(visit(west,8).used==3)
assert(I.ObserveInstance("999"),"different instance proven by the creature identifiers after returning")
assert(I.Status().used==4 and I.Status().history[2].left==clock-8)
assert(not I.ObserveInstance("1000"),"only check once per visit")
visit(outside,8)
select(3,I.DB()).departed=true -- explicit GROUP_LEFT, not a transient roster gap
assert(visit(dm,4).used==5,"solo after leaving the group")
I.Message("你最近进入的副本太多了。")
assert(I.Status().blocked)
visit(outside,5)
I.Message("厄运之槌已被重置。")
assert(not visit(dm,10).blocked,"a successful new entry ends the rejection warning")
print("PASS: party continuity, wings, confirmed and failed resets, server refusal, instance identity")

reset()
visit(brd)
I.Correct(1)
assert(I.Status().used==2 and I.Status().nextAt==clock+3600)
assert(I.Correct(-1) and I.Status().used==1)
assert(I.Correct(-1) and I.Status().used==0)
loadTracker()
assert(visit(brd,2).used==0,"undo in a dungeon survives reload")
assert(not I.Correct(-1))
I.Correct(1)
assert(I.Status().inside and not I.Status().nextAt,"restore an open slot")
visit(outside,90)
assert(I.Status().nextAt==clock+3600)
local oldDB=AllSetDB
function UnitName()return "猎人" end
AllSetDB={}
assert(not I.Status().canUndo and not I.Correct(-1) and I.Status().used==1,"never remove another character's run")
I.Correct(1)
assert(I.Status().used==2 and I.Status().canUndo)
function UnitName()return "牧师" end
AllSetDB=oldDB
assert(I.Status().used==2 and I.Status().canUndo)
print("PASS: manual corrections and other-character isolation")

-- Upgrade a character during an active run. A second character has an old
-- profile of its own, but cannot replace the account policy or resume A's run.
do
    reset()
    local a={instanceGuard={lastID=8,limit=2,group={friend=true},showHUD=false,
        sound=true,locked=true,extraWarn=true,x=0,y=-42,shared=false}}
    local b={instanceGuard={fromEnter=true,limit=5,showHUD=true,x=18,y=10,shared=false}}
    local members={kind="party",name=brd.name,map=brd.map,group={friend=true}}
    AllSetDB=a
    AllSetInstanceDB={enabled=true,nextID=9,raids={},runs={
        {owner=I.Character(),player=I.PlayerName(),name=brd.name,map=brd.map,id=8,
            kind="party",entered=clock-60,series=brd.name,suspended=clock-1}}}
    assert(I.Visit(members)=="resume" and I.Status().used==1)
    local ledger,rules,session=I.DB()
    assert(not a.instanceGuard and session.lastID==8 and session.group.friend)
    assert(not rules.lastID and not rules.group and not rules.shared and not rules.showHUD)
    assert(rules.sound and rules.locked and rules.extraWarn and rules.x==0 and rules.y==-42)
    visit(outside,10)
    assert(I.Message("黑石深渊已被重置。")=="reset")
    assert(I.Message("你最近进入的副本太多了。")=="blocked")
    local recover=clock+3600
    AllSetDB=b
    function UnitName()return "猎人" end
    loadTracker()
    local state=I.Status()
    assert(state.blocked and not state.reset and not state.inside and not state.canUndo)
    assert(state.limit==2 and state.nextAt==recover and state.used==1 and state.remaining==1)
    assert(visit(members,20).readyAt==recover and not I.Status().blocked)
    assert(I.Status().series[brd.name]==2 and I.Status().inside.id==9)
    I.Suspend()
    AllSetDB=a
    function UnitName()return "牧师" end
    loadTracker()
    assert(I.Status().reset and not I.Status().inside and I.Status().used==2)
    assert(visit(members,1).used==3 and I.Status().inside.reason=="重置后进入")
    assert(ledger.runs[2].suspended and not ledger.runs[2].left,"do not close another character's visit")
    assert(I.Correct(-1) and I.Status().used==2 and I.Status().readyAt==recover)
    assert(visit(outside,3579).used==1 and I.Status().nextAt==clock+20)
    assert(visit(outside,20).used==0 and I.Status().daily==2)
end
print("PASS: migrate in progress, account limit, independent reset, suspension and cooldowns")

reset()
local events,enabled={},true
local alerts={}
function CreateFrame()
    return {SetScript=function(self,k,fn)self[k]=fn end,RegisterEvent=function(self,e)events[e]=self end,
        UnregisterEvent=function(self,e)events[e]=nil end,UnregisterAllEvents=function()events={}end}
end
function G.IsModuleEnabled(k)return k=="guard" and enabled end
local zone=outside
function IsInInstance()return zone.kind~="none",zone.kind end
function GetInstanceInfo()return zone.name,zone.kind,zone.difficulty or 1,"",5,nil,nil,zone.map end
local grouped,dead=true,false
function IsInGroup()return grouped end
function GetNumGroupMembers()return grouped and 2 or 0 end
function UnitIsDeadOrGhost()return dead end
function UnitGUID(unit)
    if unit=="party1" then return "Player-1-A" end
    if unit=="target" then return "Creature-0-1-230-527-7850-000000" end
end
function InCombatLockdown()return false end
local fakeSecret={}
function issecretvalue(v)return v==fakeSecret end
function GetNumSavedInstances()return 2 end
function GetSavedInstanceInfo(index)
    return index==1 and "熔火之心" or "通灵学院",3,7200,1,true,false,0,index==1,40,"",10,4
end
function RequestRaidInfo()end
C_Timer={After=function(_,fn)fn()end}
function I.Alert(kind,text) alerts[#alerts+1]=kind end
function I.Refresh()end
local function send(event,...)
    local f=assert(events[event],event)
    f:OnEvent(event,...)
end
assert(loadfile(name.."/Events.lua"))(name,I)
I.ApplyEnabled()
zone=brd
send("PLAYER_ENTERING_WORLD")
send("ZONE_CHANGED_NEW_AREA")
assert(I.Status().used==1)
assert(I.Status().inside.uid=="527" and not events.PLAYER_TARGET_CHANGED,"sample an existing target on entry")
do
    local count=#alerts
    zone={kind="raid"}
    send("PLAYER_ENTERING_WORLD")
    send("GROUP_LEFT")
    local _,_,visitState=I.DB()
    assert(not visitState.departed and #alerts==count and not events.UNIT_SPELLCAST_START)
    assert(I.Status().nextAt==clock+3600 and not I.Status().inside,"raid map still loading closes the dungeon")
    local oldRaid=IsInRaid
    IsInRaid=function()return true end
    zone=brd
    send("PLAYER_ENTERING_WORLD")
    IsInRaid=oldRaid
    assert(I.Status().inside.kind=="party","instance type, not group size, determines the limit")
end
send("CHAT_MSG_SYSTEM",fakeSecret)
send("UI_ERROR_MESSAGE",0,fakeSecret)
zone=outside
clock=clock+100
send("PLAYER_ENTERING_WORLD")
dead=true;grouped=false
send("GROUP_LEFT")
assert(alerts[#alerts]=="ghost","ghost risk on leaving a group")
send("UI_ERROR_MESSAGE",0,"你最近进入的副本太多了。")
assert(alerts[#alerts]=="blocked")
local n=#alerts
send("CHAT_MSG_SYSTEM","你最近进入的副本太多了。")
assert(#alerts==n,"do not repeat a refusal")
send("UPDATE_INSTANCE_INFO")
local raids=I.Raids()
assert(#raids==1 and raids[1].name=="熔火之心" and raids[1].done==4 and raids[1].expires==clock+7200)
enabled=false;I.ApplyEnabled()
assert(not next(events),"disable all monitoring")
clock=clock+7201
assert(#I.Raids()==0)
enabled=true;dead=false;zone=brd
I.ApplyEnabled()
send("PLAYER_LOGOUT")
clock=clock+120
send("PLAYER_ENTERING_WORLD")
assert(I.Status().inside and not I.Status().nextAt,"reload in the same run keeps the timer open")
send("PLAYER_LOGOUT")
zone=outside; clock=clock+3700
send("PLAYER_ENTERING_WORLD")
assert(I.Status().used==0,"an offline exit must not restart a fresh hour on login")
print("PASS: real event callbacks, secret values, ghost danger, denial dedup, raid snapshots, disable")

-- Same party, no reset text for a non-leader. One wipe and corpse run,
-- followed by an actual reset. The player never selects a creature.
do
    AllSetDB,AllSetInstanceDB={},nil
    local prison={name="奥卡兹监狱",map=2994,kind="party",difficulty=1}
    local oldGUID=UnitGUID
    local plate
    UnitGUID=function(unit)
        if unit=="nameplate1" then return plate end
        if unit~="target" then return oldGUID(unit) end
    end
    local function enter(place,elapsed)
        clock,zone=clock+elapsed,place
        send("PLAYER_ENTERING_WORLD")
        send("ZONE_CHANGED_NEW_AREA")
    end
    grouped,dead=true,false
    enter(prison,30)
    local firstEntry=clock
    assert(events.NAME_PLATE_UNIT_ADDED,"capture a copy ID without changing target")
    plate=fakeSecret
    send("NAME_PLATE_UNIT_ADDED","nameplate1")
    plate="Creature-0-1-229-909-7850-0001"
    send("NAME_PLATE_UNIT_ADDED","nameplate1")
    assert(not I.Status().inside.uid,"ignore protected and unrelated IDs")
    plate="Creature-0-1-2994-3079024-100-0001"
    send("NAME_PLATE_UNIT_ADDED","nameplate1")
    assert(I.Status().inside.uid=="3079024" and not events.NAME_PLATE_UNIT_ADDED)
    dead=true
    send("PLAYER_DEAD")
    enter(outside,186)
    grouped=false -- transient empty roster on the loading screen, no GROUP_LEFT
    enter(prison,95)
    dead,grouped=false,true
    send("PLAYER_UNGHOST")
    if events.UNIT_SPELLCAST_SENT then send("UNIT_SPELLCAST_SENT","player","","Cast-3-1-2994-3079024-123-0002",123) end
    assert(I.Status().used==1 and I.Status().inside.entered==firstEntry,"a wipe does not consume another entry")
    enter(outside,620)
    local firstExit=clock
    plate=nil
    enter(prison,20)
    local secondEntry=clock
    assert(I.Status().used==1,"wait for evidence before splitting a return")
    clock=clock+4
    send("UNIT_SPELLCAST_SENT","player","","Cast-3-1-2994-3079025-123-0003",123)
    local state=I.Status()
    assert(state.used==2 and state.remaining==0 and state.inside.entered==secondEntry)
    assert(state.readyAt==firstExit+3600 and state.history[2].left==firstExit and alerts[#alerts]=="full")
    assert(not events.PLAYER_TARGET_CHANGED and not events.UNIT_SPELLCAST_SENT)
    enter(outside,610)
    assert(I.Status().used==2 and I.Status().readyAt==firstExit+3600 and alerts[#alerts]=="wait")
    clock=firstExit+3600
    assert(I.Status().used==1 and I.Status().nextAt==secondEntry+614+3600)
    UnitGUID=oldGUID
end
print("PASS: Alcaz wipe, same group reset, no target, two independent recovery clocks")
do
    AllSetDB,AllSetInstanceDB={},nil
    local prison={kind="party",name="奥卡兹监狱",map=2994,difficulty=1}
    local function move(place)
        zone,clock=place,clock+25
        send("PLAYER_ENTERING_WORLD")
    end
    move(prison)
    send("ENCOUNTER_END",710,"首领一",1,5,0)
    move(outside)
    dead=true;move(prison);dead=false
    send("BOSS_KILL",710,"首领一")
    send("ENCOUNTER_END",710,"首领一",1,5,1)
    assert(I.Status().used==1,"a wipe then a first kill is one run")
    move(outside)
    move(prison)
    send("BOSS_KILL",711,"首领二")
    send("BOSS_KILL",711,"首领二")
    assert(I.Status().used==1,"progress on the next boss is not proof of reset")
    move(outside)
    local firstExit=clock
    move(prison)
    local secondEntry=clock
    send("UNIT_SPELLCAST_START","player","Cast-3-1-2994-333-123-0001",123)
    assert(I.Status().used==1,"an ID from the second visit alone is inconclusive")
    clock=clock+100
    send("ENCOUNTER_END",710,"首领一",1,5,1)
    send("BOSS_KILL",710,"首领一")
    local s=I.Status()
    assert(s.used==2 and s.inside.uid=="333" and s.inside.entered==secondEntry and not s.history[2].uid,
        "repeat kill after a real return proves reset even if the first copy ID was unavailable")
    assert(s.readyAt==firstExit+3600 and alerts[#alerts]=="full")
    move(outside);move(prison)
    send("UNIT_SPELLCAST_START","player","Cast-3-1-2994-333-123-0002",123)
    send("BOSS_KILL",710,"首领一")
    assert(I.Status().used==2,"a matched copy ID overrides repeated boss notifications")
    move(outside)
end

AllSetDB,AllSetInstanceDB={},nil
local _,cfg=I.DB()
cfg.extraWarn=true
cfg.limit=5
zone=dm
send("PLAYER_ENTERING_WORLD")
zone=outside
send("PLAYER_ENTERING_WORLD")
send("CHAT_MSG_SYSTEM","厄运之槌已被重置。")
clock=clock+10
zone=dm
send("PLAYER_ENTERING_WORLD")
assert(alerts[#alerts]=="series","same-family warning")
zone=outside
send("PLAYER_ENTERING_WORLD")
for i=1,27 do I.Correct(1) end
clock=clock+4000
zone=brd
send("PLAYER_ENTERING_WORLD")
assert(I.Status().daily==30 and alerts[#alerts]=="daily","optional 24h warning")
zone=outside
send("PLAYER_ENTERING_WORLD")
assert(I.Message("你进入副本的次数过多。")=="blocked")
assert(I.Correct(-1))
clock=clock+10
zone=brd
send("PLAYER_ENTERING_WORLD")
assert(I.Status().used==1 and not I.Status().blocked,"a new run after correcting an exited visit")
print("PASS: extra warnings, manual correction of a closed run, and localized error")

AllSetDB,AllSetInstanceDB={},nil
local queue={}
C_Timer.After=function(_,fn)queue[#queue+1]=fn end
local function advance()
    local fn=assert(table.remove(queue,1),"no scheduled visit")
    fn()
end
zone={kind="party"}
send("PLAYER_ENTERING_WORLD")
send("ZONE_CHANGED_NEW_AREA")
assert(#queue==1)
advance()
zone=brd
advance()
assert(I.Status().used==1,"retry when GetInstanceInfo has no data yet")
zone=outside
clock=clock+120
send("PLAYER_ENTERING_WORLD")
send("CHAT_MSG_SYSTEM","黑石深渊已被重置。")
advance()
zone=brd
clock=clock+5
send("PLAYER_ENTERING_WORLD")
advance()
assert(I.Status().used==2,"immediate reset while exit callback is pending")
send("PLAYER_ENTERING_WORLD")
enabled=false;I.ApplyEnabled()
zone=dm
advance()
assert(I.Status().used==2 and not next(events),"cancel queued events when toggled off")
print("PASS: delayed map info, immediate reset after leaving, cancellation")

AllSetDB,AllSetInstanceDB={},nil
enabled,grouped,dead,zone=true,true,false,brd
I.ApplyEnabled()
advance()
clock=clock+60
dead=true
-- GROUP_LEFT can arrive while the roster still describes the previous group.
send("GROUP_LEFT")
assert(alerts[#alerts]=="ghost","warn a dead player even before the roster catches up")
grouped=false
zone=outside
send("PLAYER_ENTERING_WORLD")
advance()
clock=clock+10
zone=brd
local peerGUID=UnitGUID
function UnitGUID(u)
    if u=="target" then return "Creature-0-1-230-900-7850-000001" end
    return peerGUID(u)
end
send("PLAYER_ENTERING_WORLD")
advance()
assert(I.Status().used==2 and I.Status().inside.uid=="900","a real leave with a different copy")
UnitGUID=peerGUID
clock=clock+10
zone=outside
send("PLAYER_ENTERING_WORLD")
advance()
assert(alerts[#alerts]=="wait","warn on leaving at the hourly limit")
print("PASS: early group leave event and warning before a fresh reset")
do
    AllSetDB,AllSetInstanceDB={},nil
    local saved=UnitGUID
    local serial=10
    function UnitGUID(u)
        if u=="target" then return "Creature-0-1-230-"..serial.."-7850-000001" end
        return saved(u)
    end
    local function enter(place)
        clock,zone=clock+12,place
        send("PLAYER_ENTERING_WORLD");advance()
    end
    dead,grouped=false,true
    enter(brd)
    local marks=#alerts
    for i=1,4 do
        dead=true
        send("PLAYER_DEAD")
        enter(outside)
        dead,grouped=false,false
        serial=serial+1
        send("PLAYER_UNGHOST")
        enter(brd)
        grouped=true
    end
    assert(I.Status().used==1 and I.Status().daily==1 and #alerts==marks and I.Status().inside.uid=="10",
        "revive before entry callback, temporary solo roster and noisy IDs")
    enter(outside)
    send("CHAT_MSG_SYSTEM","黑石深渊已被重置。")
    enter(brd)
    assert(I.Status().used==2 and I.Status().inside.uid=="14")
    UnitGUID=saved
end
do
    AllSetDB,AllSetInstanceDB={},nil
    local oldSuccess,oldFailed=INSTANCE_RESET_SUCCESS,INSTANCE_RESET_FAILED
    INSTANCE_RESET_SUCCESS="已重设副本：%s。"
    INSTANCE_RESET_FAILED="无法重设副本：%s。"
    zone={name="奥卡兹监狱",map=2994,kind="party",difficulty=1}
    local prison=zone
    grouped,dead=true,false
    send("PLAYER_ENTERING_WORLD");advance()
    clock=clock+300
    zone=outside
    send("CHAT_MSG_SYSTEM","无法重设副本：奥卡兹监狱。")
    send("CHAT_MSG_SYSTEM","已重设副本：黑石塔。")
    assert(not I.Status().reset)
    -- Server confirms reset before the loading-screen event is received.
    send("CHAT_MSG_SYSTEM","已重设副本：奥卡兹监狱。")
    assert(I.Status().reset and not I.Status().inside,"respect the localized success template at the exit boundary")
    send("UI_INFO_MESSAGE",0,"已重设副本：奥卡兹监狱。")
    zone=prison;clock=clock+5
    send("PLAYER_ENTERING_WORLD");advance()
    assert(I.Status().used==2 and not I.Status().reset and I.Status().inside.reason=="重置后进入")
    zone=outside
    send("PLAYER_ENTERING_WORLD");advance()
    assert(not events.UNIT_SPELLCAST_START and not events.NAME_PLATE_UNIT_ADDED)
    INSTANCE_RESET_SUCCESS,INSTANCE_RESET_FAILED=oldSuccess,oldFailed
end

-- One account ledger and settings, separate character visits and raid lockouts.
enabled=false; I.ApplyEnabled()
AllSetDB,AllSetInstanceDB={},nil
local first,last="晨星","白昼"
function UnitName() return first,last end
function GetRealmName() return "" end
local lockouts,requests,combat={},0,false
function GetNumSavedInstances() return #lockouts end
function GetSavedInstanceInfo(i) return unpack(lockouts[i]) end
function RequestRaidInfo() requests=requests+1 end
function InCombatLockdown() return combat end
local function raid(done)
    return {"海加尔峰",47,7200,242,true,false,0,true,40,"",13,done}
end
zone=outside
lockouts={raid(12),{"小队副本",34,3600,1,true,false,0,false,5,"",4,2}}
I.ApplyEnabled()
assert(requests==0 and #I.Raids()==0 and not next(events),"disabled until account opt-in")
enabled=true; I.ApplyEnabled(); advance()
assert(requests==1 and #I.Raids()==1,"use current lockout on enable, also request fresh data")
send("PLAYER_ENTERING_WORLD"); advance()
assert(requests==2,"retry a login query that did not get a reply before entering the world")
send("UPDATE_INSTANCE_INFO")
assert(I.Raids()[1].owner=="晨星 白昼" and I.Status().used==0)
zone={kind="raid",name="海加尔峰",map=2981,difficulty=242}
send("PLAYER_ENTERING_WORLD"); advance()
assert(I.Status().used==0 and not I.Status().inside and not events.PLAYER_TARGET_CHANGED,"raid has no entry or copy watcher")
local before=requests
combat=true
send("ENCOUNTER_END",1,"首领",242,40,0)
assert(#queue==0,"a wipe is not a kill")
send("ENCOUNTER_END",1,"首领",242,40,1)
send("BOSS_KILL",1,"首领")
assert(#queue==1,"coalesce duplicate kill notifications")
advance()
assert(requests==before)
combat=false; send("PLAYER_REGEN_ENABLED")
assert(requests==before+1,"defer raid refresh until out of combat")
local secondRaid={"深穴",39,7200,243,true,false,0,true,40,"",8,8}
lockouts={raid(12),secondRaid}
send("UPDATE_INSTANCE_INFO")
assert(I.Status().used==0 and I.Status().daily==0,"boss and saved raids are progress only")
local savedZone=zone
zone=outside; send("PLAYER_ENTERING_WORLD"); advance()
zone=brd; send("PLAYER_ENTERING_WORLD"); advance()
assert(I.Status().used==1,"only the dungeon counts")
zone=outside; send("PLAYER_ENTERING_WORLD"); advance()
zone=savedZone; send("PLAYER_ENTERING_WORLD"); advance()
assert(I.Status().used==1 and not I.Status().inside,"return to a raid after a dungeon")
lockouts={raid(13)}
send("PLAYER_LOGOUT")
assert(#I.Raids()==2 and I.Raids()[1].done==13,"keep the other raid even if the logout cache is partial")
enabled=false; I.ApplyEnabled()
last="夜色"
AllSetDB={}
zone=outside
lockouts={}
enabled=true; I.ApplyEnabled(); advance()
send("UPDATE_INSTANCE_INFO")
assert(#I.Raids()==2 and I.Raids()[1].done==13 and I.Status().used==1 and not I.Status().inside)
lockouts={raid(3)}
send("UPDATE_INSTANCE_INFO")
assert(#I.Raids()==3 and I.Status().daily==1,"same first name, separate progress with shared visits")
assert(not I.Correct(-1),"cannot undo a different character's dungeon")
assert(I.Status().remaining==1 and #I.Raids()==3,"shared counts do not merge raid progress")
lockouts={}
send("PLAYER_LOGOUT")
assert(#I.Raids()==3,"empty logout cache cannot erase valid lockouts")
clock=clock+7201
assert(#I.Raids()==0,"hide expired lockouts across all characters")
send("BOSS_KILL",1,"首领")
assert(#queue==0,"no raid refresh outside raids")
zone={kind="raid",name="海加尔峰",map=2981}
send("BOSS_KILL",1,"首领")
before=requests
enabled=false; I.ApplyEnabled(); advance()
assert(requests==before and not next(events),"no background sync while disabled")
print("PASS: character-specific raid sync, cached logout, combat, expiration and disabled guard")
