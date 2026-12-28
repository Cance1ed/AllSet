-- Real addon namespaces, synthetic client state. Run with Lua 5.1.
local G = {UI={}}
assert(loadfile("Modules.lua"))("AllSet", G)
local fresh = {}
G.InitModuleSettings(fresh)
assert(not fresh.buffManagerEnabled and not fresh.buffMinutes)
local old = {buffMinutes=true}
G.InitModuleSettings(old)
assert(old.buffManagerEnabled and old.buffMinutes and old.buffManager.bar == false,
    "existing minute-only users should keep their timer without a new bar")
old.buffManagerEnabled = false
G.InitModuleSettings(old)
assert(not old.buffManagerEnabled, "migration must not undo a user's opt-out")
assert(G.Modules.buffs.addon=="AllSet_Buffs" and G.Modules.buffs.onDemand)

local B={}
local function loadBuffs(file)
    assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B)
end
assert(loadfile("Gear.lua"))("AllSet",G)
assert(loadfile("Data_Prep.lua"))("AllSet",G)
assert(loadfile("Prep.lua"))("AllSet",G)
assert(loadfile("SupplyPlan.lua"))("AllSet",G)
local player, now, level = "ROGUE", 100, 60
function UnitClass() return player,player end
function UnitLevel() return level end
function GetTime() return now end
local carried={[13935]=3,[13452]=1}
C_Item={GetItemCount=function(id) return carried[id] or 0 end,GetItemInfoInstant=function(id) return id,nil,nil,nil,id+10 end}
G.RaidWeaponHands=function() return "sharp","blunt" end
AllSetDB={buffManagerEnabled=true}
AllSetGlobalDB={}
G.prepActivePack={key="custom_A",itemSet={[13933]=true,[13452]=true,[13446]=true}}
loadBuffs("Catalog")
loadBuffs("Tracker")
local function row(list,key)
    for _,r in ipairs(list) do if r.key==key then return r end end
end
local function read(auras, enchants)
    return B.Evaluate(B.Plan(),auras or {},enchants or {[16]={},[17]={}},now)
end
local rows=read()
assert(row(rows,"food").item==13935 and row(rows,"food").count==3,"use carried meal alternative")
assert(row(rows,"agi").state=="missing" and not row(rows,"13446"),"do not treat healing potions as buffs")
assert(G.prepActivePack.itemSet[13933] and not G.prepActivePack.itemSet[13935],"must not alter pack")

