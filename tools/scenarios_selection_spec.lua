-- Exact, enabled snapshots are the only automatic inputs, even when the
-- optimizer could add another, higher scoring item for free.
local db={auto=true,groups={},outfits={},features={mount=true,special=true}}
local S={slotIndex={[1]=1,[5]=2,[13]=3},Tags={forest="森林与草原",undead="亡灵",mount="骑乘"}}
AllSetCore={inventorySlots={1,5,13},shortSlots={"头","胸","饰品"},Scenarios=S}
local ctx={profileID="1/rogue",profile={pins={}},group=1,floor=0,tags={forest=true},spec={weights={ATTACK_POWER=1}}}
function S.DB()return db end
function S.Busy()return false end
function S.Queue()end
function S.Context()return ctx end
function S.Score()return 0 end
function S.Eligible()return true end
function S.Originals()return {} end
function InCombatLockdown()return false end
function S.Matches(data,tags)return tags[data.tags[1]] end
dofile("AllSet_Scenarios/Talents.lua")
dofile("AllSet_Scenarios/Riding.lua")
dofile("AllSet_Scenarios/Planner.lua")
dofile("AllSet_Scenarios/Outfits.lua")
local inv={ctx=ctx,owned={},worn={},byGuid={},bags={}}
local function add(slot,name,bonus)
    local data={tags={"forest"},kind="attack",value=bonus}
    local v={id=100+#inv.bags,indices={S.slotIndex[slot]},bag=0,index=#inv.bags+1,name=name,guid=name,data=data}
    inv.byGuid[name]=v;inv.bags[v.index]=v;inv.owned[v.id]={v}
    return v
end
local first=add(1,"saved",12)
local better=add(1,"unsaved",100)
local bonus=add(5,"extra",55)
assert(S.Plan(inv).count==2)
assert(not S.AutomaticPlan(inv))
local function save(item,enabled)
    local k=S.SaveOutfit(inv,{changes={[1]=item},blocked={}},item.name,123,enabled,"forest")
    assert(k)
    return k
end
local a,b=save(first,true),save(better,false)
local p=S.AutomaticPlan(inv)
assert(p.count==1 and p.changes[1].guid=="saved" and not p.changes[5])
assert(S.EnableSaved(b,true))
assert(S.AutomaticPlan(inv).outfitKey==b)
S.SetPreferred(ctx,a)
assert(S.AutomaticPlan(inv).outfitKey==a)
inv.byGuid.saved=nil
assert(S.AutomaticPlan(inv).outfitKey==b)
better.bindRisk=true
assert(not S.AutomaticPlan(inv))
better.bindRisk=nil
assert(S.EnableSaved(b,false))
assert(not S.AutomaticPlan(inv))
assert(S.SavedPlan(inv,b,true).count==1 and not S.SavedPlan(inv,b))
db.outfits[b].enabled=nil
assert(#S.OutfitList()==1 and not S.AutomaticPlan(inv))
inv.byGuid.saved=first
ctx.tags.mount=true;assert(not S.AutomaticPlan(inv))
ctx.tags.mount=nil
ctx.profileID="2/rogue";ctx.profile={pins={}}
assert(not S.AutomaticPlan(inv))
-- When switching snapshots, replacing a temporary part with its original
-- loses the previous effect. Repeated BAG_UPDATEs must not alternate outfits.
ctx.profileID="1/rogue"
local c=assert(S.SaveOutfit(inv,{changes={[5]=bonus},blocked={}},"other",123,true,"forest"))
first.slot=1
inv.worn[1]=first
function S.Originals()return {[1]={empty=true,slot=1}} end
local replacement=S.AutomaticPlan(inv)
assert(replacement.outfitKey==c and replacement.gain==43)
bonus.data.value=12
assert(S.AutomaticPlan(inv).outfitKey==a,"equal scores should keep the worn outfit")
bonus.data.value=5
assert(S.AutomaticPlan(inv).outfitKey==a,"a weaker alternative must not replace the current outfit")
assert(S.SavedPlan(inv,c).warnings[1],"manual downgrade should be confirmed")
-- Compare against the known speed of worn gear even if it is excluded as an
-- automatic candidate due to its non-stacking effect.
ctx.tags={mount=true}
first.data={tags={"mount"},kind="mount",manual=true,value=5}
better.data=nil
better.enhancement={tags={"mount"},kind="mount",value=2}
inv.bags={better}
assert(S.Plan(inv,"mount").count==0,"do not recommend 2% over equipped 5%")
local ride=assert(S.SaveOutfit(inv,{mount=true,changes={[1]=better},blocked={}},"ride",123,true,"mount"))
assert(not S.AutomaticPlan(inv) and S.SavedPlan(inv,ride).warnings[1])
better.enhancement.value=6
assert(S.Plan(inv,"mount").count==1 and S.AutomaticPlan(inv).outfitKey==ride)
print("scenarios_selection_spec: ok")
