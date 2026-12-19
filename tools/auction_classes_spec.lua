-- Standalone native scan, realistic item types and class restrictions.
-- The attribute values are fixtures; this verifies visibility, not DPS.
local G, frame, timers = {}, {}, {}
AllSetCore = G
local class, main, level = "MAGE", nil, 60
local function noop() end
function frame:RegisterEvent() end
function frame:SetScript(_,fn) self.event=fn end
function CreateFrame() return frame end
function UnitClass() return class,class end
function UnitLevel() return level end
function UnitName() return "Player" end
function GetNormalizedRealmName() return "Realm" end
function time() return 12345 end
function GetTime() return 10 end
function strtrim(s) return s:match("^%s*(.-)%s*$") end
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
local gear, ids = {}, {}
local function add(id,name,loc,sub,classes,weapon)
    gear[id]={name=name,loc=loc,sub=sub,classes=classes,class=weapon and 2 or 4}
    ids[#ids+1]=id
end
local sets={
    WARRIOR={273944,"荣耀腿铠",4,"战士"}, PALADIN={273908,"正义腿甲",4,"圣骑士"},
    HUNTER={273900,"荒野追猎者护腿",3,"猎人"}, ROGUE={273928,"阴森缝合裤子",2,"潜行者"},
    PRIEST={273920,"信念短裤",1,"牧师"}, MAGE={273904,"法力闪焰短裤",1,"法师"},
    WARLOCK={273940,"恶魔之心护腿",1,"术士"}, SHAMAN={273932,"唤灵者护腿",3,"萨满祭司"},
    DRUID={273884,"丛林守护者长裤",2,"德鲁伊"},
}
for _,v in pairs(sets) do add(v[1],v[2],"LEGS",v[3],v[4]) end
local relics={
    [23197]={"DRUID",8,"Idol of the Moon"},[279250]={"DRUID",8,"迅捷神像"},[279251]={"DRUID",8,"熊之双子神像"},
    [23199]={"SHAMAN",9,"风暴图腾"},[279249]={"SHAMAN",9,"紧迫图腾"},
    [23203]={"PALADIN",7,"Libram of Fervor"},[279247]={"PALADIN",7,"坚定圣契"},[279248]={"PALADIN",7,"灌注圣契"},
}
for id,v in pairs(relics) do add(id,v[3],"RELIC",v[2]) end
add(279270,"天地披风","CLOAK",1,"萨满祭司、德鲁伊")
add(279246,"圣光火炬","RANGEDRIGHT",19,nil,true)
add(284587,"削踝者","THROWN",16,nil,true)
add(286748,"刺皮弓","RANGED",2,nil,true)
add(279262,"常青之盾","SHIELD",6)
add(287016,"暗影先知宝珠","HOLDABLE",0)
add(7734,"六魔包","TRINKET",0)
add(13096,"圣者指环","FINGER",0)
add(287025,"女巫尖杖","2HWEAPON",10,nil,true)
add(287034,"林地征服者之刃","WEAPON",15,nil,true)
add(279261,"绿锤","WEAPON",4,nil,true)
local function itemID(x) return tonumber(x) or tonumber(x:match("item:(%d+)")) end
local function link(i) return "|Hitem:"..i.."|h["..gear[i].name.."]|h" end
function GetInventoryItemLink(_,slot) if slot==16 and main then return link(main) end end
C_Item={}
function C_Item.GetItemInfoInstant(x)
    local id=itemID(x)
    local d=gear[id]
    return id,nil,nil,"INVTYPE_"..d.loc,1,d.class,d.sub
end
function C_Item.GetItemInfo(x)
    local id=itemID(x)
    local d=gear[id]
    return d.name,link(id),4,65,60,nil,nil,1,"INVTYPE_"..d.loc,1,0,d.class,d.sub,2
end
function C_Item.GetItemStats(x)
    local id=itemID(x)
    if relics[id] or id==7734 then return {} end
    return {ITEM_MOD_INTELLECT_SHORT=12,ITEM_MOD_STRENGTH_SHORT=8,ITEM_MOD_AGILITY_SHORT=8}
end
C_TooltipInfo={GetHyperlink=function(x)
    local d=gear[itemID(x)]
    local t={{leftText=d.name}}
    if d.classes then t[2]={leftText="职业："..d.classes} end
    return {lines=t}
end}
C_AuctionHouse={ReplicateItems=noop, GetNumReplicateItems=function()return #ids end,
    GetReplicateItemLink=function(i)return link(ids[i+1])end,
    GetReplicateItemInfo=function(i)
        local id=ids[i+1]
        local cost=gear[id].loc=="WEAPON" and 500000 or 10000
        return gear[id].name,nil,1,nil,nil,60,"REQ_LEVEL_ABBR",nil,nil,cost,nil,nil,nil,"Seller","Seller-Realm",0,id
    end}
for _,file in ipairs({"Gear","Scan","AllSet_Gear/Ranking"}) do assert(loadfile(file..".lua"))("AllSet",G) end
G.Rank=G.RankGear
AllSetDB={onlyUpgrades=true,primaryArmorOnly=false,gearSpecKey="MAGE:fire"}
AllSetGlobalDB={items={}}
frame.event(frame,"REPLICATE_ITEM_LIST_UPDATE")
while #timers>0 do table.remove(timers,1)() end
local imported=0
for _ in pairs(AllSetGlobalDB.items) do imported=imported+1 end
assert(imported==#ids)
local function expect(id,slot)
    local found=G.GetFilteredCandidates(0,tostring(id))
    local ok=(not slot and #found==0) or (slot and #found==1 and found[1].slotIndex==slot)
    assert(ok,AllSetDB.gearSpecKey.." / "..id.." expected "..tostring(slot).." got "..#found)
    return found[1]
end
local counts={}
for _,spec in ipairs(G.GEAR_SPECS) do
    class,AllSetDB.gearSpecKey=spec.class,spec.key
    G.Rank(true)
    counts[class]=(counts[class] or 0)+1
    for key,v in pairs(sets) do expect(v[1],key==class and 9) end
    for id,v in pairs(relics) do
        local row=expect(id,class==v[1] and 17)
        if row then assert(row.unscored and not G.chosen[17]) end
    end
    expect(279270,(class=="DRUID" or class=="SHAMAN") and 4)
    expect(279246,(class=="PRIEST" or class=="MAGE" or class=="WARLOCK") and 17)
    local ranged=class=="HUNTER" or class=="WARRIOR" or class=="ROGUE"
    expect(286748,ranged and 17)
    expect(284587,ranged and 17)
    assert(expect(7734,13).unscored and not G.chosen[13] and not G.chosen[14])
    expect(13096,11)
    if spec.weaponMode=="healer" or spec.weaponMode=="caster" then expect(287016,16) end
    if spec.weaponMode=="melee_1h" or spec.key=="PALADIN:holy" or spec.key=="SHAMAN:elemental"
        or spec.key=="SHAMAN:restoration" then expect(279262,16) end
    AllSetDB.onlyUpgrades=false
    assert(#G.GetFilteredCandidates(13,"")==1)
    AllSetDB.onlyUpgrades=true
    assert(#G.GetFilteredCandidates(13,"")==0)
end
for key in pairs(sets) do assert(counts[key]==(key=="DRUID" and 4 or 3)) end
assert(#G.GEAR_SPECS==28)
print("PASS: native listings, 9 classes, 28 specs, class-only sets, all 8 listed relics, caster/ranged and paired slots")

-- A staff and no affordable one-handed weapon should not erase an off-hand listing.
main=287025
AllSetDB.maxItemGold=2
for _,spec in ipairs(G.GEAR_SPECS) do
    if (spec.weaponMode=="healer" or spec.weaponMode=="caster") and spec.class~="PALADIN" then
        class,AllSetDB.gearSpecKey=spec.class,spec.key
        G.Rank(true)
        local off=expect(287016,16)
        assert(off.needsMainHand and not G.chosen[16] and #G.GetFilteredCandidates(16,"")==0)
        AllSetDB.onlyUpgrades=false
        assert(#G.GetFilteredCandidates(16,"")>0)
        AllSetDB.onlyUpgrades=true
        AllSetDB.maxItemGold=0
        G.Rank(true)
        assert(not expect(287016,16).needsMainHand)
        AllSetDB.maxItemGold=2
    end
end
print("PASS: off-hand visibility under a weapon budget and restoration of compatible pairs")

-- With a two-hander equipped, a lone one-hand listing cannot fill both slots.
class,AllSetDB.gearSpecKey="WARRIOR","WARRIOR:fury"
local dagger
for _,it in pairs(AllSetGlobalDB.items) do if it.id==287034 then dagger=it end end
assert(dagger)
AllSetGlobalDB.items={[dagger.key]=dagger}
local function offHand()
    G.Rank(true)
    return assert(G.GetFilteredCandidates(16,"287034")[1])
end
AllSetDB.maxItemGold=55
assert(offHand().needsMainHand and expect(287034,15) and not G.chosen[16])
dagger.qty,dagger.second=2,560000
assert(offHand().needsMainHand)
dagger.second=540000
assert(not offHand().needsMainHand)
dagger.group="item:287034"
assert(offHand().needsMainHand)
print("PASS: dual-wield copy count, second price and equip uniqueness")
