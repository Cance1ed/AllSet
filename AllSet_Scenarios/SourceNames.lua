-- Keep presentation separate from the generated catalog and third-party
-- providers. Exact zhCN labels for scenario items only. Names were checked by
-- ID against client locale data (ForeverDB_Locales) and dungeon journal NPCs.
-- Umbrinoth: achievement 230995 / spell 1309320. Arena names: item 19024.
local S = AllSetCore.Scenarios
if GetLocale and GetLocale() ~= "zhCN" then return end

local labels = {
    ["World drop"]="世界掉落", Crafted="制造", Container="容器", Vendor="商人",
    Quest="任务", ["Quest Reward"]="任务奖励", ["Quest (Alliance)"]="联盟任务",
    ["Quest (Horde)"]="部落任务", ["Trash drop"]="小怪掉落", Reputation="声望",
    Blacksmithing="锻造", Tailoring="裁缝", Alchemy="炼金术", Jewelcrafting="珠宝加工",
    ["A Taste of Flame"]="烈焰精华",
    ["Abominable Creatures"]="憎恶生物",
    ["Aean Swiftriver"]="艾恩·流水",
    ["Al'Aketh Pillager"]="奥拉凯斯掠夺者",
    ["Al'Aketh Preacher"]="奥拉凯斯布道者",
    ["Alliance PvP vendor"]="联盟荣誉商人",
    ["Alzzin the Wildshaper"]="奥兹恩",
    ["Amethrax"]="阿梅斯拉克斯",
    ["An Earnest Proposition"]="热心的建议",
    ["Anara Chillwind"]="阿娜拉·寒风",
    ["Ancient of Decay"]="腐朽古树",
    ["Anthion's Parting Words"]="告别安泰恩",
    ["Arcanic Enigma"]="奥术之谜",
    ["Archaedas"]="阿扎达斯",
    ["Arena Grandmaster"]="竞技场大师",
    ["Azshir the Sleepless"]="永醒的艾希尔",
    ["Azuregos"]="艾索雷葛斯",
    ["Bael Modan"]="巴尔莫丹",
    ["Bandalar, Summit Guardian"]="班达拉尔",
    ["Baron Rivendare"]="瑞文戴尔男爵",
    ["Baron Silverlaine"]="席瓦莱恩男爵",
    ["Bjork"]="比约克",
    ["Blazeroar"]="烈焰咆哮者",
    ["Blind Vengeance"]="盲目的复仇",
    ["Bolt"]="霹雳",
    ["Bossman Toof"]="头目图夫",
    ["Brought to Heel"]="降服焰兽",
    ["Bryanna Embreeze"]="布蕾安娜·烬风",
    ["Cannon Master Willey"]="炮手威利",
    ["Captain Dirgehammer"]="戴格哈默中尉",
    ["Captain Gerogg Hammertoe"]="基洛戈·锤趾队长",
    ["Captain Greenskin"]="绿皮队长",
    ["Captain O'Neal"]="奥尼尔上尉",
    ["Chillhowl"]="寒嚎",
    ["Colossal Bag of Loot"]="大袋的战利品",
    ["Commander Springvale"]="指挥官斯普林瓦尔",
    ["Council of Thorns"]="荆棘议会",
    ["Creeg Bothunk"]="克里格·伯桑克",
    ["Crimson Hammersmith"]="红衣铸锤师",
    ["Darkmaster Gandling"]="黑暗院长加丁",
    ["Darkmoon Elementals Deck"]="暗月元素套牌",
    ["Death Knight Darkreaver"]="死亡骑士达克雷尔",
    ["Dextren Ward"]="迪克斯特·瓦德",
    ["Dro'zem the Blasphemous"]="亵渎者多赞姆",
    ["Drogoth the Roamer"]="咆哮者杜格斯",
    ["Duke Ragereaver"]="瑞格雷沃公爵",
    ["Elder Minderel"]="长者敏德雷尔",
    ["Elder Tangleclaw"]="长者纠爪",
    ["Electrocutioner 6000"]="电刑器6000型",
    ["Emperor Dagran Thaurissan"]="达格兰·索瑞森大帝",
    ["Enchanting"]="附魔",
    ["Engineering"]="工程学",
    ["Eternium Lockbox"]="恒金宝箱",
    ["Final Death"]="最终之死",
    ["Flesh Golem"]="血肉傀儡",
    ["For The Horde!"]="为部落而战！",
    ["Forging the Mightstone"]="铸造力量之石",
    ["Friz Frazzlespark"]="弗里兹·法拉兹斯帕克",
    ["Frost Shock and You"]="你与冰霜震击",
    ["Gelihast"]="格里哈斯特",
    ["General Drakkisath"]="达基萨斯将军",
    ["Gharalis the Abyssal"]="深渊者加拉里斯",
    ["Golem Lord Argelmach"]="傀儡统帅阿格曼奇",
    ["Gordok Tribute"]="戈多克贡品",
    ["Grand Crusader Dathrohan"]="大十字军战士达索汉",
    ["Greater Friend of the Library"]="图书馆良友",
    ["Hannah Bladeleaf"]="汉娜·刃叶",
    ["Harnessing Shadows"]="束缚之影",
    ["Heart of Disruption"]="动乱之源",
    ["Holy Bologna: What the Light Won't Tell You"]="光明不会告诉你的事情",
    ["Horde PvP vendor"]="部落荣誉商人",
    ["Humar the Pridelord"]="狮王休玛",
    ["Hyjal Summit"]="海加尔峰",
    ["Illiyana Moonblaze"]="艾蒂尔·月火",
    ["Immol'thar"]="伊莫塔尔",
    ["Jang"]="贾恩",
    ["Jed Runewatcher"]="杰德",
    ["Jekyll Flandring"]="耶克里·弗兰迪",
    ["Job Opening: Guard Captain of Revantusk Village"]="职位空缺：恶齿村卫兵队长",
    ["Just Compensation"]="小小的补偿",
    ["Kathris"]="卡斯里斯",
    ["Kelm Hargunth"]="凯尔姆·哈古斯",
    ["Khalith the Dreadspinner"]="恐网者卡利斯",
    ["Khan Jehn"]="杰恩可汗",
    ["King Gordok"]="戈多克大王",
    ["Kirtonos the Herald"]="传令官基尔图诺斯",
    ["Kresh"]="克雷什",
    ["Kroog"]="库鲁格",
    ["Lady Moongazer"]="莫嘉泽尔",
    ["Lady Palanseer"]="帕兰蒂尔",
    ["Leatherworking"]="制皮",
    ["Lord Kazzak"]="卡扎克",
    ["Lord Valthalak"]="瓦塔拉克公爵",
    ["Loren Ravenlock"]="洛伦·拉文洛克",
    ["Magistrate Barthilas"]="巴瑟拉斯镇长",
    ["Mekgineer Thermaplugg"]="麦克尼尔·瑟玛普拉格",
    ["Message in a Bottle"]="瓶中信",
    ["Mirage Mirror"]="幻象之镜",
    ["Mithril Lockbox"]="秘银宝箱",
    ["Mizzle the Crafty"]="米兹勒",
    ["Mokvar"]="莫克瓦尔",
    ["Nar'gurk"]="纳古克",
    ["Nythus the Dreambound"]="缚梦者尼苏斯",
    ["Old Fire-Eye"]="老火眼",
    ["Old Gloomlurker"]="老暮暗潜伏者",
    ["Onyxia"]="奥妮克希亚",
    ["Onyxia's Lair"]="奥妮克希亚的巢穴",
    ["Open Season"]="狩猎时节",
    ["Overlord Mugg"]="霸主莫格",
    ["Overlord Wyrmthalak"]="维姆萨拉克",
    ["Pix Xizzix"]="皮克希·希基克斯",
    ["Plugger Spazzring"]="普拉格",
    ["Postmaster Malown"]="邮差马龙",
    ["Prince Tortheldrin"]="托塞德林王子",
    ["Princess Theradras"]="瑟莱德丝公主",
    ["PvP Rank"]="军衔",
    ["Quartermaster Zigris' Footlocker"]="军需官兹格雷斯的提箱",
    ["Ramstein the Gorger"]="吞咽者拉姆斯登",
    ["Rare Spawn (Horde)"]="部落稀有怪",
    ["Ras Frostwhisper"]="莱斯·霜语",
    ["Ratchet"]="棘齿城",
    ["Rath'mael"]="拉斯玛尔",
    ["Rettrick"]="雷特里克",
    ["Roogug"]="鲁古格",
    ["Rutherford Twing"]="卢瑟弗·图恩",
    ["Sack of Spoils"]="一袋战利品",
    ["Samuel Hawke"]="萨缪尔·霍克",
    ["Saving Sharpbeak"]="拯救沙普比克",
    ["Saving the Best for Last"]="最后的奖赏",
    ["Sergeant Thunderhorn"]="军士霍斯·雷角",
    ["Shade of the Archmage"]="大法师之影",
    ["Soldier's Solace"]="士兵的慰藉",
    ["Soul of Tanaris"]="塔纳利斯之魂",
    ["Sweet Amber"]="琥珀酒",
    ["Thanthaldis Snowgleam"]="塔萨迪斯·雪光",
    ["The Abandoned"]="被遗弃者",
    ["The Active Agent"]="活跃的探子",
    ["The Barrow Deeps"]="深穴",
    ["The Beast"]="比斯巨兽",
    ["The Defias Brotherhood"]="迪菲亚兄弟会",
    ["The Emerald Dream..."]="翡翠梦境……",
    ["The Essence of Eranikus"]="伊兰尼库斯精华",
    ["The Great Ezra Grimm"]="了不起的艾兹拉·格里姆",
    ["The Green Drake"]="神庙中的绿龙",
    ["The Light and How To Swing It"]="圣光之力",
    ["The Questioner"]="质问者",
    ["The Treasure of the Shen'dralar"]="辛德拉的宝藏",
    ["The Twin Bears"]="双生熊神",
    ["The Wild King"]="荒野之王",
    ["The Wrath of Rath'mael"]="拉斯玛尔之怒",
    ["Theka the Martyr"]="殉教者塞卡",
    ["Thora Feathermoon"]="索拉·羽月",
    ["Thorium Lockbox"]="瑟银宝箱",
    ["Time-Lost Battalion"]="迷时军团",
    ["Tracker Stillwind"]="追踪者静风",
    ["Umbrinoth"]="翁布里诺斯",
    ["Unbound Spirit"]="不羁之魂",
    ["Valdrus Blackthorne"]="瓦尔德鲁斯·黑棘", -- item 286294 / NPC 250079
    ["Viscous Fallout"]="粘性辐射尘",
    ["Warchief Rend Blackhand"]="大酋长雷德·黑手",
    ["Well of Sorrow"]="悲伤之井",
    ["Winklespark"]="温克尔斯巴克",
    ["Winter Frontier Fishery"]="边境冬日渔汛",
    ["World Boss (Alliance)"]="联盟世界首领",
    ["Your Final Reward"]="你的最终奖励",
    ["Zippie Fizzbolt"]="齐皮·菲兹伯特",
    ["the Barrens"]="贫瘠之地",
    ["the Redridge Mountains"]="赤脊山",
}
for _, zones in pairs(S.Zones or {}) do
    for i=2,#zones,2 do labels[zones[i]] = zones[i-1] end
