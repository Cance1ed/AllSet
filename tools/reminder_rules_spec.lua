-- Real planning, evaluation and event dispatch with a simulated Forever client.
local B,G={},{UI={}}
local now,zone,combat,mounted,resting=100,"none",false,false,false
local main,off={},{}
local secret={}
local events,listener,all,visible={}
function UnitClass() return "ROGUE","ROGUE" end
function UnitLevel() return 60 end
function GetTime() return now end
function InCombatLockdown() return combat end
function UnitIsDeadOrGhost() return false end
function IsInInstance() return zone~="none",zone end
function IsMounted() return mounted end
function IsResting() return resting end
function issecretvalue(value) return rawequal(value,secret) end
function CreateFrame()
    return {RegisterEvent=function(_,e) events[e]=true end,
        RegisterUnitEvent=function(_,e,u) events[e]=u end,
        UnregisterAllEvents=function() events={} end,
        SetScript=function(_,e,f) if e=="OnEvent" then listener=f end end}
end
Enum={WeaponSlot={MainHand=0,OffHand=1},ItemEnchantType={Temporary=1,Imbue=2}}
C_UnitAuras={GetAuraDataByIndex=function() end}
C_Item={GetItemCount=function() return 3 end,GetWeaponEnchantInfo=function(slot)
    if slot==0 then return main else return off end
end}
AllSetDB={buffManagerEnabled=true}
for _,name in ipairs({"Modules","Data_Prep","Prep"}) do
    assert(loadfile(name..".lua"))("AllSet",G)
end
G.ApplyBuffMinutes=function() end
G.RaidWeaponHands=function() return "sharp","sharp" end
G.prepActivePack={key="test",itemSet={[13510]=true,[13933]=true,[13452]=true,[10309]=true,
    [18262]=true,[8928]=true,[8985]=true}}
function B.Render(rows,shown) all,visible=rows,shown end
for _,name in ipairs({"Catalog","Tracker","Events"}) do
    assert(loadfile("AllSet_Buffs/"..name..".lua"))("AllSet_Buffs",B)
end
local function find(rows,key)
    for _,r in ipairs(rows) do if r.key==key then return r end end
end
local function evaluate(auras)
    local _,hands=B.Snapshot(now)
    return B.Evaluate(B.Plan(),auras or {},hands,now)
end
local options=B.Options()
local base=evaluate()
assert(find(base,"food").warn==300 and find(base,"flask").warn==300)
assert(not find(base,"chili") and not find(base,"quick13446"))
options.warnByKind={food=60,elixir=180,flask=720,weapon=45,scroll=120}
local rows=evaluate({[1249520]=now+61,[17538]=now+180,[17626]=now+720,[12174]=now+121})
assert(find(rows,"food").state=="active" and find(rows,"food").warn==60,"food override")
assert(find(rows,"agi").state=="soon" and find(rows,"agi").warn==180)
assert(find(rows,"flask").state=="soon" and find(rows,"flask").warn==720)
assert(find(rows,"scroll5").state=="active" and find(rows,"scroll5").warn==120)
assert(find(rows,"coat16").warn==45 and find(rows,"poison17").warn==45)
assert(B.Warning({key="shout",group=B.byKey.shout},300)==20)
assert(B.Warning({key="tent",group=B.tent},300)==300)
assert(B.Warning({key="sleepingBag",group=B.sleepingBag},300)==900)
assert(B.SetMode("level"))
local leveling=B.Options()
assert(leveling~=options and B.Warning(find(rows,"food"),B.Threshold())==120)
leveling.warnByKind={food=30}
assert(B.Warning(find(rows,"food"),B.Threshold())==30)
assert(B.SetMode("raid") and B.Warning(find(rows,"food"),B.Threshold())==60)
options.warnByKind.food=nil
assert(B.Warning(find(rows,"food"),B.Threshold())==300)

-- Automatic pack selection still accepts the whole group. Explicit selection
-- only blocks a different live effect, including during its last seconds.
assert(find(evaluate({[17628]=now+900}),"flask").state=="active")
B.SetChoice("flask",13512)
local conflict=find(evaluate({[17626]=now+1}),"flask")
assert(conflict.state=="conflict" and conflict.conflict==17626 and conflict.infoOnly)
assert(conflict.remaining==1 and find(B.Visible({conflict},false,false),"flask"))
assert(find(evaluate({[17626]=now}),"flask").state=="missing")
assert(find(evaluate({[17628]=0}),"flask").state=="active")
assert(find(evaluate({[17628]=now+30,[17626]=0}),"flask").state=="soon")
assert(find(evaluate({unknown=true}),"flask").state=="unknown")
assert(find(evaluate({truncated=true}),"flask").state=="unknown")
local queried={checked={},unknown=true}
C_UnitAuras.GetPlayerAuraBySpellID=function(id)
    if id==17627 then return {spellId=id,expirationTime=now+300} end
