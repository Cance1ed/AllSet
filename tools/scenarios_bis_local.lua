-- Optional integration check: lua tools/scenarios_bis_local.lua ../../Interface/AddOns
-- Reads local data declarations in an isolated environment and prints counts
-- only. No network, UI code, saved variables or generated release assets.
local base = ... or (arg and arg[1])
if not base then
    print("scenarios_bis_local skipped (supply the AddOns path)")
    return
end
local G = {Scenarios={}}
AllSetCore = G
assert(loadfile("Gear.lua"))("AllSet", G)
dofile("AllSet_Scenarios/RaidSources.lua")
dofile("AllSet_Scenarios/Resistance.lua")
dofile("AllSet_Scenarios/BiS.lua")
local S = G.Scenarios
local instances, dlc, env = {}, {}, {ipairs=ipairs, pairs=pairs}
env._G = env
env.NaowhForever={Journal={
    Dungeons=function() return instances end,
    AddDungeon=function(_, d) instances[#instances+1]=d end,
}}
local function data(path, dest)
    local file = base.."/"..path..".lua"
    local chunk = assert(loadfile(file, "t", env))
    if setfenv then setfenv(chunk, env) end
    chunk("local-test", dest)
end
data("DungeonLootCoach/Data_Dungeons", dlc)
data("NaowhForever_BiSData/BiS")
for _, file in ipairs({"Dungeons/HyjalSummit","Dungeons/BarrowDeeps","Dungeons/OnyxiasLair",
    "ItemSets","ItemStats"}) do data("NaowhForever_DungeonJournal/Data/"..file) end
NaowhForever = env.NaowhForever
local function count(t)
    local n = 0
    for _ in pairs(t) do n=n+1 end
    return n
end

local covered, byInstance = {}, {}
local resistance=S.JournalResistances()
local schools={}
for id,item in pairs(resistance) do
    assert(item.slot and #item.tags>0 and not (NaowhForever.Journal.NotYet or {})[id])
    for _,tag in ipairs(item.tags) do schools[tag]=(schools[tag] or 0)+1 end
end
for _,tag in ipairs(S.ResistOrder) do assert(schools[tag],tag) end
print("Journal resistance items",count(resistance),"schools",count(schools))
for _, d in ipairs(instances) do
    local raw, equipped, rated = {}, {}, {}
    byInstance[d.instance]={raw=raw, equipped=equipped, rated=rated}
    local total, withLoot = 0,0
    for _, wing in ipairs(d.wings) do
        for _, boss in ipairs(wing.bosses) do
            total=total+1
            if boss.loot and #boss.loot>0 then withLoot=withLoot+1 end
            for _, id in ipairs(boss.loot or {}) do
                raw[id]=true
                if d.instance~=249 and dlc.ITEM_SOURCES[id] then covered[id]=true end
            end
        end
    end
    print(d.name,"bosses with loot/total",withLoot,total)
end
for key, spec in pairs(G.GEAR_SPEC_BY_KEY) do
    local result = S.ReadBiS(key, spec.class)
    assert(result and result.updated, key.." not mapped")
    for id, item in pairs(result.items) do
        assert(item.slot and item.slot~=4 and item.slot<=18, id)
        local d=byInstance[item.instance]
        if d then
            d.equipped[id]=true
            if item.rank then d.rated[id]=true end
        end
    end
end
print("All Set specs mapped", count(G.GEAR_SPEC_BY_KEY))
print("Journal gear with confirmed creature bonus types", count(S.JournalEffects()))
print("DLC dungeons", #dlc.DUNGEONS, "overlap with new raid IDs", count(covered))
for _, d in ipairs(instances) do
    local group=byInstance[d.instance]
    print(d.name,"unique drops / gear / ranked", count(group.raw),count(group.equipped),count(group.rated))
end

local function report()
    local result=S.ReadBiS("ROGUE:assassination", "ROGUE")
    print(result.name,"assassination candidates / raid related",result.count,result.raidCount)
end
report()
DF_NS={}
for _, file in ipairs({"DungeonLoot","RaidSets","LootToken"}) do
    data("DungeonsForever/Core/Data/Data_"..file, DF_NS)
end
assert(S.ItemSet(280877).bonuses[2], "missing T1 bonus")
report()
for i=1,6 do data("ForeverDB/ForeverDB"..(i>1 and "_"..i or "")) end
ForeverDB=env.ForeverDB
local indexed=0
for _,instance in ipairs({2981,3052}) do
    for id in pairs(byInstance[instance].raw) do
        if ForeverDB.drop[id] then indexed=indexed+1 end
    end
end
print("ForeverDB indexed new raid IDs",indexed)
report()
NaowhForever,DF_NS=nil,nil
report()
print("scenarios_bis_local OK")
