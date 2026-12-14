-- No installed add-ons or network needed. Test with the actual All Set slots
-- and specialization keys, using small synthetic third-party data shapes.
local G = {Scenarios={}}
AllSetCore = G
assert(loadfile("Gear.lua"))("AllSet", G)
dofile("AllSet_Scenarios/RaidSources.lua")
dofile("AllSet_Scenarios/BiS.lua")
local S = G.Scenarios
local function read(load) return S.ReadBiS("ROGUE:assassination", "ROGUE", load) end
local battle, loads, lazy = false, {}, 0
function InCombatLockdown() return battle end
local types = {
    [101]="INVTYPE_CLOAK",[102]="INVTYPE_FINGER",[103]="INVTYPE_FINGER",
    [105]="INVTYPE_SHIELD",[108]="INVTYPE_CHEST",[109]="INVTYPE_WRIST",
    [501]="INVTYPE_HEAD",[502]="INVTYPE_LEGS",[507]="INVTYPE_HEAD",
}
C_Item = {GetItemInfoInstant=function(id) return id, nil, nil, types[id] end}
local data = {
    specs={{
        class="ROGUE", key="assassination-rogue", updated="fixture",
        slots={[11]={102,103},[12]={103,102},[15]={101},[16]={110}},
        preRaid={[10]={111}}, raid={[1]={501},[7]={502}}, trinkets={112},
    }},
    sources={[110]="Blacksmithing · Crafted",[111]="World drop"},
}
C_AddOns = {LoadAddOn=function(name)
    loads[#loads+1]=name
    if name=="NaowhForever_BiSData" then NaowhForever.BiSData=data; return true end
    return false, "MISSING"
end}
assert(not read() and not S.ItemSet(101))
assert(not next(S.JournalEffects()))
NaowhForever=setmetatable({BiS={}}, {__index=function()
    lazy=lazy+1
    error("unexpected implicit load")
end})
assert(not read() and lazy==0 and #loads==0)
battle=true
assert(not read(true) and #loads==0)
battle=false
assert(not S.ReadBiS("ROGUE:assassination", "MAGE", true))
assert(not S.ReadBiS("UNKNOWN", "ROGUE", true) and #loads==0)
local out=read(true)
assert(loads[1]=="NaowhForever_BiSData" and lazy==0)
assert(out.updated=="fixture" and out.count==8 and out.raidCount==0)
assert(out.items[103].rank==1 and out.items[103].slot==12)
assert(out.items[102].rank==1 and out.items[102].slot==11)
assert(out.items[110].source=="锻造 · 制造" and out.items[111].source=="世界掉落")
assert(out.items[112].slot==13 and out.items[112].simRank==1)
assert(read()==out)
local function raid(instance, closed, drops)
    return {raid=20, name="Hyjal Summit", instance=instance, closed=closed,
        wings={{bosses={{name="测试首领",loot=drops}}}}}
end
NaowhForever.Journal={
    Dungeons=function() return {
        raid(2981,false,{101,104,105,106,107,201}),
        raid(3052,true,{108}), {name="普通副本",wings={{bosses={{loot={109}}}}}},
    } end,
    NotYet={[106]=true},
    ItemStats={[104]={12,128,136},[106]={2,127},[107]={26,130},
        [701]={16,134,134},[702]={13,138,132,140},[703]={0,129},[704]={23,133,137}},
    ItemSets={{id=12,name="测试套装",items={104,105},bonuses={2,2001,3,2002}}},
}
NaowhForever.BiSSource=function(id)
    if id==111 then error("optional provider unavailable") end
    if id==110 then return "制图师" end
end
out=read()
assert(out.raidCount==4 and out.items[101].rank==1 and out.items[101].slot==15)
assert(out.items[101].source=="海加尔峰 · 测试首领" and out.items[110].source=="制图师")
assert(out.items[111].source=="世界掉落")
assert(out.items[104].slot==13 and not out.items[104].rank)
assert(out.items[105].slot==17 and out.items[107].slot==18)
assert(not out.items[106] and not out.items[108] and not out.items[109] and not out.items[201])
assert(S.ItemSet(104)==S.ItemSet(105) and S.ItemSet(104).bonuses[2]:find("2001"))
assert(NaowhForever.Journal.ItemSets[1].bonuses[1]==2)
S.Tags = {undead="亡灵",elemental="元素"}
local effects = S.JournalEffects()
assert(effects==S.JournalEffects() and effects[104].kind=="damage" and effects[104].manual)
assert(effects[104].slot==13 and #effects[104].tags==1 and effects[104].tags[1]=="undead")
assert(effects[104].effect:find("亡灵攻击强度") and effects[104].effect:find("亡灵法术伤害"))
assert(effects[104].source:find("测试首领") and not effects[104].value)
assert(effects[107].slot==18 and effects[107].kind=="attack" and effects[107].tags[1]=="giant")
assert(effects[701].slot==15 and #effects[701].tags==1 and effects[701].kind=="spell")
assert(not effects[106] and not effects[702] and not effects[703])
assert(effects[704].slot==17 and #effects[704].tags==2)

DF_NS={
    DungeonLoot={
        hyjal_summit={{"Boss","首领甲","","",{{101},{109},{201}}}},
        barrow_deeps={{"Boss","首领乙","","",{{108}}}},
        onyxias_lair={{"Boss","首领丙","","10184",{{301}}}},
    },
    RaidSetData={sets={
        {class="ROGUE",id=2099,name="甲",ids={501,502},bonuses={[2]="命中 +1%"}},
        {class="MAGE",id=2098,name="乙",ids={507},bonuses={[2]="测试"}},
    }},
    LootToken={tokens={[301]={501,507}}},
}
out=read()
assert(out.raidCount==7 and out.items[109].slot==9)
assert(out.items[501].token==301 and out.items[501].rank==1)
assert(out.items[501].source:find("黑石塔上层") and out.items[502].source:find("待确认"))
assert(not out.items[507] and not out.items[108] and not out.items[301])
assert(S.ItemSet(501).bonuses[2]=="命中 +1%")
ForeverDB={
    item={[1001]={[7]=16},[1002]={[7]=17},[1003]={[7]=0}},
    drop={[1001]={1,42,249790,0},[1002]={259867,0},[1003]={249790,0}},
    iset={[2099]={n="甲",items={501,502},bonus={{2,2001}}}},
}
out=read()
local _, times=out.items[501].source:gsub("Loren Ravenlock","")
assert(times==1 and out.items[1001].slot==15)
assert(not out.items[1002] and not out.items[1003])
NaowhForever,DF_NS=nil,nil
assert(not next(S.JournalEffects()))
out=read()
assert(out.name=="ForeverDB" and out.items[1002].slot==16 and out.count==4)
assert(S.ItemSet(501).bonuses[2]:find("2001") and not S.ItemSet(104))
ForeverDB=nil
assert(not read())

-- Manual sync can be the very first click. Do not require any window or
-- companion to have been opened already. Disabled and missing providers stay off.
local calls={}
C_AddOns={
    DoesAddOnExist=function(name) return name~="ForeverDB" end,
    GetAddOnEnableState=function(name) return name=="DungeonsForever" and 0 or 2 end,
    LoadAddOn=function(name)
        calls[name]=true
        if name=="NaowhForever_BiS" then NaowhForever={BiS={}} end
        if name=="NaowhForever_BiSData" then NaowhForever.BiSData=data end
        if name=="NaowhForever_DungeonJournal" then NaowhForever.Journal={Dungeons=function() error("no data") end} end
    end,
}
out=read(true)
assert(calls.NaowhForever_BiS and calls.NaowhForever_BiSData and calls.NaowhForever_DungeonJournal)
assert(not calls.ForeverDB and not calls.DungeonsForever and out.count==8)

-- Exercise every class including separate bear/cat and beast mastery aliases.
local mapping={feralcat="feral-dps",feralbear="feral-tank",beastmastery="beast-mastery"}
for i, spec in ipairs(G.GEAR_SPECS) do
    local key = (mapping[spec.spec] or spec.spec).."-"..spec.class:lower()
    NaowhForever={BiSData={specs={{class=spec.class,key=key,slots={[1]={i}}}}}}
    assert(S.ReadBiS(spec.key,spec.class).items[i].rank==1, spec.key)
end
print("scenarios_bis_spec OK")
