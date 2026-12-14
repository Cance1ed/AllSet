-- No optional database or client needed. Verify what reaches the guide and
-- that the original English names remain searchable.
local S = {}
AllSetCore = {Scenarios=S}
function GetLocale() return "zhCN" end
assert(loadfile("Gear.lua"))("AllSet",AllSetCore)
for _,file in ipairs({"Catalog","SourceNames","RaidSources","BiS","World"}) do
    dofile("AllSet_Scenarios/"..file..".lua")
end
local function localized(s)
    if s then assert(not s:find("%a%a"),s) end
end
for _,text in pairs(S.Tags) do localized(text) end
for id,row in pairs(S.Catalog) do
    localized(row.effect)
    localized(row.source)
end
assert(S.Tags.umbrinoth=="翁布里诺斯")
assert(S.Catalog[286014].effect:find(S.Tags.umbrinoth,1,true))
assert(S.Catalog[286014].effectEnglish:find("Umbrinoth",1,true))
assert(S.Catalog[19024].effect:find("大竞技场 和 巨槌竞技场",1,true))
local sources = {
    [270275]="Saving Sharpbeak · Quest (Alliance)",
    [19120]="Job Opening: Guard Captain of Revantusk Village · Quest (Horde)",
    [301]="Unknown Quest · Quest (Horde)",
    [302]="Unknown Source",
}
NaowhForever = {
    BiSData={sources=sources, specs={{class="ROGUE", key="assassination-rogue", trinkets={270275,19120,301,302}}}},
    BiSSpots={[270275]={x=43,y=71}},
}
local entries = S.ReadBiS("ROGUE:assassination","ROGUE").items
local function text(id)
    assert(entries[id].sourceEnglish==sources[id])
    return S.DisplaySource(id,entries[id],S.Catalog[id])
end
assert(text(270275)=="辛特兰 · 联盟任务 #2994「拯救沙普比克」 (43.0, 71.0)", text(270275))
assert(text(19120)=="辛特兰 · 部落任务 #7862「职位空缺：恶齿村卫兵队长」", text(19120))
assert(text(301)=="部落任务")
assert(text(302)=="来源待核实 · 物品 #302")
assert(S.LocalizeSource("海加尔峰 · The Wild King令牌",123)=="海加尔峰 · 荒野之王令牌")
assert(S.LocalizeSource("Krol'dok Brute · Krol'dok Stronghold",123)=="怪物 #258687 · 克罗多克要塞")
ForeverDB = {
    item={[300]={"Unverified",3,0,62,2,7,13,100,-1}},
    rew={[300]={2994}}, quest={[2994]={"Saving Sharpbeak"}},
    drop={[300]={101,10}}, npc={[101]={"Unverified"}},
    ieff={[300]={{17}}}, tspell={[17]={n="Mystery effect"}},
}
local world = S.WorldIndex(true)[300]
localized(world.effect)
localized(world.name)
localized(S.WorldSource(300))
assert(world.sourceEnglish=="Saving Sharpbeak" and world.questName=="拯救沙普比克")
assert(world.effectEnglish=="Mystery effect" and world.english=="Unverified")
assert(S.WorldSource(300):find("#101",1,true))
print("scenarios_sources_spec: ok")