end

-- These specific drop sources have no confirmed zhCN label. Don't substitute
-- a homonymous boss from a different map. Prefer its live name if available.
local creatures = {
    ["Alcaz Chaplain"]=255262,
    ["Bladetooth Frenzy"]=250187,
    ["Fallen Warrior"]=255069,
    ["Gill"]=264177,
    ["Krol'dok Brute"]=258687,
    ["Krol'dok Shaman"]=257888,
    ["Living Monstrosity"]=250689,
    ["Mana Echo"]=246600,
    ["Mana Stalker"]=246993,
    ["Min'loth the Serpent"]=260243,
    ["Plague Ghoul"]=250630,
    ["Ravasaur Hunter"]=253214,
    ["Sabella No-Eyes"]=269151,
    ["Skeletal Soldier"]=250626,
    ["Twilight Outrider"]=258102,
}

function S.SourceLabel(name)
    if type(name) ~= "string" or name == "" then return end
    if not name:find("%a%a") then return name end
    if labels[name] then return labels[name] end
    local rank = name:match("^Rank (%d+)$")
    if rank then return "等级 "..rank end
    local id = creatures[name]
    if id then
        local locales = _G.ForeverDBLocale and _G.ForeverDBLocale.loc
        local npc = locales and locales.zhCN and locales.zhCN.npc
        local live = npc and npc[id]
        return live and live ~= "" and not live:find("%a%a") and live or ("怪物 #"..id)
    end
    if name:match("^NPC #%d+$") then return (name:gsub("^NPC ", "怪物 ")) end
    local token = name:match("^(.+)令牌$")
    if token and labels[token] then return labels[token].."令牌" end
