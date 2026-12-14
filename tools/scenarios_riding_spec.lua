-- Test actual combinations, with separate item and enchant effects.
local G={inventorySlots={8,10,11,12,13,14,15,16},shortSlots={}}
AllSetCore,AllSetDB=G,{}
dofile("AllSet_Scenarios/Context.lua")
dofile("AllSet_Scenarios/Catalog.lua")
dofile("AllSet_Scenarios/Riding.lua")
local S=G.Scenarios
local function piece(id,ench)
    return {id=id,data=S.Catalog[id],enchant=ench,guid="g"..id,name="item"..id,indices={}}
end
local carrot,spurs,gloves=piece(11122),piece(80,464),piece(100,930)
local five,boots=piece(287010),piece(282631)
local worn={[8]=spurs,[10]=gloves,[13]=carrot}
local tags={mount=true}
local function speed(t) return S.RidingStats(t,tags).bonus end
assert(S.RidingStats,"a single riding model must serve predictions and loadout comparisons")
assert(speed(worn)==9)
assert(speed({[10]=five,[13]=carrot})==5)
assert(speed({[10]=five,[8]=spurs})==5)
assert(speed({[10]=five,[8]=spurs,[13]=carrot})==7)
assert(speed({[8]=boots,[10]=five})==5)
assert(speed({[10]=piece(287010,930)})==5)
assert(speed({[8]=spurs,[10]=piece(287010,930),[13]=carrot})==9)
assert(speed({[10]=piece(284266,930)})==2)
tags.winter=true
assert(speed({[8]=spurs,[10]=piece(284266,930),[13]=carrot})==15)
tags.winter=nil
worn[14]=piece(274648)
assert(speed(worn)==9)
tags.desert=true
assert(speed(worn)==16)
tags.desert=nil
tags.plague=true
worn[15]=piece(284100)
assert(speed(worn)==9)
worn[11]=piece(284102)
assert(speed(worn)==14)
worn[16]=piece(284101)
assert(speed(worn)==14)
print("PASS riding bonus, stacking and alternatives")

local known=true
function UnitClass()return "圣骑士","PALADIN" end
function IsPlayerSpell(id)return id==26022 and known end
local aura={spellId=1289654,expirationTime=3660}
C_UnitAuras={GetPlayerAuraBySpellID=function(id)if id==1289654 then return aura end end}
function GetTime()return 60 end
function GetUnitSpeed()return 15.75 end
function GetInventoryItemID(_,s)return worn[s] and worn[s].id end
function GetInventoryItemLink(_,s)if worn[s] then return "item:"..worn[s].id..":"..(worn[s].enchant or "")..":0" end end
assert(S.RideStatus,"inspect current buffs, speed and riding talents")
local live=S.RideStatus(tags)
assert(live.actual==225 and live.justice==15 and live.bonus==25 and live.remaining==3600)
assert(live.fast==225 and live.normal==185 and not live.mismatch)
aura=nil
known=false
live=S.RideStatus(tags)
assert(live.fast==214 and live.bonus==14 and not live.remaining and live.mismatch)
tags.plague=nil
tags.desert=true
known=true
assert(S.RideStatus(tags).fast==216)
function GetUnitSpeed()return 0 end
assert(not S.RideStatus(tags).mismatch)
function issecretvalue(v)return v==123456 end
function GetUnitSpeed()return 123456 end
assert(not S.RideStatus(tags).actual)
print("PASS live speed and Justice")

dofile("AllSet_Scenarios/Planner.lua")
function S.Eligible(it)return not it.locked end
function S.Score()return 0 end
local ctx={group=1,profileID="1/ROGUE:combat",profile={pins={}},tags={mount=true},class="ROGUE"}
local inv={ctx=ctx,worn={[10]=five},bags={carrot},byGuid={}}
carrot.indices={S.slotIndex[13],S.slotIndex[14]}
spurs.indices={S.slotIndex[8]}
gloves.indices={S.slotIndex[10]}
five.indices=gloves.indices
assert(S.Plan(inv,"mount").count==0,"a 3% trinket cannot beat a worn exclusive 5%")
inv.bags={carrot,spurs}
local p=S.Plan(inv,"mount")
assert(p.count==2 and p.gain==2 and p.rideAfter==7,"two stackable items can beat a 5% exclusive")
inv.bags={carrot,spurs,gloves}
assert(S.Plan(inv,"mount").rideAfter==9)
inv.worn,inv.bags={},{five}
assert(S.Plan(inv,"mount").rideAfter==5)
ctx.class="PALADIN"
assert(S.Plan(inv,"mount").count==0,"Justice must suppress a zero-gain change")
ctx.class="ROGUE"
print("PASS optimizer")

