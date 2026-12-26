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
B.ApplyEnabled()
assert(events.UNIT_AURA and row(shown,"mageArmor") and row(shown,"agi"))
fight=true
trigger("PLAYER_REGEN_DISABLED")
assert(combat and row(shown,"mageArmor") and not row(shown,"agi"))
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
local instant=read()
local hp=row(instant,"quick13446")
assert(hp and hp.state=="quick" and hp.count==2 and not row(instant,"quick13444"))
assert(not row(B.Visible(instant,false,false),"quick13446"))
assert(not row(B.Visible(instant,true,true),"quick13446"))
B.SetChoice("quick13446",false)
assert(not row(read(),"quick13446"))
B.SetChoice("quick13446",nil)
G.prepActivePack.itemSet={[13933]=true}
local eating=read({[1249500]=now+20})
assert(not row(B.Visible(eating,false,false),"food"),"do not prompt for a second meal while eating")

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
assert(row(read(),"quick11951") and row(read(),"quick11952"),"carry instant recovery items on the Alt bar")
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
assert(not bagState(3,780) and not bagState(3,121),"a full sleeping bag follows leveling reminders")
assert(bagState(3,120).state=="soon","two minute sleep warning")
cdStart,cdLength=now-100,3600
local sleeping,cooling=bagState(1,6000)
assert(not sleeping and cooling.cooldown==3500)
cdStart,cdLength=0,0
resting=true;assert(not bagState())
resting=false
zone="party";assert(not bagState())
zone="raid";assert(not bagState() and row(read(),"flask"))
zone="none"
assert(not row(B.Visible(read(),true,false,{sleepingBag=true}),"sleepingBag"))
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
carried={[211527]=1,[21217]=3,[250342]=2,[250340]=3,[13454]=2,[20745]=1,[3827]=5,[1710]=1,[13444]=4}
local leveling=read()
assert(row(read({[1250971]=now+121}),"power").state=="active")
assert(row(read({[1250971]=now+120}),"power").state=="soon")
B.Options().threshold=60
assert(not bagState(3,120) and row(read({[1250971]=now+120}),"power").state=="active")
B.Options().threshold=nil
assert(row(leveling,"food").item==21217 and row(leveling,"power").item==250342)
assert(row(leveling,"mp5").item==250340 and row(leveling,"coat16").item==20745)
assert(row(leveling,"quick3827") and row(leveling,"quick1710") and not row(leveling,"quick13444"))
assert(not row(leveling,"flask") and not row(leveling,"custom123456"))
assert(G.supplyAllRecs==before and AllSetDB.supplySubMode=="raid" and AllSetDB.profileKey=="tank_plate")
player="ROGUE"
assert(not row(read(),"quick3827") and not row(read(),"mp5"))
player="MAGE"
zone="raid"
assert(row(read(),"flask").item==13510 and row(read(),"custom123456") and not row(read(),"sleepingBag"))
zone="none"



-- Event transitions, no polling required after the bag cools down.
local wake
function C_Timer.NewTimer(delay,fn)
    wake={delay=delay,run=fn,Cancel=function() end}
    return wake
end
AllSetDB.buffManagerEnabled=true
C_UnitAuras.GetAuraDataByIndex=function() end
C_Item.GetWeaponEnchantInfo=function() return {} end
cdStart,cdLength=now-50,80
B.ApplyEnabled()
assert(events.BAG_UPDATE_COOLDOWN and events.PLAYER_UPDATE_RESTING and events.ZONE_CHANGED_NEW_AREA)
assert(wake and wake.delay>=30 and wake.delay<31 and not row(shown,"sleepingBag"))
now=now+31;wake.run()
assert(row(shown,"sleepingBag"))
local expiresAt=now+780
C_UnitAuras.GetAuraDataByIndex=function(_,i)
    if i==1 then return {spellId=429959,applications=3,expirationTime=expiresAt} end
end
trigger("UNIT_AURA","player")
assert(not row(shown,"sleepingBag") and wake.delay>=660 and wake.delay<661,"wake at two minutes left")
now=now+wake.delay;wake.run()
assert(row(shown,"sleepingBag").state=="soon")
C_UnitAuras.GetAuraDataByIndex=function() end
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
