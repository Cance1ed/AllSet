-- Exercise leveling selection through the actual player reminder bar.
local G,B={UI={}},{}
AllSetDB={buffManagerEnabled=true,buffManager={bar=true,levelOptions={always=false},levelProfile={}},levelAlchemyPicks={["DRUID:balance/caster_dps"]={[12]=250342}}}
AllSetGlobalDB={}
local level,class,spec,profile=46,"DRUID","DRUID:balance","caster_dps"
local now=100
local inventory={[13447]=20,[250342]=2}
function UnitClass() return class,class end
function UnitLevel() return level end
function IsInInstance() return false,"none" end
function InCombatLockdown() return false end
function UnitIsDeadOrGhost() return false end
function GetTime() return now end
function GetInventoryItemID() end
C_Item={GetItemCount=function(id) return inventory[id] or 0 end,GetItemInfoInstant=function(id) return id,nil,nil,nil,id+10 end}
for _,f in ipairs({"Modules","Gear","Data_Prep","Prep","SupplyPlan","AllSet_Supplies/LevelingAlchemy","AllSet_Supplies/Ranking"}) do assert(loadfile(f..".lua"))("AllSet",G) end
for _,f in ipairs({"Catalog","Tracker","Display"}) do assert(loadfile("AllSet_Buffs/"..f..".lua"))("AllSet_Buffs",B) end
G.DetectBestGearSpecKey=function()return spec end
G.DetectBestProfileKey=function()return profile end
G.DetectPrepSpecKey=function()return spec end
G.RaidWeaponHands=function()return "blunt" end
local function visible(auras)
    local plan,choices=B.Plan()
    return B.Visible(B.Evaluate(plan,auras or {},{},now),false,false),choices
end
local function item(rows,id)
    for _,r in ipairs(rows) do if r.item==id then return r end end
end

-- Level mode checks flasks in actual bags without importing the selected
-- shopping spec, adding anything to the cart, or requesting the raid pack.
do
    local saved=inventory
    inventory={[13512]=5,[13511]=4,[13510]=1,[12820]=2,[13447]=14,[250342]=19}
    level=57
    B.DB().mode="level"
    AllSetDB.prepSpecKey="DRUID:restoration"
    local shown=visible()
    local flask=assert(item(shown,13512),"show carried Supreme Power for a leveling balance druid")
    assert(flask.key=="flask" and flask.count==5 and flask.state=="missing")
    assert(not item(shown,13511) and not item(shown,13510) and not item(shown,12820))
    assert(not item(visible({[17628]=now+121}),13512))
    assert(item(visible({[17628]=now+120}),13512).state=="soon")
    assert(not item(visible({[17626]=now+900}),13512),"another active flask covers the category")
    B.SetChoice("flask",13511)
    assert(item(visible(),13511).manual and not item(visible(),13512))
    B.SetChoice("flask",false)
    assert(not item(visible(),13512),"explicit opt-out")
    B.SetChoice("flask",nil)
    level=49
    assert(not item(visible(),13512))
    level=50
    assert(item(visible(),13512))
    spec,profile="DRUID:restoration","healer"
    assert(item(visible(),13511) and not item(visible(),13512))
    spec,profile="DRUID:balance","caster_dps"
    inventory={[274276]=1}
    B.SetChoice("flask",274276)
    level=54
    assert(not item(visible(),274276))
    level=55
    assert(item(visible(),274276))
    B.SetChoice("flask",nil)
    inventory={[13512]=5}
    C_Container={GetContainerNumSlots=function()return 0 end,GetContainerItemID=function() end}
    assert(not item(visible(),13512),"bank-only flasks never become actions")
    C_Container=nil
    assert(not next(AllSetDB.cart or {}) and not next(AllSetDB.prepRaidChecked or {}))
    AllSetDB.prepSpecKey=nil
    B.DB().mode=nil
    inventory,level=saved,46
end