end

-- An unverified name may still have a known zone, quest type, faction or
-- coordinates. Keep these, never expose the raw provider text in zhCN.
function S.LocalizeSource(source, id)
    if type(source) ~= "string" or source == "" then return end
    if not source:find("%a%a") then return source end
    if source:find("Wowhead Forever",1,true) then return "来源待核实 · 物品 #"..id end
    local parts, seen, start = {}, {}, 1
    repeat
        local pos = source:find(" · ", start, true)
        local part = source:sub(start, pos and pos-1 or -1)
        local label = S.SourceLabel(part)
        if label and not seen[label] then
            parts[#parts+1], seen[label] = label, true
        end
        start = pos and pos + #" · "
    until not start
    if #parts > 0 then return table.concat(parts," · ") end
    return "来源待核实 · 物品 #"..id
end

-- Don't list the same quest twice when BiS provides its faction and the
-- catalog provides its zone and quest ID.
function S.DisplaySource(id, info, data)
    local bis = S.LocalizeSource(info and info.source,id)
    local catalog = S.LocalizeSource(data and data.source,id)
    if not catalog or catalog:find("待核",1,true) then return bis or catalog end
    if not bis or bis:find("待核",1,true) or catalog:find(bis,1,true) then return catalog end
    if bis:find(catalog,1,true) then return bis end
    local coords = bis:match(" %([%d., ]+%)$") or ""
    if coords ~= "" then bis = bis:sub(1,-#coords-1) end
    local who, where = bis:match("^(.+) · (.+)$")
    if catalog:find("任务 #",1,true) and (where or bis):match("任务$") then
        local kind = where or bis
        if kind=="联盟任务" or kind=="部落任务" then
            catalog = catalog:gsub("任务 #",kind.." #",1)
        end
        if who and not catalog:find("「",1,true) and not catalog:find(who,1,true)
            and not catalog:find(" / #",1,true) then
            catalog = catalog:gsub("(任务 #%d+)",function(s) return s.."「"..who.."」" end,1)
        end
        return catalog..coords
    end
    if who then
        local knownWho = catalog:find(who,1,true)
        local knownWhere = catalog:find(where,1,true)
        if knownWho and (knownWhere or where=="制造" or where=="容器") then return catalog..coords end
        if knownWho then return where..coords.." · "..catalog end
        if knownWhere then return who..coords.." · "..catalog end
    end
    return bis..coords.." · "..catalog
end

if S.Tags then S.Tags.umbrinoth = labels.Umbrinoth end
if S.Bosses then
    S.Bosses.Umbrinoth = {"umbrinoth"}
    S.Bosses[labels.Umbrinoth] = S.Bosses.Umbrinoth
end
for id, row in pairs(S.Catalog or {}) do
    if row.source and row.source:find("%a%a") then
        row.sourceEnglish, row.source = row.source, S.LocalizeSource(row.source,id)
    end
    if row.effect and row.effect:find("%a%a") then
        row.effectEnglish = row.effect
        row.effect = row.effect:gsub("Umbrinoth", labels.Umbrinoth)
            :gsub("The Battle Ring","大竞技场"):gsub("The Maul","巨槌竞技场")
    end
end
