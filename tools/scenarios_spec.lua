local G = {}
assert(loadfile("Gear.lua"))("AllSet", G)
AllSetCore, AllSetDB = G, {}
function UnitClass() return "潜行者", "ROGUE" end
function UnitLevel() return 60 end
local mounted, instance, resting, outdoors, taxi = true, "none", false, true, false
function IsMounted() return mounted end
function IsInInstance() return instance~="none", instance end
function IsResting() return resting end
function IsOutdoors() return outdoors end
function UnitOnTaxi() return taxi end
function GetRealZoneText() return "塔纳利斯" end
function UnitCreatureType() return "亡灵", 6 end
function UnitCanAttack(_, u) return u == "target" end
function UnitName() return "训练假人" end
function G.DetectBestGearSpecKey() return "ROGUE:assassination" end
C_SpecializationInfo = {GetActiveSpecGroup=function() return 1 end}
dofile("AllSet_Scenarios/Context.lua")
local S = G.Scenarios
S.Zones, S.Bosses = {desert={"塔纳利斯"}}, {}
assert(S.Context().tags.mount and S.Context().tags.desert)
do
    local zones=S.Zones
    S.Zones={desert={"塔纳利斯"},other={"塔纳利斯"},indoor={"测试子区域"}}
    function GetSubZoneText()return "测试子区域" end
    local tags=S.Context().tags
    assert(tags.desert and tags.other and tags.indoor)
    GetSubZoneText=nil
    S.Zones=zones
    assert(not S.Context().tags.other)
end
resting, outdoors = true, false
assert(S.Context().tags.mount, "mounting in an indoor rest area must count")
resting = false
for _,kind in ipairs({"party","raid","pvp"}) do
    instance = kind
    local ctx = S.Context()
    assert(ctx.tags.mount and ctx.instance==kind, "riding allowed in "..kind)
