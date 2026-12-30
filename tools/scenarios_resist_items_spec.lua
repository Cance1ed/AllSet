-- Real inventory scanner + stat normalization. Fixtures distinguish copies
-- with the same item ID but different suffixes, enchants and available APIs.
local G={}
AllSetCore,AllSetDB=G,{}
function CreateFrame()return {RegisterEvent=function()end,SetScript=function()end}end
function UnitLevel()return 60 end
function UnitClass()return "牧师","PRIEST",5 end
function GetSpellHitModifier()return 0 end
function GetCombatRatingBonus()return 0 end
CR_HIT_SPELL=7
for _,file in ipairs({"Gear","Data_Prep","Scan"}) do assert(loadfile(file..".lua"))("AllSet",G) end
for _,file in ipairs({"Context","Catalog","RaidSources","Resistance","Inventory","Planner"}) do
    assert(loadfile("AllSet_Scenarios/"..file..".lua"))("AllSet_Scenarios",{})
end
local S=G.Scenarios
function S.ItemSet() end
function S.ReadBiS() return {items={}} end
local ctx={class="PRIEST",mode="spell",spec=G.GEAR_SPEC_BY_KEY["PRIEST:holy"],tags={},floor=0}
local function test(item,tag,want)
    local actual=S.ResistValue(item,tag)
    assert(actual==want,(item.link or "stat").." "..tag..": "..actual.." ~= "..want)
end
local sample={}
for _,s in ipairs({"+12 火焰抗性","火抗 +12","附魔：所有抗性 +5","获得所有魔法抗性+5",
    "使用：火焰抗性提高100点，持续10秒。","(2) 套装：+90 火焰抗性","装备：有一定几率使你的火焰抗性提高25点。",
    "Equip: Chance to gain +50 Fire Resistance for 5 sec."}) do S.ReadResistLine(sample,s) end
test(sample,"resFire",17)
test(sample,"resFrost",5)
sample.stats={FIRE_RESISTANCE=17}
test(sample,"resFire",17)
local other={}
S.ReadResistLine(other,"+8 All Resistances")
S.ReadResistLine(other,"|cff00ff00自然抗性 ＋7|r")
S.ReadResistLine(other,"附魔：火焰抗性提高15点")
S.ReadResistLine(other,"冰抗 +11")
S.ReadResistLine(other,"奥抗 +9")
S.ReadResistLine(other,"+13 Shadow Resistance")
for tag,n in pairs({resFire=23,resFrost=19,resNature=15,resArcane=17,resShadow=21}) do test(other,tag,n) end
test({stats=G.NormalizeStats({ITEM_MOD_ALL_RESISTANCES_SHORT=5})},"resShadow",5)
local split={}
S.ReadResistLine(split,{leftText="火焰抗性",rightText="＋12"})
S.ReadResistLine(split,{leftText="自然抗性：",rightText="+9"})
S.ReadResistLine(split,{leftText="装备：使你的暗影抗性提高8点。"})
S.ReadResistLine(split,{leftText="Chance on hit:",rightText="+80 Fire Resistance"})
S.ReadResistLine(split,{leftText="使用：",rightText="自然抗性+50"})
S.ReadResistLine(split,{leftText="装备：每次击中时",rightText="火焰抗性+100"})
test(split,"resFire",12)
test(split,"resNature",9)
test(split,"resShadow",8)
assert(S.CacheResistance(960001,{slot=1},{{rightText="+12 Fire Resistance"}}))
assert(not S.CacheResistance(960002,{slot=1},{{leftText="(2) 套装：",rightText="+50 火焰抗性"}}))

