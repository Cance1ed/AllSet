-- Real planner, saved outfits and event loop, with mock inventory boundaries.
local G={}
AllSetCore,AllSetDB=G,{}
assert(loadfile("Gear.lua"))("AllSet",G)
function UnitClass()return "潜行者","ROGUE",4 end
function UnitLevel()return 60 end
function UnitOnTaxi()return false end
function UnitIsDeadOrGhost()return false end
function InCombatLockdown()return false end
function GetHitModifier()return 0 end
function GetCombatRatingBonus()return 8 end
function GetCombatRating()return 80 end
CR_HIT_MELEE=6
local handler,timer
function CreateFrame()return {RegisterEvent=function()end,UnregisterAllEvents=function()end,SetScript=function(_,_,fn)handler=fn end}end
C_Timer={After=function(_,fn)timer=fn end}
C_Item={}
function G.IsModuleEnabled()return true end
function G.InvalidateSpecCache()end
function G.GetActiveTab()return "other" end
for _,file in ipairs({"Context","Catalog","RaidSources","Resistance","Inventory","Planner","Talents","Outfits","Guide","Module"})do
    dofile("AllSet_Scenarios/"..file..".lua")
end
local S=G.Scenarios
local ctx={group=1,profileID="one",profile={pins={}},tags={undead=true},zone="测试",floor=8,mode="melee",class="ROGUE",spec={weights={}}}
local inv={ctx=ctx,owned={},byGuid={},bags={},worn={}}
function S.Context()return ctx end
function S.Scan()return inv end
function S.Score(i)return i and i.score or 0 end
function S.Eligible(i,slot)return not i.locked end
local originals={}
function S.Originals()return originals end
function S.Busy() return false end
local function add(id,slot,stat,val,worn)
    local it={name="测试"..id,id=id,guid="copy"..id,indices={S.slotIndex[slot]},stats={[stat]=val},hit=0}
    inv.byGuid[it.guid]=it;inv.owned[id]={it}
    if worn then it.slot=slot;inv.worn[slot]=it
    else it.bag=0;it.index=#inv.bags+1;inv.bags[it.index]=it end
    return it
end
local hat=add(81001,1,"FIRE_RESISTANCE",5,true)
hat.hit=20;hat.score=90
local alt=add(81002,1,"FIRE_RESISTANCE",24)
local safe=add(81003,1,"FIRE_RESISTANCE",15)
safe.hit=20
local off=add(81004,2,"FROST_RESISTANCE",33)
local locked=add(81005,5,"FIRE_RESISTANCE",90)
locked.locked=true
local old=add(81006,10,"FIRE_RESISTANCE",20,true)
local weak=add(81007,10,"FIRE_RESISTANCE",4)
weak.score=500
local unbound=add(81008,8,"FIRE_RESISTANCE",50)
unbound.bindRisk=true
local fire=S.Plan(inv,"resFire")
assert(fire.resistance=="resFire" and fire.beforeResist==25 and fire.afterResist==35)
assert(fire.count==1 and fire.changes[1].guid==safe.guid and not fire.warnings[1])
assert(fire.risk and fire.risk.afterResist==44 and fire.risk.warnings[1]:find("命中"))
assert(S.Plan(inv,"resFrost").afterResist==33)
assert(S.Plan(inv).count==0,"resistance must never enter a regular recommendation")
local all={}
S.ReadResistLine(all,"+5 所有抗性")
S.ReadResistLine(all,"+7 冰霜抗性")
S.ReadResistLine(all,"(2) 套装：+90 火焰抗性")
S.ReadResistLine(all,"使用：火焰抗性提高100点，持续10秒。")
S.ReadResistLine(all,"+10 Fire Resistance")
assert(S.ResistValue(all,"resFire")==15 and S.ResistValue(all,"resFrost")==12)
all.stats={FIRE_RESISTANCE=15}
assert(S.ResistValue(all,"resFire")==15)
local coverage=S.SlotCoverage(inv,true)
NaowhForever={Journal={ItemStats={[81090]={1,51,52},[81091]={5,55}},NotYet={[81091]=true}}}
assert(#S.JournalResistances()[81090].tags==2 and not S.JournalResistances()[81091])
assert(S.CacheResistance(81090,{slot=1},{{leftText="|cff00ff00+12 火焰抗性|r"}}))
local missing=S.Guide(inv,"resFire","81090","missing")
assert(#missing==1 and missing[1].data.value==12 and not missing[1].item)
assert(#S.Guide(inv,"resFire","81090","owned")==0)
assert(#S.Guide(inv,"resNature","81091","match")==0)
assert(S.Plan(inv,"resFire").afterResist==35)
for _,tag in ipairs(S.ResistOrder)do
    assert(S.Resistances[tag].name and coverage[tag].total>0)
    assert(#S.Guide(inv,tag,"","match")>0)
end
local rows=S.Guide(inv,"resFire","81003","match")
assert(#rows==1 and rows[1].effect:find("15") and rows[1].item==safe)
assert(#S.Guide(inv,"resFire","81004","match")==0)
assert(not S.FeatureEnabled("resistance"))
assert(S.SetFeatureEnabled("resistance",true))
local key=assert(S.SaveOutfit(inv,fire,"火抗",333,true,"resFire"))
local db=S.DB()
assert(S.Saved(key).kind=="resistance" and S.Saved(key).items[10].id==old.id)
ctx.tags.resFire=true
S.SetPreferred(ctx,key)
assert(not S.Preferred(ctx,"resFire") and not S.CanAutoUse(ctx,key) and not S.AutomaticPlan(inv))
local saved=S.SavedPlan(inv,key)
assert(saved.resistance and saved.count==1 and saved.afterResist==35 and not saved.warnings[1])
local runs=0
function S.Execute()runs=runs+1;return true end
db.auto=true
S.ApplyEnabled();timer()
assert(not S.Run(saved,true,true) and not S.Run(fire,true,true) and runs==0)
assert(S.Run(saved,false,false) and runs==1)
originals[1]=hat
ctx.zone="换地图"
handler(nil,"ZONE_CHANGED"); timer()
S.SetAutomatic(false);S.SetAutomatic(true);timer()
assert(db.managed and not db.managed.automatic and runs==1,"manual resistance outfit must stay put")
assert(S.SetFeatureEnabled("resistance",false))
timer()
assert(runs==1 and not S.SavedPlan(inv,key,true) and db.outfits[key].enabled)
assert(S.SetFeatureEnabled("resistance",true) and S.Saved(key).enabled)
print("PASS: manual resistance scenes")