end
instance, outdoors, taxi = "none", true, true
assert(not S.Context().tags.mount, "a taxi is not a personal mount")
taxi, mounted = false, false
assert(S.Context().tags.undead and not S.Context().tags.mount)
assert(not S.DB().auto)
local worn, bag = {[13]=9001,[14]=9002}, {11122}
local hit, sets, unbound = {[9001]=10}, {}, {}
local function link(id) return id and "item:"..id..":0" end
function GetInventoryItemLink(_,slot) return link(worn[slot]) end
C_Container = {
    GetContainerNumSlots=function(b) return b==0 and #bag or 0 end,
    GetContainerItemInfo=function(_,n) return {itemID=bag[n],hyperlink=link(bag[n])} end,
}
local function ID(l) return tonumber(l:match("item:(%d+)")) end
ItemLocation = {
    CreateFromEquipmentSlot=function(_,s) return worn[s] end,
    CreateFromBagAndSlot=function(_,b,n) return bag[n] end,
}
C_Item = {
    GetItemInfoInstant=function(l) return ID(l),nil,nil,"INVTYPE_TRINKET",1,4,0 end,
    GetItemInfo=function(l) return "饰品"..ID(l),l,3,60,40,nil,nil,1,"INVTYPE_TRINKET",1,nil,4,0,2,nil,nil end,
    GetItemGUID=function(loc) return "guid"..loc end,
    IsBound=function(loc) return not unbound[loc] end,
    GetItemStats=function(l) return {ITEM_MOD_HIT_RATING_SHORT=hit[ID(l)] or 0} end,
}
C_TooltipInfo={GetHyperlink=function(l) return {lines={{leftText="装备"},{leftText="装备效果"}}} end}
function G.NormalizeStats(raw) return {HIT_RATING=raw.ITEM_MOD_HIT_RATING_SHORT} end
function S.ItemSet(id) return sets[id] end
function S.ReadBiS() return {items={}} end
S.Catalog={[11122]={name="棍子上的胡萝卜",slot=13,tags={"mount"},kind="mount",value=3,source="任务 2770"}}
S.Tags={mount="骑速",desert="沙漠",undead="亡灵"}
dofile("AllSet_Scenarios/Inventory.lua")
mounted=true
local ctx=S.Context()
local inv=S.Scan(ctx)
assert(inv.worn[13].hit==10 and inv.bags[1].guid=="guid11122" and inv.bags[1].data.value==3)
function S.Originals() return {} end
function GetCombatRatingBonus() return 8 end
function GetCombatRating() return 80 end
function GetHitModifier() return 0 end
CR_HIT_MELEE=6
dofile("AllSet_Scenarios/Riding.lua")
dofile("AllSet_Scenarios/Planner.lua")
local plan = S.Plan(inv)
assert(plan.changes[14] and not plan.changes[13] and #plan.warnings == 0)
assert(plan.hitAfter == 8 and plan.changes[14].before.id==9002)
local set = {id=2099,name="幽缝护甲",bonuses={[2]="命中提高1%"}}
sets[9002],sets[9003],worn[12]=set,set,9003
inv=S.Scan(ctx)
plan=S.Plan(inv)
assert(next(plan.changes) and #plan.warnings==0, "mount speed ignores set and hit")
S.Catalog[11122]={name="亡灵特攻饰品",slot=13,tags={"undead"},kind="attack",value=100}
mounted=false
ctx=S.Context()
inv=S.Scan(ctx)
plan=S.Plan(inv)
assert(not next(plan.changes) and plan.risk)
local hitLoss=S.Plan(inv,"undead",{[13]="guid11122"})
assert(table.concat(hitLoss.warnings):find("命中") and hitLoss.hitAfter==7)
local alt=S.Plan(inv,"undead",{[14]="guid11122"})
assert(table.concat(alt.warnings):find("幽缝护甲") and alt.changes[14])
worn[12],sets[9002]=nil,nil
plan=S.Plan(S.Scan(ctx))
assert(plan.changes[14] and not plan.changes[13] and #plan.warnings==0)
local combat, scheduled, last, calls, originals=false,nil,nil,0,{}
function InCombatLockdown() return combat end
function S.Busy() return false end
function S.Originals() return originals end
function S.Execute(p) last=p; calls=calls+1; return true end
dofile("AllSet_Scenarios/Talents.lua")
dofile("AllSet_Scenarios/Outfits.lua")
S.DB().features={mount=true,special=true}
function G.RegisterModule() end
function G.IsModuleEnabled() return true end
function CreateFrame() return {RegisterEvent=function() end,UnregisterAllEvents=function() end,SetScript=function(self,_,fn) self.fire=fn end} end
C_Timer={After=function(_,fn) scheduled=fn end}
local function drain() local fn=scheduled; scheduled=nil; if fn then fn() end end
local report
DEFAULT_CHAT_FRAME={AddMessage=function(_,s) report=s end}
dofile("AllSet_Scenarios/Module.lua")
S.ApplyEnabled()
drain()
assert(calls==0,"manual mode")
S.DB().auto=true
S.Queue()
drain()
assert(calls==0,"recommendations alone cannot auto-equip")
local key=S.SaveOutfit(S.Scan(ctx),plan,"亡灵",112,nil,"undead")
drain()
assert(key and not S.Saved(key).enabled and #S.OutfitList()==0 and calls==0)
S.EditSaved(key,"亡灵",112,true)
combat=true
S.Queue()
drain()
assert(calls==0)
combat=false
S.Queue()
drain()
assert(calls==1 and last.changes[14],"safe on leaving combat")
S.Catalog[11122]={name="棍子上的胡萝卜",slot=13,tags={"mount"},kind="mount",value=3,source="任务 2770"}
mounted=true
local riding=S.Scan(S.Context())
assert(S.SaveOutfit(riding,S.Plan(riding),"骑速",112,true,"mount"))
S.Queue()
drain()
assert(calls==2 and last.mount)
mounted=false
originals[14]={guid="guid9002",id=9002,slot=14}
worn[14],bag[1]=11122,9002
S.Queue()
drain()
assert(calls==3 and last.restore and last.changes[14].id==9002,"restore after dismount")
dofile("AllSet_Scenarios/Guide.lua")
inv=S.Scan(S.Context())
inv.bis={items={[276010]={slot=5,rank=1,raid=true,source="深穴 · 首领A"}}}
local list=S.Guide(inv,nil,"深穴","raid")
assert(#list==1 and list[1].id==276010 and list[1].source:find("首领A"))
list=S.Guide(inv,"mount","胡萝卜","match")
assert(#list==1 and list[1].item.id==11122 and list[1].source:find("2770"))
assert(#S.Guide(inv,"undead","胡萝卜","match")==0)
assert(#S.Guide(inv,"undead","胡萝卜","all")==1)
local world={
  [13246]={id=13246,name="银色复仇者",slot=16,effect="银色复仇者",spell=17352},
  [13001]={id=13001,name="旧大陆任务装",slot=5,effect="物品特效",english="Quest Reward"},
}
function S.WorldIndex() return world end
function S.WorldSource(id) return id==13246 and "任务 #5265 银色黎明宝箱" or "世界掉落" end
inv.world=world
assert(#S.Guide(inv,nil,"","world")==2)
assert(#S.Guide(inv,nil,"  QuEst   13001 任务装 ","world")==1)
assert(#S.Guide(inv,nil,"reward 13246","world")==0)
S.ReleaseWorldRows()
local found=S.Guide(inv,nil,"银色复仇者","world")
assert(#found==1 and found[1].id==13246 and S.Source(found[1]):find("5265"))
assert(#S.Guide(inv,nil,"旧大陆","world")==1)
assert(#S.Guide(inv,nil,"旧大陆","raid")==0)
local extra=S.ReadConditional({
    {leftText="装备"}, {leftText="+12 Attack Power Vs Undead"},
    {leftText="+14 Attack Power"}, {leftText="Chance on hit: Attack Power against Undead +100 for 10 sec."},
})
assert(extra.value==12 and extra.tags[1]=="undead" and extra.base==14)
local zh=S.ReadConditional({{leftText="测试"},{leftText="装备：对亡灵的攻击强度提高12点。"},
    {leftText="击中时可能：对亡灵的攻击强度提高100点，持续10秒。"}})
assert(zh.value==12 and zh.kind=="attack")
assert(not S.ReadConditional({{leftText="装备"},{leftText="(4) 套装：对亡灵攻击强度提高24点。"}}))
-- A non-special raid item can cover a hit loss, making the pair safe.
worn,bag,originals={[13]=9001,[14]=9002,[12]=9003,[11]=9050},{11122,9060},{}
sets[9002],sets[9003]=set,set
hit[9060]=10
S.Catalog[11122]={name="亡灵特攻饰品",slot=13,tags={"undead"},kind="attack",value=100}
inv=S.Scan(ctx)
local support=inv.byGuid.guid9060
support.indices,support.loc,support.bis={11,12},"FINGER",{rank=2,raid=true}
plan=S.Plan(inv)
assert(plan.changes[13] and plan.changes[11] and plan.hitAfter==8 and not plan.changes[14])
assert(#plan.warnings==0 and not plan.blocked[1])
dofile("AllSet_Scenarios/Catalog.lua")
local real=S.Catalog[13246]
assert(real.value==12 and real.source:find("5265") and real.tags[1]=="undead")
local realCtx=S.Context()
C_Item.GetItemInfoInstant=function(id)
    if id==13017 then return id,nil,nil,"INVTYPE_2HWEAPON",nil,2,1 end
    if id==13246 then return id,nil,nil,"INVTYPE_WEAPON",nil,2,7 end
    if type(id)=="number" then return id end
    return ID(id),nil,nil,"INVTYPE_TRINKET",1,4,0
end
local gear={ctx=realCtx,byGuid={},owned={},bags={},worn={}}
-- Forest quest trinkets are not undead bonuses. The two Dawn items are
-- alternative rewards, even when the client has no uniqueness metadata.
do
    for _,id in ipairs({19120,270275}) do
        assert(#S.Guide(gear,"forest",tostring(id),"match")==1)
        assert(#S.Guide(gear,"undead",tostring(id),"match")==0)
    end
    local savedWorn,savedBag=worn,bag
    worn,bag={},{13209}
    local seal=S.Scan(realCtx)
    local rune=S.Guide(seal,"undead","19812","match")[1]
    assert(rune and rune.status=="互斥" and rune.note:find("黎明之印"),"already chose Seal of the Dawn")
    assert(#S.Guide(seal,"undead","19812","missing")==0)
    assert(S.Guide(seal,"undead","13209","match")[1].status=="在背包")
    worn,bag={[14]=19812},{}
    local equipped=S.Scan(realCtx)
    assert(S.Guide(equipped,"undead","13209","match")[1].status=="互斥")
    assert(#S.Guide(equipped,"undead","13209","goal")==0)
    for _,id in ipairs({13209,19812}) do
        local row=S.Guide(gear,"undead",tostring(id),"match")[1]
        assert(row.status=="二选一" and row.note:find("只能装备一件"))
    end
    bag={13209}
    local both=S.Scan(realCtx)
    local conflict=S.Plan(both,"undead",{[13]="guid13209"})
    assert(conflict.blocked[1] and conflict.blocked[1]:find("黎明饰品"),"do not equip both Dawn rewards")
    assert(not S.SaveOutfit(both,conflict,"重复饰品",123,true,"undead"))
    local replace=S.Plan(both,"undead",{[14]="guid13209"})
    assert(not replace.blocked[1] and replace.changes[14].id==13209,"replacing a Dawn trinket is valid")
    assert(S.SlotCoverage(both).undead.slots[13].have==1)
    local presets=S.DB().outfits
    S.DB().outfits={legacy={kind="special",tag="undead",enabled=true,label="旧亡灵套",
        items={[13]={id=13209,guid="guid13209"},[14]={id=19812,guid="guid19812"}}}}
    local auto,reason=S.AutomaticPlan(both)
    assert(not auto and reason:find("黎明饰品"),"skip a conflicting saved outfit in automatic mode")
    assert(S.SavedPlan(both,"legacy",true).blocked[1]:find("黎明饰品"))
    S.DB().outfits=presets
    local quests=C_QuestLog
    C_QuestLog={IsQuestFlaggedCompleted=function(id) return id==5213 end}
    local banked=S.Guide(gear,"undead","13209","match")[1]
    assert(banked.status=="任务已交" and banked.unavailable and banked.note:find("银行"))
    assert(#S.Guide(gear,"undead","13209","goal")==0)
    assert(S.Guide(seal,"undead","13209","match")[1].status=="在背包")
    C_QuestLog=quests
    worn,bag=savedWorn,savedBag
end
local wishlist=S.Guide(gear,"mount","","goal")
local wanted={}
for _,r in ipairs(wishlist) do wanted[r.id]=true end
assert(wanted[11122] and wanted[274648] and wanted[7969] and wanted[273543] and not wanted[284266])
realCtx.tags.desert=nil
wishlist=S.Guide(gear,"mount","","goal")
for _,r in ipairs(wishlist) do assert(r.id~=274648 and r.id~=284266) end
local undead=S.Guide(gear,"undead","银色复仇者","goal")
assert(#S.Guide(gear,"undead","黎明符文","goal")==0)
local foundSword=false
for _,r in ipairs(undead) do if r.id==13246 then foundSword=true end; assert(r.id~=19812) end
assert(foundSword,"a physical class should see the Argent Avenger as an undead option")
local scans,total=0,0
function C_Item.IsItemDataCachedByID(id) return id==13001 end
function C_TooltipInfo.GetItemByID(id)
    assert(id==13001)
    scans=scans+1
    return {lines={{leftText="未知任务奖励"},{leftText="+18 Attack Power Vs Undead"}}}
end
S.InspectWorld(world,function(count) total=count end)
drain()
assert(scans==1 and total==1 and S.discovered[13001].value==18)