function S.Originals()return {}end
local base={items={[8]=spurs,[10]=gloves,[13]=carrot}}
local function regional(t,stored,...)
    ctx.tags=t
    inv.worn,inv.byGuid,inv.owned={},{},{}
    for _,it in pairs(stored.items) do inv.byGuid[it.guid]=it end
    for _,it in ipairs({...}) do
        inv.byGuid[it.guid]=it
        inv.owned[it.id]=inv.owned[it.id] or {}
        table.insert(inv.owned[it.id],it)
        local slot=it.data.slot
        it.indices={S.slotIndex[slot]}
        if slot==11 or slot==13 then it.indices[2]=S.slotIndex[slot+1] end
    end
    return S.RidingBinding(inv,stored)
end
local plain,enchanted=piece(284266),piece(284266,930)
enchanted.guid="winter+2"
local winter={mount=true,winter=true}
local best=regional(winter,base,plain,enchanted)
assert(best.bonus==15 and best.extra==1 and best.items[10].guid=="winter+2")
assert(base.items[10]==gloves)
enchanted.bindRisk=true
assert(regional(winter,base,plain,enchanted).bonus==13)
plain.locked=true
assert(regional(winter,base,plain,enchanted).bonus==9)
local cloak,ring,blade=piece(284100),piece(284102),piece(284101)
local plague={mount=true,plague=true}
assert(regional(plague,base,cloak).extra==0)
assert(regional(plague,base,ring,cloak,blade).extra==2)
assert(regional(plague,base,ring,cloak).bonus==14)
local limited={items={[8]=spurs,[10]=five,[13]=carrot}}
best=regional({mount=true},limited)
assert(best.bonus==7 and not best.items[10] and best.count==2)
ctx.class="PALADIN"
known=true
assert(regional(plague,base,ring,cloak).count==0)
local rose=piece(274648)
best=regional({mount=true,desert=true},base,rose)
assert(best.bonus==16 and best.items[14].id==274648 and best.items[13].id==11122)
S.DB().regionalRide=false
assert(regional({mount=true,desert=true},base,rose).count==0)
print("PASS regional choices")

-- A second copy of the same ring is not a second set piece.
assert(S.RidingStats({[11]=ring,[12]=piece(284102)},plague).bonus==0)
-- An enchanted seasonal replacement loses its regional bonus on exit.
-- Returning to the pinned pair must be possible even when the enchant ties.
local leave={rideBefore=2,rideAfter=2,changes={[10]={id=gloves.id,enchant=930,before=enchanted}},warnings={}}
function S.Originals()return {[10]={before={guid=enchanted.guid}}} end
S.CheckRidingBenefit(leave,{mount=true})
assert(not leave.warnings[1],"leaving Winterspring must put the base gloves back")
print("PASS regional rollback")

local rank=1
C_ClassTalents={GetActiveConfigID=function()return 17 end}
C_Traits={
    GetConfigInfo=function()return {treeIDs={10}} end,
    GetTreeNodes=function()return {321} end,
    GetNodeInfo=function()return {entryIDs={600},ranksPurchased=rank} end,
    GetEntryInfo=function()return {definitionID=901} end,
    GetDefinitionInfo=function()return {spellID=26022} end,
}
assert(S.RidingJustice("PALADIN")==8,"rank one must not be treated as max rank")
assert(regional({mount=true},base).bonus==9)
rank=2
assert(S.RidingJustice("PALADIN")==15)
rank=0
assert(S.RidingJustice("PALADIN")==0)
print("PASS Justice talent ranks")
