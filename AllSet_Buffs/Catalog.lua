local _, B = ...
local G = AllSetCore
G.Buffs = B

-- Each row describes one reminder. IDs in the same row are substitutes,
-- not separate shopping requests. Applied aura IDs can differ from use spells.
B.groups, B.byKey, B.items = {}, {}, {}
-- The use spell unrolls the bag. The separate Well-Rested aura carries XP stacks.
B.sleepingBag={key="sleepingBag",label="舒适的睡袋",category="消耗品",id=211527,
    auras={429959},tracking={1331671,429960},unroll=429961,noCombatAction=true}
-- The CN toy fills the rested XP pool. Boosted Rest is a lockout, not an
-- XP multiplier or an indication that the character still has rested XP.
B.tent={key="tent",label="帐篷",name="资深冒险者的探险帐篷",category="消耗品",
    id=288185,icon=4624631,spell=1325145,lockout=1229451,nearby=1283391,
    resting={1229739,1289723},noCombatAction=true}
local function register(g)
    if g.slot then g.warnKind="weapon"
    elseif g.category=="消耗品" and not g.class then
        if g.key=="food" or g.key=="drink" then g.warnKind="food"
        elseif g.key=="flask" then g.warnKind="flask"
        elseif g.key:match("^scroll%d+$") then g.warnKind="scroll"
        else g.warnKind="elixir" end
    end
    B.groups[#B.groups+1] = g
    B.byKey[g.key] = g
    for _,id in ipairs(g.items or {}) do B.items[id] = g end
end

local function buff(key, label, items, auras, category)
    register{key=key, label=label, items=items, auras=auras, category=category or "消耗品"}
end

-- Forever 1.60.1. A food cast is not Well Fed until the eating period finishes.
buff("food","饱食",{250068,250081,21023,286152,250071,250070,20452,250069,250072,13933,13935,249870,
    13934,13928,13932,13931,249876,250067,250075,250066,18254,267341},
    {18125}) -- Instant Blessed Sunfruit. Timed effects are added below.
-- Compare effects, not item names. Two items can grant the same aura.
B.flaskAuras={[13510]=17626,[13511]=17627,[13512]=17628,[13513]=17629,
    [274273]=1293740,[274274]=1293741,[274275]=1293742,[274276]=1293743}
local flasks,flaskEffects={13510,13511,13512,13513,274273,274274,274275,274276},{}
for _,item in ipairs(flasks) do flaskEffects[#flaskEffects+1]=B.flaskAuras[item] end
buff("flask","合剂",flasks,flaskEffects)
buff("drink","酒类",{21151,18284,18269,21114,227286,287972,17048,20709},{25804,22790,22789,25722,20875,25037,460332})
buff("agi","敏捷",{13452,9187,250328},{17538,11334,1250918,1250985})
buff("str","力量",{250351,9206,13453,250350,12451},{1250986,11405,17537,1250985,16323})
buff("ap","攻强",{12820,246948,12460},{17038,16329})
buff("melee","物伤",{247755,5206},{1245249,5665})
buff("power","法伤",{13454,9155,250342,217398,247754},{17539,11390,1250971,439959,1245244})
buff("shadow","暗伤",{9264},{11474})
buff("holy","神伤",{21546},{1310077})
buff("fire","火伤",{6373},{7844})
buff("frost","冰伤",{17708},{21920})
buff("nature","自然",{250343},{1250972})
buff("heal","治疗",{250333},{1250926})
buff("mp5","回蓝",{250341,20007,250340,250339,250336},{1250948,24363,1250944,1250942,1250932})
buff("int","智力",{250337,9179,250354,250353,13447},{1250940,11396,1250989,1250988,17535,1250918})
buff("spirit","精神",{250338,250348,250347},{1250941,1250981,1250979,17535})
buff("health","生命",{250329,250335,250334,3825,2458},{1250920,1250931,1250928,3593,2378})
buff("armor","护甲",{13445},{11348,1250920})
buff("hp5","回血",{20004,3826},{24361,3223,1250932})
buff("arthas","阿尔萨斯",{9088},{11371})
buff("zone","诅咒之地",{8410,8411,8412,8423,8424,20079,20081,20080},{10667,10668,10669,10692,10693,24382,24383,24417})
buff("chili","红椒",{12217},{15852})
buff("ember","火抗",{12455},{16326})
buff("chill","冰抗",{12457},{16325})
buff("familiar","魔宠",{277493,277483,275069},{1302303,1302285,1296202})
B.byKey.familiar.class,B.byKey.familiar.warnKind="MAGE",nil
-- Forever scroll ranks, highest first: item, required level, aura, bonus.
-- Keep the existing keys and the original rank IV raid list.
local scrolls={
    {"armor","保护","护甲", {10305,45,12175,240},{4421,30,8095,180},{1478,15,8094,120},{3013,1,8091,60}},
    {"spirit","精神","精神",{10306,45,12177,15},{4424,30,8114,11},{1712,15,8113,7},{1181,1,8112,3}},
    {"sta","耐力","耐力",  {10307,50,12178,16},{4422,35,8101,12},{1711,20,8100,8},{1180,5,8099,4}},
    {"int","智力","智力",  {10308,50,12176,16},{4419,35,8098,12},{2290,20,8097,8},{955,5,8096,4}},
    {"agi","敏捷","敏捷",  {10309,55,12174,17},{4425,40,8117,13},{1477,25,8116,9},{3012,10,8115,5}},
    {"str","力量","力量",  {10310,55,12179,17},{4426,40,8120,13},{2289,25,8119,9},{954,10,8118,5}},
}
B.levelScrollDefs,B.scrollLevels={},{}
local suffix={" III"," II",""}
for i,series in ipairs(scrolls) do
    local name=series[2].."卷轴"
    buff("scroll"..i,name,{series[4][1]},{series[4][3]})
    B.scrollLevels[series[4][1]]=series[4][2]
    for j=5,7 do
        local id,level,_,amount=unpack(series[j])
        B.levelScrollDefs[id]={id=id,name=name..suffix[j-4],estLv=level,
            desc=series[3].." +"..amount.."，持续30分钟",cat="other"}
    end
end

-- The item, the spell on the player and the numerical bonus are different
-- identifiers. Compare only the stats useful to this spec, never localized names.
local sources={}
B.bonuses={}
local function stat(key,rows)
    local values=sources[key] or {}
    sources[key]=values
    for _,r in ipairs(rows) do
        local item,aura,value=unpack(r)
        values[aura]=value
        if item~=0 then
            local bonuses=B.bonuses[item] or {}
            B.bonuses[item]=bonuses
            bonuses[key]=value
        end
    end
end
for _,series in ipairs(scrolls) do
    for j=4,7 do
        local id,_,aura,amount=unpack(series[j])
        stat(series[1],{{id,aura,amount}})
    end
end
stat("int",{{3383,3166,3},{250353,1250988,6},{250354,1250989,10},{13447,17535,18},{9179,11396,25},
    {250328,1250918,25},{250337,1250940,25},{0,1459,2},{0,1460,7},{0,1461,15},{0,10156,22},{0,10157,31},{0,23028,31},{0,1229513,31}})
stat("spirit",{{250344,1250974,3},{250345,1250976,6},{250346,1250978,10},{13447,17535,18},
    {250347,1250979,18},{250338,1250941,25},{250348,1250981,25},
    {0,14752,17},{0,14818,23},{0,14819,33},{0,27841,40},{0,27681,40},{0,1229718,40}})
stat("agi",{{2457,2374,4},{3390,3160,8},{8949,11328,15},{9187,11334,25},{13452,17538,25},{250328,1250918,25},{250350,1250985,18}})
stat("str",{{2454,2367,4},{3391,3164,8},{6662,8212,8},{250349,1250984,10},{13453,17537,18},
    {250350,1250985,18},{9206,11405,25},{250351,1250986,25},{12451,16323,30}})
stat("sta",{{13453,17537,18},{0,1243,4},{0,1244,10},{0,1245,26},{0,2791,42},{0,10937,56},
    {0,10938,70},{0,21562,56},{0,21564,70},{0,1230124,70}})
stat("armor",{{5997,673,50},{3389,3220,150},{8951,11349,250},{13445,11348,450},{250329,1250920,500}})
stat("power",{{247754,1245244,5},{250342,1250971,15},{217398,439959,14},{9155,11390,20},{13454,17539,35}})
stat("crit",{{13452,17538,2},{250351,1250986,2},{250337,1250940,2},{250338,1250941,2},{250348,1250981,2}})
local matching={}
function B.AtLeast(key,value)
    local index=matching[key] or {}
    matching[key]=index
    if not index[value] then
        local ids={}
        for aura,bonus in pairs(sources[key]) do
            if bonus>=value then ids[#ids+1]=aura end
        end
        table.sort(ids)
        index[value]=ids
    end
    return index[value]
end

-- An item/slot can be tracked without a local recipe or auction quote.
B.manualOnly = {[12217]=true, [3824]=true, [3829]=true}

-- A weapon oil and a class imbue/poison have independent enchant records.
local coatings={18262,12404,12643,20750,20747,20746,20749,20748,3824,3829,23122,23123,287978,287979,287980}
B.extraDefs,B.itemFamily={},{}
B.variants={[2862]=287978,[20746]=287979,[18262]=287980}
B.extraDefs[287978]={id=287978,name="劣质磨刀石",cat="stone",tag="sharp",estLv=1}
B.extraDefs[287979]={id=287979,name="次级巫师之油",cat="oil",tag="wiz_oil",estLv=1}
B.extraDefs[287980]={id=287980,name="元素磨刀石",cat="stone",tag="any",estLv=1}
local oils={2623,2624,2625,2626,2627,2628,2629,25,26,1643,1703,2506,13,14,19,20,21,40,483,484,2684,2685}
-- Reminder-only alternatives never become new shopping list entries.
local function family(label,kind,ids,levels)
    local suffix={""," II"," III"," IV"," V"," VI"}
    for j,id in ipairs(ids) do
        B.extraDefs[id]={id=id,name=type(label)=="table" and label[j] or label..suffix[#ids-j+1],
            estLv=levels[j],cat="other"}
        B.itemFamily[id]=kind
    end
    return ids
end
family({"黑暗美味朗姆酒","奇特的朗姆酒","光明美味朗姆酒"},"rum",{287972,17048,20709},{1,1,1})
family("次级奥法药剂","power",{217398},{28})
local instant=family("速效毒药","instant",{8928,8927,8926,6950,6949,6947},{60,52,44,36,28,20})
local deadly=family("致命毒药","deadly",{20844,8985,8984,2893,2892},{60,54,46,38,30})
local wound=family("致伤毒药","wound",{10922,10921,10920,10918},{56,48,40,32})
local slow=family("致残毒药","slow",{3776,3775},{50,20})
local numb=family("麻痹毒药","numb",{9186,6951,5237},{52,38,24})
local poisons={}
for _,list in ipairs({instant,deadly,wound,slow,numb}) do
    for _,id in ipairs(list) do poisons[#poisons+1]=id end
end
local toxins={323,324,325,623,624,625,7,8,626,627,2630,603,643,706,703,704,705,22,23,35}
-- Match the effect on the requested hand. Lower ranks of the same poison
-- or oil count, but unrelated coatings on that hand must not mask a gap.
B.coatingIDs={}
local function coating(items,enchants)
    for _,id in ipairs(items) do B.coatingIDs[id]=enchants end
end
coating(instant,{323,324,325,623,624,625})
coating(deadly,{7,8,626,627,2630})
coating(wound,{703,704,705,706})
coating(slow,{22,603})
coating(numb,{35,23,643})
coating({12404,7964,2871,2863,2862},{1643,483,14,13,40})
coating({12643,7965,3241,3240,3239},{1703,484,21,20,19})
coating({18262},{2506})
coating({20744,20746,20749,20750},{2623,2626,2628,2627})
coating({20745,20747,20748},{2624,2625,2629})
coating({3824},{25})
coating({3829},{26})
coating({23122},{2684})
coating({23123},{2685})
for original,variant in pairs(B.variants) do B.coatingIDs[variant]=B.coatingIDs[original] end
local stones=family({"特效法术石","强效法术石","法术石"},"spellstone",{13603,13602,5522},{60,48,36})
local flames=family({"特效火焰石","强效火焰石","火焰石","次级火焰石"},"firestone",{13701,13700,13699,1254},{56,46,36,28})
coating(stones,{8059,8060,8061})
coating(flames,{1803,1823,1824,1825})
family({"猫魔宠卷轴","青蛙魔宠卷轴","老鼠魔宠卷轴"},"familiar",B.byKey.familiar.items,{25,16,5})
local infusions={}
B.infusionHands={}
local function infuse(subclass,kind,ids,levels,names)
    family(names,kind,ids,levels)
    for _,id in ipairs(ids) do
        B.infusionHands[id]=subclass
        infusions[#infusions+1]=id
    end
end
infuse(10,"arcane",{277502,277494,277495,277486},{46,25,25,16},
    {"精确注入卷轴","精准注入卷轴","加速注入卷轴","打击注入卷轴"})
infuse(10,"fire",{277500,277497,277487,277503,274947},{46,25,16,46,5},
    {"强效烈焰注入卷轴","烈焰注入卷轴","灾厄烈焰注入卷轴","破法注入卷轴","次级烈焰注入卷轴"})
infuse(10,"frost",{277501,277496,277485},{46,25,16},{"强效冰霜注入卷轴","灾厄冰霜注入卷轴","冰霜注入卷轴"})
infuse(15,"dagger",{277498,277488,275067},{25,16,5},{"法力之刃注入卷轴","寒冰之刃注入卷轴","寒冰小刀注入卷轴"})
infuse(7,"sword",{277489},{16},{"火花注入卷轴"})
for slot=16,17 do
    local hand=slot==16 and "主手" or "副手"
    register{key="coat"..slot,label=hand.."强化",category="武器",items=coatings,enchant=oils,slot=slot}
    register{key="poison"..slot,label=hand.."毒药",category="武器",items=poisons,enchant=toxins,slot=slot,class="ROGUE"}
end
register{key="imbue",label="武器石",category="武器",items={13603,13602,5522,13701,13700,13699,1254},
    enchant={8059,8060,8061,1803,1823,1824,1825},slot=16,class="WARLOCK"}
register{key="infuse",label="魔法注入",category="武器",items=infusions,
    enchant={8700,8701,8702,8703,8704,8705,8706,8707,8708,8709,8710,8711,8712,8713,8714,8715,8716,8717,8718,8719},slot=16,class="MAGE"}


-- A class reminder is clickable only for a spell this character actually knows.
-- Party-wide versions satisfy the same check as their single-target ranks.
local function spell(key,label,class,ranks,other,team)
    local ids={}
    for _,id in ipairs(ranks) do ids[#ids+1]=id end
    for _,id in ipairs(other or {}) do ids[#ids+1]=id end
    register{key=key,label=label,category=team and "团队" or "职业",
        class=class,ranks=ranks,auras=ids,team=team}
end
spell("fort","耐力","PRIEST",{10938,10937,2791,1245,1244,1243},{21564,21562,1230124},true)
spell("intellect","奥术智慧","MAGE",{10157,10156,1461,1460,1459},{23028,1229513},true)
spell("wild","野性印记","DRUID",{9885,9884,8907,5234,6756,5232,1126},{21850,21849,1230653},true)
spell("divineSpirit","神圣之灵","PRIEST",{27841,14819,14818,14752},{27681,1229718},true)
spell("shadowWard","暗影防护","PRIEST",{10958,10957,976},{27683},true)
B.byKey.shadowWard.optional=true
B.groupSpells={[10938]=21564,[10937]=21562,[10157]=23028,[9885]=21850,[9884]=21849,
    [27841]=27681,[10958]=27683}
B.teamCasts={}
for _,key in ipairs({"fort","wild","divineSpirit","intellect","shadowWard"}) do
    B.byKey[key].canBuffTeam=true
    for _,id in ipairs(B.byKey[key].auras) do B.teamCasts[id]=true end
end
spell("blessing","祝福","PALADIN",{20217,25291,19838,19837,19836,19835,19834,19740,25290,19854,19853,19852,19850,19742},
    {25916,25782,25918,25894,25898,19979,19978,19977,25890,20914,20913,20912,20911,25899},true)
spell("mageArmor","法师护甲","MAGE",{22783,22782,6117,10220,10219,7320,7302,7301,7300,168})
spell("innerFire","心灵之火","PRIEST",{10952,10951,1006,602,7128,588})
spell("shadowform","暗影形态","PRIEST",{15473})
spell("shout","战斗怒吼","WARRIOR",{25289,11551,11550,11549,6192,5242,6673})
spell("aspect","守护","HUNTER",{25296,14322,14321,14320,14319,14318,13165,13163,5118,13159,1299447,1299446,1299445,13161,20190,20043,415423,34074,469145})
spell("trueshot","强击光环","HUNTER",{20906,20905,19506,1299348,1299346})
spell("demon","恶魔护甲","WARLOCK",{11735,11734,11733,1086,706,696,687,403619})
spell("thorns","荆棘术","DRUID",{9910,9756,8914,1075,782,467})
for _,id in ipairs(B.byKey.thorns.ranks) do B.teamCasts[id]=true end
spell("aura","骑士光环","PALADIN",{10293,10292,1032,10291,643,10290,465,10301,10300,10299,10298,7294,19746,
    19876,19895,19896,19888,19897,19898,19891,19899,19900,20218})
spell("fury","正义之怒","PALADIN",{25780})
spell("shield","护盾","SHAMAN",{408510,10432,10431,8134,945,905,325,324})
register{key="shaman",label="武器灌注",class="SHAMAN",category="职业",slot=16,
    ranks={16362,10486,8235,8232,16342,16341,16339,8030,8027,8024,16316,16315,16314,10399,8019,8018,8017,16356,16355,10456,8038,8033},
    enchant={1,2,3,4,5,6,12,29,283,284,503,523,524,525,683,1663,1664,1665,1666,1667,1668,1669,7566,7567,7568,7569}}

-- On Forever the same hand can carry one effect of each kind. Older
-- clients report IDs without a kind, so keep this index version-independent.
B.enchantKinds={}
for _,g in ipairs(B.groups) do
    if g.slot then
        g.enchantKind=g.class and "imbue" or "temporary"
        for _,id in ipairs(g.enchant) do B.enchantKinds[id]=g.enchantKind end
    end
end

B.selectedEffects={}
local function ranks(spells,effects)
    for _,id in ipairs(spells) do B.selectedEffects[id]=effects or spells end
end
B.ownOnly={}
for _,key in ipairs({"aspect","aura"}) do
    for _,id in ipairs(B.byKey[key].auras) do B.ownOnly[id]=true end
end
B.byKey.shout.short=true
ranks({408510})
ranks({10432,10431,8134,945,905,325,324})
ranks({22783,22782,6117})
ranks({10220,10219,7320,7302,7301,7300,168})
ranks({25296,14322,14321,14320,14319,14318,13165})
ranks({1299447,1299446,1299445,13161})
ranks({20190,20043})
ranks({415423,34074})
for _,id in ipairs({13163,5118,13159,469145}) do ranks({id}) end
ranks({465,10290,643,10291,1032,10292,10293})
ranks({7294,10298,10299,10300,10301})
ranks({19746})
ranks({19876,19895,19896})
ranks({19888,19897,19898})
ranks({19891,19899,19900})
ranks({20218})
ranks({16362,10486,8235,8232},{283,284,525,1669,7569})
ranks({16342,16341,16339,8030,8027,8024},{3,4,5,523,1665,1666,7567})
ranks({16316,16315,16314,10399,8019,8018,8017},{1,6,29,503,683,1663,1664,7568})
ranks({16356,16355,10456,8038,8033},{2,12,524,1667,1668,7566})

local seals={}
for _,line in ipairs({
    {20293,20292,20291,20290,20289,20288,20287,21084,20154},{20920,20919,20918,20915,20375},
    {20423,20422,20421,20419,20163,1311656,1311649},{20308,20307,20306,20305,20162,21082},
    {20164},{20349,20348,20347,20165},{20357,20356,20166},
}) do
    ranks(line)
    for _,id in ipairs(line) do seals[#seals+1]=id end
end
spell("seal","圣印","PALADIN",seals)
B.byKey.seal.optional=true
B.byKey.seal.short=true
B.byKey.seal.category="更多"


-- Short combat consumables only join the combat bar. They must never ask the
-- player to maintain a health potion, grenade or mana rune as an aura.
for _,id in ipairs({13446,13444,241650,18253,11951,11952,15723,9421,7676,8008,8007,5513,5514,250943,250937,250949,
    13442,13455,20520,12662,3387,5634,20008,13462,2459,13456,13457,13458,13459,13460,13461}) do
    register{key="quick"..id,items={id},quick=true,label="战斗",category="战斗"}
end

-- Forever 1.60.1: use spell, result, duration, optional recovery aura,
-- then the item IDs. The client can report just the recovery aura. Bind
-- spells separately from recommendations so food eaten from bags is timed
-- without making seasonal or special items part of a player's supply plan.
B.mealSeconds=10
B.mealByItem,B.eating,B.channelForSpell={},{},{}
B.channelLength={[433]=18,[434]=21,[435]=24,[1127]=27,[1129]=30,[1131]=30,
    [430]=18,[431]=21,[432]=24,[1133]=27,[1135]=30,[1137]=30}
B.drinkChannels={[430]=true,[431]=true,[432]=true,[1133]=true,[1135]=true,[1137]=true}
local results={}
local function meal(spell,result,seconds,channel,...)
    B.eating[spell]=seconds
    B.channelForSpell[spell]=channel
    if not results[result] then
        local ids=B.byKey.food.auras
        ids[#ids+1]=result
        results[result]=true
    end
    for i=1,select("#",...) do B.mealByItem[select(i,...)]=spell end
end
meal(5004,19705,18,nil,7806,7807,7808,11584,17197,17199,206177,252024)
meal(5005,19706,21,nil)
meal(5006,19708,24,nil)
meal(5007,19709,27,nil,12211)
meal(10256,19710,30,nil,16971)
meal(10257,19711,30,nil)
meal(18230,18192,27,nil)
meal(21149,19705,18,nil,17198)
meal(24800,24799,30,nil)
meal(24869,24870,24,nil,20516,21254)
meal(25660,25661,30,nil,21023)
meal(25703,25694,21,nil)
meal(25889,25941,21,nil)
meal(29039,29040,21,nil,23176)
meal(470362,470361,30,nil,232436)
meal(470369,470367,30,nil,232438)
meal(1225769,1225778,30,nil,238637)
meal(1225771,1225779,30,nil,238638)
meal(1225772,1225780,30,nil,238639)
meal(1225774,1225782,30,nil)
meal(1244245,19708,10,nil)
meal(1248377,1248406,10,433,5472,5474,5525,6888,263509)
meal(1248378,1248420,10,433,2680)
meal(1248379,1248421,10,433,2682,5477,12224,250079,263512)
meal(1248380,1248422,10,433,2681,2888,6890)
meal(1248381,1248406,10,434,3663,5479,5526,12213,250080,268912,268913)
meal(1248382,1248420,10,434,2684,3662)
meal(1248383,1248421,10,434,1082,2683,250077)
meal(1248384,1248422,10,434,724,2687,3220,3726)
meal(1248386,1248406,10,435,3665,3666,3729,5527,12214)
meal(1248387,1248420,10,435,1017,3664,3727,12209)
meal(1248388,1248421,10,435,12210)
meal(1248389,1248422,10,435,2685,5480)
meal(1248390,1248406,10,1127,6038,12215,250078)
meal(1248391,1248420,10,1127,3728,13851,20074)
meal(1248392,1248421,10,1127,4457,12216,250073)
meal(1248393,1248422,10,1127,250074,274976)
meal(1248394,1248406,10,1129,12218,16766,17222)
meal(1248395,1248420,10,1129,12212,18045,287973)
meal(1248396,1248421,10,1129,18254,250076)
meal(1248397,1248422,10,1129,250065)
meal(1248398,1248406,10,1131,250068,250081)
meal(1248399,1248420,10,1131,250069,250072)
meal(1248400,1248421,10,1131,250066,250067,250075)
meal(1248401,1248422,10,1131,20452,250070,250071)
meal(1248687,1248688,10,434,733)
meal(1249500,1249519,10,433,6290)
meal(1249501,1249520,10,433,5095)
meal(1249502,1249521,10,433,6316)
meal(1249503,1249519,10,434,787)
meal(1249504,1249520,10,434,21072)
meal(1249505,1249521,10,434,5476)
meal(1249506,1249519,10,435,4592)
meal(1249507,1249520,10,435,21217)
meal(1249508,1249521,10,435,4593)
meal(1249509,1249519,10,1127,8364,246916)
meal(1249510,1249520,10,1127,274971)
meal(1249511,1249521,10,1127,4594)
meal(1249512,1249519,10,1129,13927)
meal(1249513,1249520,10,1129,6887,13931)
meal(1249514,1249521,10,1129,8957,13930)
meal(1249515,1249519,10,1131,13932,13934)
meal(1249516,1249520,10,1131,13933,13935)
meal(1249517,1249521,10,1131)
meal(1249522,1249523,10,1131,13928,13929,287974)
meal(1249906,1249907,10,1133,10841)
meal(1249914,1249926,10,430,249871)
meal(1249915,1249926,10,431,249872)
meal(1249916,1249926,10,432,249873)
meal(1249917,1249926,10,1133,249874)
meal(1249918,1249926,10,1135,249875)
meal(1249919,1249926,10,1137,249876)
meal(1249920,1249927,10,430,249865)
meal(1249921,1249927,10,431,249866)
meal(1249922,1249927,10,432,249867)
meal(1249923,1249927,10,1133,249868)
meal(1249924,1249927,10,1135,249869)
meal(1249925,1249927,10,1137,249870)
meal(1294006,1294007,10,1131,267341)
meal(1302066,1302064,10,1127,277313)
meal(1319311,1319310,10,1129,286152)

-- Build the leveling catalog separately, so lower ranks never become raid
-- alternatives. Load it lazily after all normally loaded addons are registered.
local leveling,hasAlchemy
function B.LevelGroups()
    local alchemy=G.CarriedLevelingSupplies~=nil
    if leveling and alchemy==hasAlchemy then return leveling end
    leveling,hasAlchemy={},alchemy
    local groups,seen={},{}
    for _,g in ipairs(B.groups) do
        local copy={}
        for k,v in pairs(g) do copy[k]=v end
        for _,key in ipairs({"items","auras","enchant"}) do
            if g[key] then copy[key]={unpack(g[key])} end
        end
        groups[g.key]=copy
        leveling[#leveling+1]=copy
        for _,id in ipairs(g.items or {}) do seen[id]=true end
    end
    local function add(key,id,spell)
        local g=groups[key]
        g.items[#g.items+1]=id
        if spell then g.auras[#g.auras+1]=spell end
    end
    for _,def in ipairs(G.supplyCatalog or {}) do
        if not seen[def.id] then
            if def.cat=="food" then add("food",def.id)
            elseif def.cat=="oil" or def.cat=="stone" then
                add("coat16",def.id)
                if def.cat=="stone" then add("coat17",def.id) end
            end
        end
    end
    if alchemy then
        for _,row in ipairs({
            {"agi",8949,11328},{"agi",3390,3160},{"agi",2457,2374},
            {"str",250349,1250984},{"str",3391,3164},{"str",6662,8212},{"str",2454,2367},
            {"heal",250332,1250925},{"heal",250331,1250924},{"heal",250330,1250922},
            {"int",3383,3166},{"spirit",250346,1250978},{"spirit",250345,1250976},{"spirit",250344,1250974},
            {"armor",8951,11349},{"armor",3389,3220},{"armor",5997,673},
            {"hp5",3388,3222},{"hp5",3382,3219},
        }) do add(unpack(row)) end
        local ids={}
        for id,def in pairs(G.supplyByID or {}) do
            local slot=def.slot
            if not seen[id] and slot and (slot==6 or slot==7 or (slot>=22 and slot<=24)) then
                ids[#ids+1]=id
            end
        end
        table.sort(ids)
        for _,id in ipairs(ids) do
            leveling[#leveling+1]={key="quick"..id,items={id},quick=true,label="战斗",category="战斗"}
        end
    end
    local function includeAuras(g,source)
        if not source then return end
        for _,id in ipairs(source.auras) do g.auras[#g.auras+1]=id end
    end
    local team={int="intellect",spirit="divineSpirit",sta="fort"}
    for i,series in ipairs(scrolls) do
        local key="scroll"..i
        local g=groups[key]
        g.scrollStat=series[1]
        for j=5,7 do
            local id,_,spell=unpack(series[j])
            add(key,id,spell)
        end
        includeAuras(g,groups[g.scrollStat])
        includeAuras(g,groups[team[g.scrollStat]])
        if g.scrollStat=="sta" then g.auras[#g.auras+1]=17537 end -- Brute Force
    end
    return leveling
end