local rings={"item:960003:0:0:0:0:0:1182","item:960003:0:0:0:0:0:1183"}
local cloak="item:960004:1888"
local boots="item:960005:0"
local pending="item:960006:0"
local bag={rings[1],rings[2],boots,pending}
local warm=false
local inventory={[15]=cloak}
local loc={[960003]="FINGER",[960004]="CLOAK",[960005]="FEET",[960006]="HEAD"}
local function id(link)return tonumber(tostring(link):match("item:(%d+)")) or tonumber(link)end
function GetInventoryItemLink(_,slot)return inventory[slot]end
C_Container={
    GetContainerNumSlots=function(b)return b==0 and #bag or 0 end,
    GetContainerItemInfo=function(_,s)return {itemID=id(bag[s]),hyperlink=s~=3 and bag[s] or nil}end,
    GetContainerItemLink=function(_,s)return bag[s]end
}
ItemLocation={CreateFromBagAndSlot=function(_,_,s)return "bag"..s end,CreateFromEquipmentSlot=function(_,s)return "worn"..s end}
C_Item={
    GetItemInfoInstant=function(l)return id(l),nil,nil,"INVTYPE_"..loc[id(l)],1,4,1 end,
    GetItemInfo=function(l)if l~=pending or warm then return "物品",l,2,60,50,nil,nil,1,nil,1,nil,nil,nil,0 end end,
    GetItemGUID=function(location)return location end,
    GetItemStats=function(l)
        if l==pending and not warm then return end
        if l==rings[1] then return {RESISTANCE2_NAME=10,ITEM_MOD_FIRE_RESISTANCE_SHORT=10} end
        return {}
    end,
}
Enum={TooltipDataLineType={ItemEnchantmentTemporary=16,ItemEnchantmentPermanent=15,ItemSetBonus=21}}
local equal={enchant=2619}
S.ReadResistLine(equal,"+15 火焰抗性")
S.ReadResistLine(equal,{type=15,leftText="附魔：火焰抗性 +15"})
S.ReadResistLine(equal,{type=15,leftText="+15 火焰抗性"})
test(equal,"resFire",30)
equal.stats={FIRE_RESISTANCE=30}
test(equal,"resFire",30)
local function tip(...)return {lines={{leftText="物品"},...}}end
C_TooltipInfo={
    GetInventoryItem=function(_,slot)
        if slot==15 then return tip({leftText="布甲"},{type=16,leftText="+80 火焰抗性"},{type=21,leftText="+70 自然抗性"}) end
    end,
    GetBagItem=function(b,s)
        assert(b==0)
        if s==2 then return tip({leftText="布甲",rightText="|cff00ff00+17 火焰抗性|r"}) end
        if s==3 then error("item tooltip unavailable") end
        if s==4 and warm then return tip({leftText="使装备它的人物获得火焰抗性提高15点"}) end
    end,
    GetHyperlink=function(l)
        if l==boots then return tip({leftText="+7 所有抗性"},{leftText="+3 火抗",rightText="+3 火抗"}) end
        if l==rings[1] then return tip({leftText="火焰抗性 +10"}) end
    end,
}
local inv=S.Scan(ctx)
assert(inv.pendingResistanceIDs and inv.pendingResistanceIDs[960006])
assert(#inv.owned[960003]==2 and inv.bags[1].link~=inv.bags[2].link)
test(inv.bags[1],"resFire",10)
test(inv.bags[2],"resFire",17)
test(inv.bags[3],"resFire",10)
test(inv.worn[15],"resFire",5)
test(inv.worn[15],"resNature",5)
test({enchant=2619,stats={FIRE_RESISTANCE=15}},"resFire",15)
test({enchant=1505},"resFire",20)
test({enchant=2487},"resShadow",5)
test({enchant=2620},"resNature",15)
assert(not S.Eligible(inv.bags[4],1,ctx))
warm=true
inv=S.Scan(ctx)
assert(not inv.pendingResistanceIDs or not inv.pendingResistanceIDs[960006])
test(inv.bags[4],"resFire",15)
local plan=S.Plan(inv,"resFire")
assert(plan.beforeResist==5 and plan.afterResist==57 and plan.count==4)
assert(plan.changes[11].guid~=plan.changes[12].guid)
local instant=C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant=function(l) if l~=pending then return instant(l) end end
local cold=S.Scan(ctx)
assert(cold.pendingResistanceIDs and cold.pendingResistanceIDs[960006],"unresolved inventory type")
local background=S.Scan(ctx,false,{[960006]=true})
assert(not background.pendingResistanceIDs,"filtered scans cannot schedule a new inventory read")
print("PASS: resistance copies, API + enchant + tooltip de-duplication, cold cache, right-hand column and paired rings")