local buffed=read({[1249520]=now+900,[17538]=now+100})
assert(row(buffed,"food").state=="active" and row(buffed,"agi").state=="soon")
assert(#B.Visible(buffed,false,false)==1)
B.Options().always=true
assert(#B.Visible(buffed,false,false)==2)
assert(#B.Visible(buffed,true,false,{food=true,agi=true})==1,"show healthy buffs only outside combat")
B.Options().always=nil
assert(#B.Visible(rows,true,false,{})==0,"combat hides ordinary missing buffs")
assert(#B.Visible(buffed,true,false,{})==1,"new expiry remains visible in combat")
assert(#B.Visible(rows,true,false,{agi=true})==1,"recently lost effects remain visible")
assert(#B.Visible(rows,true,true,{})==2,"death restores reminders")
assert(row(read({[17538]=0}),"agi").state=="active","permanent buffs do not expire")
assert(row(read({[17538]=now+300}),"agi").state=="soon","raid default remains five minutes")
B.DB().threshold=60
assert(row(read({[17538]=now+100}),"agi").state=="active")
B.DB().threshold=nil
B.SetChoice("food",false)
assert(not row(read(),"food"))
B.SetChoice("chili",12217)
assert(row(read(),"chili").item==12217 and not G.prepActivePack.itemSet[12217])
G.prepActivePack.key="custom_B"
assert(not row(read(),"chili") and row(read(),"food"),"preferences stay with the pack")

G.prepActivePack.itemSet={[18262]=true,[8928]=true,[8985]=true}
carried[18262],carried[8928],carried[8985]=3,3,2
local hands=read({}, {[16]={[2506]=now+560,[625]=now+120},[17]={[627]=now+960}})
assert(row(hands,"coat16").state=="active" and row(hands,"coat17").state=="missing")
assert(row(hands,"poison16").state=="soon" and row(hands,"poison17").state=="active")
local reversed=read({}, {[16]={[25]=now+800,[627]=now+600},[17]={[625]=now+600}})
assert(row(reversed,"poison16").state=="missing" and row(reversed,"poison17").state=="missing",
    "swapped poisons must not satisfy the requested weapon assignments")
assert(row(reversed,"coat16").state=="missing","Shadow Oil cannot stand in for Elemental Stone")
local ranks=read({}, {[16]={[624]=now+600},[17]={[2630]=now+600}})
assert(row(ranks,"poison16").state=="active" and row(ranks,"poison17").state=="active")
G.prepActivePack.itemSet={[20750]=true,[12643]=true}
carried[12643]=1
local pair=read()
assert(row(pair,"coat16").item==20750 and row(pair,"coat17").item==12643)
G.RaidWeaponHands=function() return "blunt",nil end
assert(not row(read(),"coat17"),"no off-hand reminder for a shield")

player="MAGE"
G.prepActivePack.itemSet={}
local learned={[10157]=true,[7302]=true}
function IsPlayerSpell(id) return learned[id] end
local mage=read({[23028]=0})
assert(row(mage,"intellect").state=="active" and row(mage,"intellect").spell==10157)
assert(row(mage,"mageArmor").spell==7302)
assert(not row(mage,"poison16"))
B.SetChoice("mageArmor",false)
assert(not row(read(),"mageArmor"))
B.SetChoice("mageArmor",nil)
C_UnitAuras={GetAuraDataByIndex=function(unit,i)
    if i==1 then return {spellId=7302,expirationTime=now+30} end
    if i==2 then return {spellId=10157,expirationTime=0} end
end}
Enum={WeaponSlot={MainHand=0,OffHand=1}}
C_Item.GetWeaponEnchantInfo=function(slot)
    if slot==0 then return {{hasEnchant=true,enchantID=2627,timeLeft=123000},{hasEnchant=true,enchantID=8716,timeLeft=900000}} end
end
local a,ench=B.Snapshot(now)
assert(a[10157]==0 and a[7302]==now+30 and ench[16][2627]==now+123 and ench[16][8716]==now+900)

local fight=false
function InCombatLockdown() return fight end
local attributes,registered={},{}
local button={SetAttribute=function(_,key,value) assert(not fight,"combat rebinding");attributes[key]=value end}
loadBuffs("Display")
assert(B.Bind(button,{item=18262,slot=17}) and attributes.type1=="item" and attributes["target-slot1"]==17)
assert(B.Bind(button,{spell=10157}) and attributes.type1=="spell" and attributes.unit=="player")
assert(not attributes.item1 and not attributes["target-slot1"],"pooled button still targets a weapon")
fight=true
assert(not B.Bind(button,{item=13452}) and attributes.spell1==10157)
fight=false
B.Bind(button,{})
assert(not attributes.type1 and not attributes.unit and not attributes.spell1)

local callbacks,events={},{}
local frame={RegisterEvent=function(_,k) events[k]=true end,RegisterUnitEvent=function(_,k) events[k]=true end,
    UnregisterAllEvents=function() events={} end,SetScript=function(_,k,f) callbacks[k]=f end}
function CreateFrame() return frame end
local event,shown,watch,combat,dead
local waiting={}
C_Timer={After=function(_,fn) waiting[#waiting+1]=fn end}
function UnitIsDeadOrGhost() return dead end
local function trigger(k,u)
    callbacks.OnEvent(frame,k,u)
    local q=waiting;waiting={}
    for _,fn in ipairs(q) do fn() end
end
function B.Render(all,visible,locked,isDead) watch,shown,combat=all,visible,locked end
function B.HideBars() shown={} end
G.ApplyBuffMinutes=function() end
G.prepActivePack.itemSet={[13452]=true}
loadBuffs("Events")
-- Later frames are independent of the reminder event listener.
function CreateFrame()
    return {RegisterEvent=function() end,UnregisterAllEvents=function() end,SetScript=function() end}
end
B.ApplyEnabled()
assert(events.UNIT_AURA and not events.MODIFIER_STATE_CHANGED and row(shown,"mageArmor") and row(shown,"agi"))
do
    local oldInvalidate=G.InvalidateSpecCache
    local changes=0
    G.InvalidateSpecCache=function() changes=changes+1 end
    trigger("ACTIVE_TALENT_GROUP_CHANGED")
    trigger("PLAYER_TALENT_UPDATE")
    trigger("TRAIT_CONFIG_UPDATED")
    assert(changes>=3 and events.PLAYER_TALENT_UPDATE and events.TRAIT_CONFIG_UPDATED,"live spec cache updates without opening the shopping window")
    G.InvalidateSpecCache=oldInvalidate
end
fight=true
trigger("PLAYER_REGEN_DISABLED")
assert(combat and row(shown,"mageArmor") and row(shown,"agi"),"preserve existing consumable reminders")
G.prepActivePack.itemSet={[12217]=true}
B.PackChanged()
trigger("BAG_UPDATE_DELAYED")
assert(row(watch,"agi") and not row(watch,"chili"),"no combat rebind")
dead=true
trigger("PLAYER_DEAD")
assert(row(shown,"agi"))
dead,fight=false,false
trigger("PLAYER_REGEN_ENABLED")
assert(row(shown,"chili") and not row(shown,"agi"))
AllSetDB.buffManagerEnabled=false
B.ApplyEnabled()
assert(not next(events) and #shown==0)

assert(not B.AddCustom(-3,0))
assert(B.AddCustom(123456,7890))
assert(row(read({[123456]=now+91}),"custom123456").state=="soon")
G.prepActivePack.key="second"
assert(not row(read(),"custom123456"))
G.prepActivePack.key="custom_B"
B.RemoveCustom(123456)
assert(not row(read(),"custom123456"))

G.prepActivePack.itemSet={[13446]=true,[13444]=true}
carried[13446]=2
assert(not row(read(),"quick13446"),"a shopping pack is not a request for a permanent health potion button")
B.SetChoice("quick13446",13446)
B.SetChoice("quick13444",13444)
local instant=read()
local hp=row(instant,"quick13446")
assert(hp and hp.state=="quick" and hp.count==2 and not row(instant,"quick13444"))
assert(not row(B.Visible(instant,false,false),"quick13446"))
assert(not row(B.Visible(instant,true,true),"quick13446"))
B.SetChoice("quick13446",false)
assert(not row(read(),"quick13446"))
B.SetChoice("quick13446",nil)
B.SetChoice("quick13444",nil)
G.prepActivePack.itemSet={[13933]=true}
local eating=read({[1249500]=now+7})
local meal=assert(row(B.Visible(eating,false,false),"food"),"show food progress")
assert(meal.state=="eating" and meal.progressEnd==now+7)
assert(B.Bind(button,meal) and not attributes.type1,"no second meal while eating")
local oldMeal=row(B.Visible(read({[5005]=now+17}),false,false),"food")
assert(oldMeal and oldMeal.progressEnd==now+6,"21 second food grants Well Fed at 10 seconds")
assert(not row(B.Visible(read({[5005]=now+10,[19706]=now+900}),false,false),"food"))
assert(row(B.Visible(read(),false,false),"food").state=="missing","interrupted meal")

function GetNumGroupMembers() return 3 end
function UnitExists(u) return u=="party1" or u=="party2" end
function UnitIsUnit(a,b) return a==b end
function UnitIsConnected() return true end
function UnitName(u) return u end
function UnitClass(u)
    local class=u=="party1" and "PRIEST" or (u=="party2" and "WARRIOR" or player)
    return class,class
end
C_UnitAuras.GetAuraDataByIndex=function(unit,i)
    if unit=="party1" and i==1 then return {spellId=23028,expirationTime=0} end
end
local checks=0
local orig=C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex=function(...) checks=checks+1;return orig(...) end
local total,missing=B.Coverage(B.byKey.intellect)
assert(total==1 and #missing==0,"skip classes without mana")
local other,who=B.Coverage(B.byKey.wild)
assert(other==2 and #who==2 and checks<=3,"team tooltip scans the roster once")
assert(row(read(),"fort") and not row(read(),"fort").spell,"cannot cast a teammate's spell")
B.DB().team=false
assert(not row(read(),"fort"))

G.prepActivePack={key="emergency",itemSet={[11951]=true,[11952]=true}}
carried[11951],carried[11952]=1,2
assert(not row(read(),"quick11951") and not row(read(),"quick11952"))
B.SetChoice("quick11951",11951)
B.SetChoice("quick11952",11952)
assert(row(read(),"quick11951") and row(read(),"quick11952"),"carry instant recovery items on the combat bar")
assert(not row(B.Visible(read(),false,false),"quick11952"))
G.prepActivePack.itemSet={[13452]=true}
assert(row(read({unknown=true}),"agi").state=="unknown")
assert(not row(B.Visible(read({unknown=true}),true,true),"agi"))


-- Real level and raid instances control the mode. A party instance or
-- merely forming a raid in the open world must not override leveling.
local zone="none"
function IsInInstance() return zone~="none",zone end
level=27
AllSetDB.previewLevel,AllSetDB.followLevel=60,false
G.prepActivePack={key="my_raid",itemSet={[13510]=true}}
B.DB().profiles.my_raid={food=false,custom={[123456]=0}}
assert(B.Mode()=="level" and B.Profile().food==nil and not row(read(),"flask"))
B.SetChoice("agi",false)
B.Options().threshold=120
zone="party"
assert(B.Mode()=="level" and B.Profile().agi==false)
zone="raid"
assert(B.Mode()=="raid" and B.Profile().food==false and B.Profile().agi==nil)
assert(B.Profile().custom[123456]==0 and B.Options().threshold~=120)
zone="none"
assert(B.Mode()=="level" and B.Profile().agi==false)
level=60
assert(B.Mode()=="raid")
B.SetMode("level")
assert(B.Mode()=="level" and B.Options().threshold==120)
B.SetMode("raid")
level=27
assert(B.Mode()=="raid")
B.SetMode("auto")
assert(B.Mode()=="level" and B.Profile().agi==false)


local resting=false
function IsResting() return resting end
local cdStart,cdLength,cdEnabled=0,0,1
C_Container={GetItemCooldown=function(id) assert(id==211527);return cdStart,cdLength,cdEnabled end}
local function bagState(stacks,seconds)
    local a={}
    if seconds then a[429959]=now+seconds;a.bagStacks=stacks end
    local all=read(a)
    return row(B.Visible(all,false,false),"sleepingBag"),row(all,"sleepingBag")
end
assert(not bagState(),"no bag in inventory")
carried[211527]=1
local bag=bagState()
assert(bag and bag.item==211527 and bag.stacks==0 and bag.state=="missing")
assert(B.Bind(button,bag) and attributes.item1=="item:211527")
assert(bagState(2,5300).stacks==2 and not bagState(3,5300))
B.Options().threshold=nil
assert(not bagState(3,901),"a full bag above 15 minutes stays hidden")
assert(bagState(3,900) and bagState(3,780).state=="soon","sleeping bag needs its own 15-minute warning")
local four=assert(bagState(3,240),"three stacks and four minutes left")
assert(four.stacks==3 and four.remaining==240 and four.state=="soon")
assert(B.Bind(button,four) and attributes.item1=="item:211527")
B.Options().bagThreshold=120
assert(not bagState(3,121) and bagState(3,120).state=="soon")
B.Options().bagThreshold=nil
cdStart,cdLength=now-100,3600
local sleeping,cooling=bagState(1,6000)
assert(not sleeping and cooling.cooldown==3500)
B.Options().bagCooldown=true
local partialCooling=assert(bagState(1,10800))
assert(partialCooling.cooldown==3500 and partialCooling.stacks==1)
B.Bind(button,partialCooling)
assert(not attributes.type1 and not attributes.item1,"cooldown is display only")
assert(not bagState(3,10800),"cooldown preference should not resurrect healthy full stacks")
assert(bagState(3,120).state=="cooldown")
B.Options().bagCooldown=nil
cdStart,cdLength=0,0
resting=true;assert(not bagState())
resting=false
zone="party";assert(not bagState())
zone="raid";assert(not bagState() and row(read(),"flask"))
zone="none"
assert(row(B.Visible(read(),true,false,{sleepingBag=true}),"sleepingBag"),"sleeping bag is still monitored in combat")
assert(not row(B.Visible(read(),false,true),"sleepingBag"))
level=60
assert(not bagState())
B.SetMode("level");assert(not bagState(),"capped characters never need XP reminders")
level=27
B.SetMode("raid");assert(not bagState())
B.SetMode("auto")
C_UnitAuras.GetAuraDataByIndex=function(_,i)
    if i==1 then return {spellId=429959,applications=3,expirationTime=now+4000} end
end
assert(B.ReadAuras("player").bagStacks==3)



-- Leveling is based on the actual player and inventory, not the auction
-- preview or the selected raid pack. No market lookups or cart writes.
assert(loadfile("AllSet_Supplies/LevelingAlchemy.lua"))("AllSet_Supplies",{})
assert(loadfile("AllSet_Supplies/Ranking.lua"))("AllSet_Supplies",{})
G.DetectBestGearSpecKey=function() return player=="MAGE" and "MAGE:fire" or "ROGUE:combat" end
G.DetectBestProfileKey=function() return player=="MAGE" and "caster_dps" or "agi_dw" end
AllSetDB.supplySubMode="raid"
AllSetDB.profileKey="tank_plate"
local before={};G.supplyAllRecs=before
G.GetSupplyMarketPrice=function() error("level reminder triggered auction price lookup") end
carried={[211527]=1,[21072]=1,[21217]=3,[250342]=2,[250340]=3,[13454]=2,[20745]=1,[3827]=5,[1710]=1,[13444]=4}
local leveling=read()
assert(row(read({[1250971]=now+121}),"power").state=="active")
assert(row(read({[1250971]=now+120}),"power").state=="soon")
B.Options().threshold=60
assert(bagState(3,120) and row(read({[1250971]=now+120}),"power").state=="active",
    "ordinary leveling threshold changes must not shorten the sleep warning")
B.Options().threshold=nil
assert(row(leveling,"food").item==21072 and row(leveling,"power").item==250342)
level=29;assert(row(read(),"food").item==21072,"Sagefish Delight requires level 30")
level=30;assert(row(read(),"food").item==21217)
level=27;carried[21072]=nil
assert(row(leveling,"mp5").item==250340 and row(leveling,"coat16").item==20745)
assert(not row(leveling,"quick3827") and not row(leveling,"quick1710"),"leveling stock alone is not a missing effect")
local _,combatChoices=B.Plan()
assert(not row(combatChoices,"quick3827").enabled and not row(combatChoices,"quick1710").enabled)
B.SetChoice("quick3827",3827)
B.SetChoice("quick1710",1710)
local pinned=read()
assert(row(pinned,"quick3827") and row(pinned,"quick1710") and not row(pinned,"quick13444"))
B.SetChoice("quick3827",nil)
B.SetChoice("quick1710",nil)
assert(not row(leveling,"flask") and not row(leveling,"custom123456"))
assert(G.supplyAllRecs==before and AllSetDB.supplySubMode=="raid" and AllSetDB.profileKey=="tank_plate")
player="ROGUE"
assert(not row(read(),"quick3827") and not row(read(),"mp5"))
player="MAGE"
zone="raid"
assert(row(read(),"flask").item==13510 and row(read(),"custom123456") and not row(read(),"sleepingBag"))
zone="none"
do
    local foodOnly=function(id) return id==21023 and 1 or 0 end
    local high=G.CarriedLevelingSupplies(59,foodOnly,function(def) return def.estLv end)
    assert(not high[21023],"do not automatically pick stamina-only food for leveling XP")
end



-- CN tent experience is independent of both the bag and the basic campfire.
do
    local region,rested,maxXP,raid=5,nil,10000,false
    function GetCurrentRegion() return region end
    function UnitXPMax(u) assert(u=="player");return maxXP end
    function GetXPExhaustion() return rested end
    function IsInRaid() return raid end
    local function tent(a)
        return row(B.Visible(read(a),false,false),"tent")
    end
    B.Options().stockOnly=true
    assert(tent() and not tent().toy,"CN players without the toy can still benefit from a party tent")
    rested=1999;assert(tent(),"below 20 percent")
    rested=2000;assert(not tent(),"at 20 percent")
    rested=2300;B.Options().always=true;assert(not tent())
    rested=0;maxXP=0;assert(not tent())
    maxXP=10000
    assert(not tent({[1229451]=now+1}),"no renewal reminder during the final minute of the lockout")
    assert(tent({[1229741]=now+1200,[429959]=now+900}),"camp benefits and sleeping bag do not block the tent")
    local cd=C_Container.GetItemCooldown
    local own,remaining=true,0
    function PlayerHasToy(id) assert(id==288185);return own end
    C_Container.GetItemCooldown=function(id)
        if id~=288185 then return cd(id) end
        return now,remaining,1
    end
    local ready=tent({[1283391]=0})
    assert(ready.nearFire and B.Icon(ready)==4624631 and B.Name(ready)=="资深冒险者的探险帐篷")
    assert(ready.state=="missing" and not ready.progressEnd,"walking past a fire cannot start a timer")
    assert(B.Bind(button,ready) and attributes.type1=="toy" and attributes.toy1==288185 and not attributes.item1)
    local camp=tent({[1229739]=now+50})
    assert(camp.state=="camping" and camp.progressEnd==now+50 and camp.restedPercent==0,
        "use the remaining campfire time, even on a late first observation")
    assert(B.Bind(button,camp) and not attributes.type1 and not attributes.toy1,"do not interrupt resting")
    assert(tent({[1229739]=now-1}).toy==288185,"expired campfire cannot suppress an eligible reminder")
    assert(not tent({[1229739]=0,[1229741]=now+3600}).progressEnd,"no invented timer without a readable end time")
    assert(not tent({[1229739]=now+50,[1229451]=now+1600}),"Boosted Rest takes priority")
    rested=2000;assert(not tent({[1229739]=now+50}))
    rested=0
    remaining=80
    local crafting=tent({[1289723]=now+27})
    assert(crafting.progressEnd==now+27 and not crafting.recheck,"toy cooldown is not the rest timer")
    local guest=tent()
    assert(guest and guest.toyRemaining==80 and not guest.toy,"own toy cooldown still allows a teammate's tent")
    B.Bind(button,guest)
    assert(not attributes.type1 and not attributes.toy1,"clear the previous toy when the cell is reused")
    remaining,own=0,false
    assert(tent() and not tent().toy)
    assert(tent({[1229739]=now+20}).progressEnd==now+20,"resting at a party member's campfire")
    local oldSpell=C_Spell
    own=true
    C_Spell={GetSpellCooldown=function(id)
        assert(id==1325145)
        return {startTime=now-5,duration=70}
    end}
    local shared=tent()
    assert(shared.toyRemaining==65 and not shared.toy)
    C_Spell=oldSpell
    assert(not tent({restricted=true,unknown=true}),"restricted data never enables a toy action")
    C_Container.GetItemCooldown,PlayerHasToy=cd,nil
    region=1;assert(not tent(),"CN region only")
    region=5;raid=true;assert(not tent())
    raid=false;zone="raid";assert(not tent())
    zone="none";level=60;assert(not tent())
    level=27
    B.Profile().tent=false;assert(not tent())
    B.Profile().tent=nil
    B.Options().always,B.Options().stockOnly=nil,nil
    GetCurrentRegion,UnitXPMax,GetXPExhaustion,IsInRaid=nil,nil,nil,nil
end
-- Event transitions, no polling required after the bag cools down.
local wake
function C_Timer.NewTimer(delay,fn)
    wake={delay=delay,run=fn,Cancel=function() end}
    return wake
end
AllSetDB.buffManagerEnabled=true
C_UnitAuras.GetAuraDataByIndex=function() end
C_Item.GetWeaponEnchantInfo=function() return {} end
do
    local rested,stop=0,now+90
    function GetCurrentRegion() return 5 end
    function UnitXPMax() return 10000 end
    function GetXPExhaustion() return rested end
    C_UnitAuras.GetAuraDataByIndex=function(unit,i,filter)
        if filter=="HARMFUL" and i==1 then return {spellId=1234,expirationTime=now+1000} end
        if filter=="HARMFUL" and i==2 and stop>now then return {spellId=1229451,expirationTime=stop} end
    end
    B.ApplyEnabled()
    assert(events.UPDATE_EXHAUSTION and events.PLAYER_XP_UPDATE)
    assert(not row(shown,"tent") and wake and wake.delay>=90 and wake.delay<91)
    now=stop+1;wake.run()
    assert(row(shown,"tent"),"wake without a polling loop when the lockout ends")
    local oldGet=C_UnitAuras.GetPlayerAuraBySpellID
    local seated={spellId=1229739,expirationTime=now+50,duration=60}
    C_UnitAuras.GetPlayerAuraBySpellID=function(id)
        if id==1229739 then return seated end
    end
    trigger("UNIT_AURA","player")
    assert(row(shown,"tent").progressEnd==now+50 and wake.delay>=50 and wake.delay<51,
        "read the campfire directly when absent from the indexed scan")
    now=now+4; trigger("UPDATE_EXHAUSTION")
    assert(row(shown,"tent").progressEnd==now+46,"XP changes must not restart the timer")
    seated=nil;trigger("UNIT_AURA","player")
    assert(row(shown,"tent").state=="missing" and not row(shown,"tent").progressEnd,"standing cancels progress")
    seated={spellId=1229739,expirationTime=now+12}
    trigger("UNIT_AURA","player")
    now=now+12;wake.run()
    assert(row(shown,"tent").state=="missing","the campfire alone cannot confirm tent XP")
    seated={spellId=1229739,expirationTime=now+50}
    trigger("UNIT_AURA","player")
    assert(row(shown,"tent").progressEnd==now+50)
    C_UnitAuras.GetPlayerAuraBySpellID=oldGet
    rested=2000;trigger("UPDATE_EXHAUSTION")
    assert(not row(shown,"tent"))
    rested=1400;trigger("PLAYER_XP_UPDATE","player")
    assert(row(shown,"tent").restedPercent==14)
    fight=true;trigger("PLAYER_REGEN_DISABLED")
    assert(row(shown,"tent"),"an existing reminder stays visible as read-only")
    stop=now+80;trigger("UNIT_AURA","player")
    assert(not row(shown,"tent"),"a newly acquired lockout also clears the in-combat reminder")
    fight=false;trigger("PLAYER_REGEN_ENABLED")
    C_UnitAuras.GetAuraDataByIndex=function() end
    GetCurrentRegion,UnitXPMax,GetXPExhaustion=nil,nil,nil
end
cdStart,cdLength=now-50,80
B.ApplyEnabled()
assert(events.BAG_UPDATE_COOLDOWN and events.PLAYER_UPDATE_RESTING and events.ZONE_CHANGED_NEW_AREA)
assert(wake and wake.delay>=30 and wake.delay<31 and not row(shown,"sleepingBag"))
now=now+31;wake.run()
assert(row(shown,"sleepingBag"))
-- A cooldown started before a system restart can have an unsigned
-- millisecond timestamp near the end of the 32-bit clock.
do
    local wrap=4294967296/1000
    cdStart,cdLength=now-3550+wrap,3600
    trigger("BAG_UPDATE_COOLDOWN")
    assert(not row(shown,"sleepingBag") and wake.delay>=50 and wake.delay<51,
        "wrapped cooldown must wake in 50 seconds, not 49 days")
    now=now+wake.delay
    wake.run()
    assert(row(shown,"sleepingBag"),"the bag is ready after the wrapped cooldown")
    cdStart,cdLength=now-4200+wrap,3600
    trigger("BAG_UPDATE_COOLDOWN")
    assert(row(shown,"sleepingBag"),"a stale wrapped start cannot hide a ready bag")
    cdStart,cdLength=now,1.5
    trigger("BAG_UPDATE_COOLDOWN")
    assert(row(shown,"sleepingBag"),"casting another spell does not put the bag on cooldown")
    cdStart,cdLength=0,0
end
do
    local original,other,spell=C_Container.GetItemCooldown,C_Item.GetItemCooldown,C_Spell
    C_Container.GetItemCooldown=nil
    C_Item.GetItemCooldown=function(id)
        assert(id==211527)
        return {startTime=0,duration=0,isEnabled=true}
    end
    trigger("BAG_UPDATE_COOLDOWN")
    assert(row(shown,"sleepingBag"),"bag can use the item API with a structured result")
    C_Container.GetItemCooldown=function()return 0,0,0 end
    trigger("BAG_UPDATE_COOLDOWN")
    assert(row(shown,"sleepingBag"),"a transient disabled result may be resolved by the item API")
    C_Item.GetItemCooldown=nil
    C_Spell={GetSpellCooldown=function(id)
        assert(id==429961)
        return {startTime=now-120,duration=300,isEnabled=true}
    end}
    trigger("BAG_UPDATE_COOLDOWN")
    assert(not row(shown,"sleepingBag") and row(watch,"sleepingBag").cooldown==180)
    C_Spell=nil
    trigger("BAG_UPDATE_COOLDOWN")
    assert(row(shown,"sleepingBag"),"zero duration and no cooldown must not suppress the reminder")
    local oldSecret=issecretvalue
    local private={}
    function issecretvalue(x) return rawequal(x,private) end
    C_Container.GetItemCooldown=function() return private,0,0 end
    C_Item.GetItemCooldown=function() return 0,0,1 end
    trigger("BAG_UPDATE_COOLDOWN")
    assert(not row(shown,"sleepingBag") and row(watch,"sleepingBag").state=="unknown")
    issecretvalue=oldSecret
    C_Item.GetItemCooldown=nil
    C_Container.GetItemCooldown=function() return nil end
    wake=nil
    trigger("BAG_UPDATE_COOLDOWN")
    assert(wake and wake.delay<=5 and not row(shown,"sleepingBag"),"recover without another bag event")
    C_Container.GetItemCooldown,C_Item.GetItemCooldown,C_Spell=original,other,spell
    wake.run()
    assert(row(shown,"sleepingBag"))
end
do
    local get=C_UnitAuras.GetAuraDataByIndex
    local expiration=now+930
    C_UnitAuras.GetAuraDataByIndex=function(_,i)
        if i==1 then return {spellId=429959,expirationTime=expiration,applications=3} end
    end
    B.Options().bagCooldown=true
    cdStart,cdLength=now,600
    trigger("UNIT_AURA","player")
    assert(not row(shown,"sleepingBag") and wake.delay>=30 and wake.delay<31,
        "wake when the buff becomes due even if the bag will still be on cooldown")
    now=now+wake.delay;wake.run()
    assert(row(shown,"sleepingBag").cooldown>569)
    C_UnitAuras.GetAuraDataByIndex=get
    cdStart,cdLength=0,0
    B.Options().bagCooldown=nil
end
do
    -- Loading screens may publish the inventory after the initial plan.
    carried[211527]=nil
    trigger("PLAYER_ENTERING_WORLD")
    assert(not row(shown,"sleepingBag"))
    carried[211527]=1
    trigger("BAG_UPDATE_COOLDOWN")
    assert(row(shown,"sleepingBag"),"refresh the bag after a late inventory update")
    local read=C_UnitAuras.GetPlayerAuraBySpellID
    local stacks=3
    C_UnitAuras.GetPlayerAuraBySpellID=function(id)
        if id==429959 then return {spellId=id,applications=stacks,expirationTime=now+10800} end
    end
    trigger("UNIT_AURA","player")
    assert(not row(shown,"sleepingBag") and row(watch,"sleepingBag").stacks==3,
        "public XP aura missing from indexed scan must still count")
    stacks=2
    trigger("UNIT_AURA","player")
    local partial=assert(row(shown,"sleepingBag"),"a long buff timer does not mean full stacks")
    assert(partial.stacks==2 and partial.state=="partial")
    B.SetChoice("sleepingBag",false)
    trigger("BAG_UPDATE_COOLDOWN")
    assert(not row(shown,"sleepingBag"))
    B.SetChoice("sleepingBag",nil)
    C_UnitAuras.GetPlayerAuraBySpellID=read
    trigger("UNIT_AURA","player")
end
-- Lying down makes the player rested and starts the item cooldown. The
-- countdown is for the next stack, not that cooldown or the two-hour aura.
resting=true
cdStart,cdLength=now,3600
local sleep={spellId=1331671,auraInstanceID=91,expirationTime=0}
local xp
C_UnitAuras.GetAuraDataByIndex=function(_,i)
    if i==1 then return sleep end
    if i==2 then return xp end
end
local function progress(seconds,stacks)
    trigger("UNIT_AURA","player")
    local r=assert(row(shown,"sleepingBag"),"sleeping progress missing")
    assert(r.state=="sleeping" and r.stacks==stacks and math.ceil(r.progressEnd-now)==seconds)
    assert(B.Bind(button,r) and not attributes.type1,"sleep timer cannot unroll another bag")
end
trigger("PLAYER_UPDATE_RESTING")
now=now+7;progress(53,0)
now=now+53
xp={spellId=429959,applications=1,expirationTime=now+7200}
progress(60,1)
now=now+11;progress(49,1)
sleep=nil
trigger("UNIT_AURA","player")
assert(not row(shown,"sleepingBag"),"standing up clears the progress even while still rested")
sleep={spellId=1331671,auraInstanceID=92,expirationTime=0}
xp.applications=2;progress(60,2)
xp.applications=3;trigger("UNIT_AURA","player")
assert(not row(shown,"sleepingBag"),"no fourth stack")
-- Starting a new rest at 3/3 and four minutes remaining should time a
-- refresh, not invent a fourth stack or enable a second use.
sleep=nil
xp.expirationTime=now+240
resting=false;trigger("PLAYER_UPDATE_RESTING")
sleep={spellId=1331671,auraInstanceID=93,expirationTime=0}
resting=true;trigger("PLAYER_UPDATE_RESTING")
now=now+6;progress(54,3)
xp.expirationTime=now+7200;trigger("UNIT_AURA","player")
assert(not row(shown,"sleepingBag"),"a completed full-stack refresh ends the timer")
sleep,xp=nil,nil
local public=C_UnitAuras.GetPlayerAuraBySpellID
C_UnitAuras.GetPlayerAuraBySpellID=function(id)
    if id==1331671 then return {spellId=id,auraInstanceID=95,expirationTime=0} end
    if id==429959 then return {spellId=id,applications=2,expirationTime=now+7200} end
end
progress(60,2)
now=now+7;progress(53,2)
C_UnitAuras.GetPlayerAuraBySpellID=public
C_UnitAuras.GetAuraDataByIndex=function() end
-- Some Forever clients show the actual rest transition but no indexed
-- tracking aura. A city rest alone must never start a new timer.
resting=false;trigger("PLAYER_UPDATE_RESTING")
local function cast(spell)
    callbacks.OnEvent(frame,"UNIT_SPELLCAST_SUCCEEDED","player","cast",spell)
end
cast(429961)
resting=true;trigger("PLAYER_UPDATE_RESTING")
now=now+7;progress(53,0)
resting=false;trigger("PLAYER_UPDATE_RESTING")
resting=true;trigger("PLAYER_UPDATE_RESTING")
assert(not row(shown,"sleepingBag"),"ordinary rest cannot restart an interrupted timer")
cdStart,cdLength,resting=0,0,false
trigger("PLAYER_UPDATE_RESTING")
fight=true;cdEnabled=0
trigger("PLAYER_REGEN_DISABLED")
assert(row(shown,"sleepingBag") and row(shown,"sleepingBag").stacks==0,"in-combat usability cannot hide the 0/3 reminder")
fight=false;cdEnabled=1;trigger("PLAYER_REGEN_ENABLED")
local expiresAt=now+1560
C_UnitAuras.GetAuraDataByIndex=function(_,i)
    if i==1 then return {spellId=429959,applications=3,expirationTime=expiresAt} end
end
trigger("UNIT_AURA","player")
assert(not row(shown,"sleepingBag") and wake.delay>=660 and wake.delay<661,"wake at fifteen minutes left")
now=now+wake.delay;wake.run()
assert(row(shown,"sleepingBag").state=="soon")
-- Sagefish Delight (21217): the visible fork is the 24 s Food effect
-- rather than the hidden 10 s Nutritious Food spell on some clients.
do
    level=46
    carried[21217]=16
    local fork={spellId=435,duration=24,expirationTime=now+18,icon=133950}
    C_UnitAuras.GetAuraDataByIndex=function(_,i) if i==1 then return fork end end
    trigger("BAG_UPDATE_DELAYED")
    local r=assert(row(shown,"food"))
    assert(r.state=="eating" and r.progressEnd==now+4,"fork at 18s should show 4s until Well Fed")
    assert(r.item==21217 and r.count==16 and B.Bind(button,r) and not attributes.type1)
    assert(wake.delay>=4 and wake.delay<5)
    now=now+2;trigger("UNIT_AURA","player")
    assert(row(shown,"food").progressEnd==now+2,"do not restart the meal on aura changes")
    C_UnitAuras.GetAuraDataByIndex=function() end
    trigger("UNIT_AURA","player")
    r=assert(row(shown,"food"))
    assert(r.state=="missing" and B.Bind(button,r) and attributes.item1=="item:21217","standing restores click")
    -- A final serving leaves no item for the leveling planner to rank.
    carried[21217]=1
    trigger("BAG_UPDATE_DELAYED")
    carried[21217]=nil
    fork.expirationTime=now+24
    C_UnitAuras.GetAuraDataByIndex=function(_,i) if i==1 then return fork end end
    trigger("BAG_UPDATE_DELAYED")
    local last=assert(row(shown,"food"),"stock reaching zero must not erase the fork timer")
    assert(last.progressEnd==now+10 and not last.item and B.Bind(button,last) and not attributes.type1)
    now=now+10
    C_UnitAuras.GetAuraDataByIndex=function(_,i)
        if i==1 then return fork end
        if i==2 then return {spellId=1249520,expirationTime=now+900} end
    end
    wake.run()
    assert(not row(shown,"food"),"the 14 remaining healing seconds must not restart progress")
    C_UnitAuras.GetAuraDataByIndex=function() end
end
local mealEnd=now+8
do
    local direct=C_UnitAuras.GetPlayerAuraBySpellID
    local apiSpell=C_Item.GetItemSpell
    local teaEnd=now+27
    C_Item.GetItemSpell=function(item)
        if item==249870 then return "营养饮料",1249925 end
    end
    carried[249870]=3
    B.SetChoice("food",249870)
    C_UnitAuras.GetAuraDataByIndex=function(_,i)
        if i==1 then return {spellId=1137,expirationTime=teaEnd,duration=30} end
    end
    trigger("BAG_UPDATE_DELAYED")
    assert(not row(shown,"food") or not row(shown,"food").progressEnd,"plain water is not a meal")
    cast(1249925)
    trigger("UNIT_AURA","player")
    assert(row(shown,"food").progressEnd==now+7,"recognized nutritious drink uses its drink channel")
    carried[249870]=nil
    B.SetChoice("food",nil)
    C_UnitAuras.GetAuraDataByIndex=function() end
    C_UnitAuras.GetPlayerAuraBySpellID=function(spell)
        if spell==435 then return {spellId=435,expirationTime=now+18,duration=24} end
    end
    cast(1249507)
    trigger("UNIT_AURA","player")
    assert(row(shown,"food") and row(shown,"food").progressEnd==now+4,"direct lookup after a bag cast")
    C_UnitAuras.GetPlayerAuraBySpellID=direct
    C_Item.GetItemSpell=apiSpell
    trigger("UNIT_AURA","player")
    assert(not row(shown,"food"),"a cast alone must not leave a timer after interruption")
end
carried[21217]=nil
C_UnitAuras.GetAuraDataByIndex=function(_,i)
    if i==1 then return {spellId=1249507,expirationTime=mealEnd,duration=10,icon=123} end
end
trigger("BAG_UPDATE_DELAYED")
assert(row(shown,"food") and row(shown,"food").progressEnd==mealEnd,"finish eating the last serving")
assert(not row(watch,"food").item,"no stale food action")
assert(wake.delay>=8 and wake.delay<9,"one completion timer for the actual food buff")
local observed=now
now=now+8
C_UnitAuras.GetAuraDataByIndex=function(_,i)
    if i==1 then return {spellId=1249520,expirationTime=now+900} end
end
wake.run()
assert(not row(shown,"food"))
carried[21217]=3
C_UnitAuras.GetAuraDataByIndex=function(_,i)
    if i==1 then return {spellId=5006,expirationTime=observed+24,duration=24} end
end
trigger("BAG_UPDATE_DELAYED")
assert(row(shown,"food").progressEnd-now==2,"only two of the ten seconds remain")
C_UnitAuras.GetAuraDataByIndex=function() end
trigger("UNIT_AURA","player")
assert(row(shown,"food").state=="missing" and not row(shown,"food").progressEnd)
resting=true;trigger("PLAYER_UPDATE_RESTING")
assert(not row(shown,"sleepingBag"))
resting=false;trigger("PLAYER_UPDATE_RESTING")
assert(row(shown,"sleepingBag"))
zone="raid";fight=true;trigger("ZONE_CHANGED_NEW_AREA")
assert(not row(shown,"sleepingBag") and not row(watch,"flask"),"do not replace secure actions in combat")
fight=false;trigger("PLAYER_REGEN_ENABLED")
assert(row(watch,"flask"))
zone="none";trigger("PLAYER_ENTERING_WORLD")
assert(row(watch,"sleepingBag") and not row(watch,"flask"))
trigger("PLAYER_LEVEL_UP",60)
assert(B.Mode()=="raid" and row(watch,"flask") and not row(watch,"sleepingBag"))