end
assert(find(evaluate(queried),"flask").conflict==17627)
C_UnitAuras.GetPlayerAuraBySpellID=nil
B.SetChoice("flask",274276)
assert(find(evaluate({[1293743]=0}),"flask").state=="active")
assert(find(evaluate({[1293740]=0}),"flask").conflict==1293740)
assert(B.Profile().flask==274276 and G.prepActivePack.itemSet[13510])

-- Each hand exposes an independent temporary enchant and class imbue.
local function enchant(kind,id,seconds)
    return {hasEnchant=true,enchantType=kind,enchantID=id,timeLeft=seconds*1000}
end
main={enchant(1,2506,120),enchant(2,625,15)}
off={enchant(2,627,120),enchant(1,2506,30)}
rows=evaluate()
assert(find(rows,"coat16").remaining==120 and find(rows,"poison16").state=="soon")
assert(find(rows,"coat17").state=="soon" and find(rows,"poison17").remaining==120)
main={enchant(1,secret,60)}
off={enchant(2,nil,60)}
rows=evaluate()
assert(find(rows,"coat16").state=="unknown" and find(rows,"poison16").state=="missing")
assert(find(rows,"poison17").state=="unknown" and find(rows,"coat17").state=="missing")
main={enchant(2,625,60)}
main[1].timeLeft=secret
off={enchant(1,99999,120),enchant(2,627,120)}
rows=evaluate()
assert(find(rows,"poison16").state=="active" and not find(rows,"poison16").remaining)
assert(find(rows,"coat17").state=="unknown" and find(rows,"poison17").state=="active")
main,off={enchant(1,625,120)},nil
rows=evaluate()
assert(find(rows,"poison16").state=="missing","a temporary record cannot satisfy a poison")
assert(find(rows,"coat17").state=="unknown" and find(rows,"poison17").state=="unknown")
local modern=C_Item.GetWeaponEnchantInfo
C_Item.GetWeaponEnchantInfo=nil
GetWeaponEnchantInfo=function() return true,60000,0,2506,true,40000,0,627 end
local legacy=evaluate()
assert(find(legacy,"coat16").state=="active" and find(legacy,"poison17").state=="soon")
assert(find(legacy,"poison16").state=="unknown" and find(legacy,"coat17").state=="unknown",
    "the single-record API cannot prove the other layer is absent")
GetWeaponEnchantInfo=function() error("temporarily unavailable") end
assert(find(evaluate(),"coat16").state=="unknown")
GetWeaponEnchantInfo=nil
C_Item.GetWeaponEnchantInfo=modern

-- Scene filters affect visibility, never the selected plan or progress.
mounted,resting=true,true
assert(not B.SuppressConsumables())
options.hideMounted=true
assert(B.SuppressConsumables())
mounted=false
assert(not B.SuppressConsumables())
options.hideResting=true
assert(B.SuppressConsumables())
resting=false
options.scope="instances"
for _,area in ipairs({"none","pvp","arena","party","raid"}) do
    zone=area
    assert(B.SuppressConsumables()==(zone~="party" and zone~="raid"))
end
options.scope="raid"
assert(not B.SuppressConsumables())
zone="party"
assert(B.SuppressConsumables())
assert(B.SetMode("level") and not B.SuppressConsumables())
assert(B.SetMode("raid") and B.SuppressConsumables())
local sample={conflict,find(rows,"agi"),find(rows,"coat16"),find(rows,"poison16")}
for _,g in ipairs({B.byKey.shout,B.byKey.fort,B.byKey.blessing,B.sleepingBag,B.tent}) do
    sample[#sample+1]={key=g.key,group=g,state="missing"}
end
sample[#sample+1]={key="food",group=B.byKey.food,state="eating",progressEnd=now+3}
local shown=B.Visible(sample,false,false)
assert(#shown==7 and find(shown,"food") and find(shown,"poison16") and find(shown,"blessing"))
assert(not find(shown,"flask") and not find(shown,"agi") and not find(shown,"coat16"))
assert(B.IsConsumable({key="quick13446",group=B.byKey.quick13446}))
options.scope="all"
main,off={},{}
B.ApplyEnabled()
assert(events.PLAYER_MOUNT_DISPLAY_CHANGED and events.WEAPON_ENCHANT_CHANGED)
assert(find(visible,"food") and find(visible,"poison16"))
mounted=true
listener(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
assert(not find(visible,"food") and find(all,"food") and find(visible,"poison16"))
mounted=false
listener(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
assert(find(visible,"food"))
combat=true
listener(nil,"PLAYER_REGEN_DISABLED")
main={enchant(2,625,60)}
listener(nil,"WEAPON_ENCHANT_CHANGED")
assert(not find(visible,"poison16") and find(visible,"coat16"))
resting=true
listener(nil,"PLAYER_UPDATE_RESTING")
assert(not find(visible,"food") and find(all,"food"))