local rows=visible({[1250971]=now+900})
local sages=assert(item(rows,13447),"balance druid carrying Elixir of the Sages should be reminded")
assert(sages.count==20 and sages.state=="missing" and sages.key=="int" and #rows==1)
local attrs={}
assert(B.Bind({SetAttribute=function(_,k,v)attrs[k]=v end},sages))
assert(attrs.unit=="player" and attrs.item1=="item:13447")
assert(not item(visible({[17535]=now+3600}),13447),"already applied")
assert(item(visible({[17535]=now+120}),13447).state=="soon","two-minute threshold")
assert(item(visible({[1250941]=now+600}),13447),"same name, different effect")
level=37
assert(not item(visible(),13447))
level=38
assert(item(visible(),13447))
B.SetChoice("int",false)
assert(not item(visible(),13447))
B.SetChoice("int",nil)
level=46
inventory[13447]=nil
assert(not item(visible(),13447))
print("PASS: leveling inventory reminders for Elixir of the Sages")

-- A caster carrying physical consumables and instant potions does not need
-- an attack-power reminder or permanent potion buttons.
do
    local old=inventory
    level=54
    inventory={[12820]=4,[246948]=1,[13447]=19,[250342]=20,[13446]=1,[13444]=3}
    for _,p in ipairs({"caster_dps","healer"}) do
        profile=p
        spec=p=="caster_dps" and "DRUID:balance" or "DRUID:restoration"
        local shown,options=visible({[1250971]=now+1700})
        assert(not item(shown,12820) and not item(shown,246948),"do not suggest Winterfall Firewater for "..profile)
        assert(not item(options,13446).enabled and not item(options,13444).enabled,"carried potions are not automatic shortcuts")
        assert(item(shown,13447) and not item(shown,250342))
    end
    level,profile,spec,inventory=46,"caster_dps","DRUID:balance",old
end

-- Other situational, dual-effect elixirs use the same inventory-only rule.
level=55
for _,case in ipairs({
    {"DRUID","DRUID:balance","caster_dps",13447,17535,250346},
    {"DRUID","DRUID:balance","caster_dps",250336,1250932,3382},
    {"ROGUE","ROGUE:combat","agi_dw",250350,1250985,2457},
    {"HUNTER","HUNTER:marksmanship","ranged_agi",250328,1250918,250354},
}) do
    class,spec,profile=unpack(case)
    local id,spell,weak=case[4],case[5],case[6]
    inventory={[id]=1,[weak]=2}
    local displayed=visible()
    assert(item(displayed,id) and not item(displayed,weak),"one reminder for both effects: "..id)
    assert(not item(visible({[spell]=now+3600}),id))
    local alternatives=G.SuggestLevelingSupplies(level)
    for _,e in ipairs(alternatives) do assert(e.item.id~=id,"don't add optional items to shopping") end
end
class,spec,profile="DRUID","DRUID:balance","caster_dps"
inventory={[250354]=1,[13447]=20,[9179]=1}
assert(item(visible(),9179) and not item(visible(),13447),"prefer a stronger intellect elixir")
inventory[9179]=nil
assert(item(visible(),13447),"prefer the stronger carried option")
AllSetDB.levelAlchemyPicks["DRUID:balance/caster_dps"][10]=250354
assert(item(visible(),250354) and not item(visible(),13447),"respect a saved leveling choice")
AllSetDB.levelAlchemyPicks["DRUID:balance/caster_dps"][10]=nil
class,spec,profile="ROGUE","ROGUE:combat","agi_dw"
assert(not item(visible(),13447),"no intellect reminder on a rogue")
print("PASS: carried dual-effect elixirs, priorities and shopping isolation")

-- Scrolls picked up while leveling are usable even when no raid pack
-- asks for rank IV. Count a scroll only if the character can use it.
class,spec,profile="DRUID","DRUID:balance","caster_dps"
level=46
inventory={[4419]=3,[10308]=1,[2290]=5,[4425]=2,[209848]=1}
local sc=visible()
assert(#sc==1 and item(sc,4419) and sc[1].count==3 and B.Name(sc[1])=="智力卷轴 III")
assert(not item(visible({[8098]=now+600}),4419))
assert(item(visible({[8098]=now+120}),4419).state=="soon")
assert(not item(visible({[10157]=now+600}),4419),"already has Arcane Intellect")
B.Bind({SetAttribute=function(_,k,v)attrs[k]=v end},sc[1])
assert(attrs.unit=="player" and attrs.item1=="item:4419")
inventory[13447]=20
inventory[4424]=1
assert(item(visible(),13447) and not item(visible(),4419) and not item(visible(),4424))
inventory={[4422]=3,[13447]=20}
assert(item(visible(),13447) and item(visible(),4422),"a distinct scroll should show alongside the elixir")
assert(not item(visible({[21564]=now+1200}),4422))
B.SetChoice("scroll3",false)
assert(not item(visible(),4422))
B.SetChoice("scroll3",nil)
B.DB().mode="raid"
G.prepActivePack={key="custom",itemSet={}}
assert(not item(visible(),4422) and not item(visible(),13447),"raid packs are unchanged")
B.DB().mode=nil
print("PASS: usable scroll ranks, compatible stats and manual opt-out")

-- Exercise each of the six scroll families through real bag slots.
local ranks={
    {"WARRIOR","WARRIOR:protection","tank_plate", {3013,1,8091},{1478,15,8094},{4421,30,8095},{10305,45,12175}},
    {"DRUID","DRUID:balance","caster_dps", {1181,1,8112},{1712,15,8113},{4424,30,8114},{10306,45,12177}},
    {"MAGE","MAGE:fire","caster_dps", {1180,5,8099},{1711,20,8100},{4422,35,8101},{10307,50,12178}},
    {"DRUID","DRUID:balance","caster_dps", {955,5,8096},{2290,20,8097},{4419,35,8098},{10308,50,12176}},
    {"ROGUE","ROGUE:combat","agi_dw", {3012,10,8115},{1477,25,8116},{4425,40,8117},{10309,55,12174}},
    {"WARRIOR","WARRIOR:arms","str_2h", {954,10,8118},{2289,25,8119},{4426,40,8120},{10310,55,12179}},
}
local slot
C_Container={
    GetContainerNumSlots=function(bag) return bag==0 and 1 or 0 end,
    GetContainerItemID=function() return slot end,
}
for _,family in ipairs(ranks) do
    class,spec,profile=unpack(family)
    for i=4,7 do
        local id,minimum,aura=unpack(family[i])
        slot,inventory=id,{[id]=2}
        if minimum>1 then
            level=minimum-1
            assert(not item(visible(),id),"under level: "..id)
        end
        level=minimum
        local r=assert(item(visible(),id),"eligible: "..id)
        assert(r.count==2 and r.state=="missing")
        assert(not item(visible({[aura]=now+1800}),id))
        assert(item(visible({[aura]=now+120}),id).state=="soon")
    end
end
print("PASS: 24 scrolls respect levels, stock and expiry")

-- A consumed last dose is no longer in the plan, but its effects still
-- cover scrolls for both stats.
level=46
slot,inventory=4422,{[4422]=1}
assert(not item(visible({[17537]=now+900}),4422),"remaining Brute Force covers stamina")
class,spec,profile="DRUID","DRUID:balance","caster_dps"
for _,id in ipairs({4419,4424}) do
    slot,inventory=id,{[id]=2}
    assert(not item(visible({[17535]=now+900}),id),"remaining Sages covers both stats")
end
