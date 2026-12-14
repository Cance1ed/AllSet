"""Build the opt-in Forever 1.60.1 scenario index from locally installed client facts.

    python tools/build_scenario_catalog.py --addons "D:/.../Interface/AddOns"

No network or Lua execution. The allowlist below is curated by effect, not by item
name. Only selected in-game identifiers, level/slot/class facts and game labels
are looked up. Text, recommendations, grouping and routes are maintained here.
ForeverDB 2026.12.14.233 (https://github.com/foreverfraddons/forever-db,
GPL-3.0, see the installed ForeverDB/LICENSE-DATA.txt) exposes Blizzard client
tables including Item, Spell, ItemSet and AreaTable. Do not distribute its merged
sources, drop tables, spell prose, addon code or generated database with All Set.

Cross-checks and reproducible lookups (2026-12-14)
https://www.wowhead.com/forever/item=<itemID>
https://www.wowhead.com/forever/spell=<spellID>
https://www.wowhead.com/forever/npc=<npcID>
https://www.wowhead.com/forever/npcs/classification:1
https://www.wowhead.com/forever/guide/biomes-overview-guide
https://www.wowhead.com/forever/guide/season-1-tier-set-bonus-appearance-overview
https://warcraft.wiki.gg/wiki/Riding_Skill
"""
import argparse
import csv
import json
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "AllSet_Scenarios" / "Catalog.lua"
TAGS = {
    "mount": "骑乘中", "winter": "冬泉谷", "plague": "东西瘟疫之地",
    "forest": "森林与草原", "swamp": "沼泽与湿地", "wasteland": "废土",
    "desert": "沙漠", "snow": "雪地", "mountain": "山地", "haunted": "闹鬼区域",
    "cave": "洞穴与地下", "city": "要塞与城市", "volcanic": "火山",
    "swim": "游泳", "night": "夜间", "lava": "熔岩",
    "undead": "亡灵", "beast": "野兽", "humanoid": "人型生物", "demon": "恶魔",
    "dragonkin": "龙类", "elemental": "元素生物", "giant": "巨人", "mechanical": "机械",
    "watermob": "水生敌人", "plant": "植物", "swine": "猪类", "orc": "兽人",
    "ogre": "食人魔", "dwarf": "矮人", "troll": "巨魔", "gnome": "侏儒",
    "golem": "魔像", "titan": "泰坦造物", "earth": "土元素", "fire": "火元素",
    "mountaingiant": "山岭巨人", "furbolg": "熊怪", "serpent": "蛇类",
    "naga": "娜迦", "satyr": "萨特", "wolf": "狼", "worgen": "狼人",
    "murloc": "鱼人", "dinosaur": "恐龙",
}

# AreaTable IDs, not UiMapIDs. One area can activate more than one biome.
# No assumption that a volcanic-looking place is flagged Volcanic, nor that
# an outdoor zone's flags apply inside a different map with a similar name.
AREAS = {
    "winter": [618], "plague": [28, 139],
    "forest": [1, 8, 10, 11, 12, 15, 16, 19, 28, 33, 35, 38, 40, 44, 45, 47, 85, 130,
               139, 141, 148, 209, 215, 267, 331, 357, 361, 406, 489, 490, 493, 616, 618,
               1216, 1519, 1657, 2557, 2597, 3277, 3358, 16591, 16593, 16606, 16638,
               16651, 16667, 16732, 16842],
    "swamp": [8, 11, 15, 148, 357, 490, 718, 1477, 2100, 16550, 16591, 16667, 16732],
    "wasteland": [3, 4, 14, 17, 28, 40, 41, 46, 51, 85, 130, 139, 153, 361, 405, 440,
                  491, 722, 978, 1377, 1497, 1637, 2017, 16651],
    "desert": [3, 4, 14, 17, 400, 405, 440, 978, 1337, 1377, 1637, 3428, 3429, 3478, 16076],
    "snow": [1, 36, 618, 2597],
    "mountain": [1, 3, 16, 17, 25, 33, 36, 38, 41, 44, 45, 46, 47, 51, 215, 267, 400, 406,
                 616, 618, 1216, 1638, 2597, 3358, 16593, 16842],
    "haunted": [8, 10, 19, 28, 41, 85, 130, 139, 153, 209, 361, 722, 796, 978, 1477,
                1497, 2017, 2057, 2100, 2557, 3456, 16550, 16651, 16919],
    "cave": [133, 717, 718, 1216, 1337, 1497, 1537, 1581, 1583, 1584, 2100, 2159, 2437,
             2677, 2717, 16620, 16919],
    "city": [19, 25, 35, 133, 153, 209, 279, 491, 717, 719, 722, 796, 976, 978,
             1216, 1337, 1477, 1497, 1519, 1537, 1581, 1583, 1584, 1637, 1638, 1657,
             2017, 2057, 2255, 2557, 2677, 3277, 3428, 3429, 3456, 3478, 16076,
             16544, 16550, 16620, 16638, 16842, 16919],
}

# Only confirmed creature types. Don't infer a biome or a mob type for an
# entire instance from a single boss. Numeric IDs work in every locale.
BOSSES = {
    6109: "dragonkin", 7800: "mechanical", 9019: "humanoid dwarf",
    9568: "dragonkin", 10184: "dragonkin", 10363: "dragonkin", 10440: "undead",
    11501: "humanoid ogre", 12201: "elemental", 12397: "demon",
    249787: "humanoid", 249790: "humanoid", 250070: "elemental",
    250074: "humanoid", 250075: "undead", 250076: "elemental", 250077: "undead",
    250078: "dragonkin", 250079: "humanoid", 259866: "elemental", 259867: "beast",
    259902: "beast", 259904: "humanoid", 278677: "demon",
}
BOSS_NAMES = {
    249787: "Anara Chillwind", 249790: "Bandalar, Summit Guardian", 250070: "Old Gloomlurker",
    250074: "Tracker Stillwind", 250075: "Gharalis the Abyssal", 250076: "Ancient of Decay",
    250077: "Kathris", 250078: "Nythus the Dreambound", 250079: "The Wild King",
    259866: "Well of Sorrow", 259867: "Chillhowl", 259902: "Khalith the Dreadspinner",
    259904: "Elder Tangleclaw",
}

# item -> (spell, tags, category, short note, route, optional comparable value).
# No multiplication of conditional procs into a fictitious sustained stat.
# Only direct, predictable bonuses are eligible for automatic recommendations.
ITEMS = {
    11122: (13587, "mount", "mount", "骑速 +3%", "闪光平原接任务「加兹瑞拉」#2770，前往祖尔法拉克", 3),
    274648: (1294646, "mount desert", "mount", "仅沙漠骑速 +7%", "祖尔法拉克 · 布莱中士", 7),
    282631: (1314065, "mount", "mount", "骑速 +5%，不与同类效果叠加", "灼热峡谷 · 稀有夏雷纳尔", 5),
    284266: (1315778, "mount winter", "mount", "仅冬泉谷骑速 +6%", "冬泉谷 · 稀有拉克西里", 6),
    7969: (9783, "mount", "mount", "鞋附加秘银马刺，骑速 +4%", "锻造 210 · 秘银锭×4、坚固的砂轮×3", 4),
    273543: (13947, "mount", "mount", "手套骑术，骑速 +2%", "附魔 250 · 梦境之尘×2、大块强光碎片×1", 2),
    273472: (7786, "beast", "damage", "近战武器对野兽伤害 +2", "附魔 90 · 强效魔法精华×1、奇异之尘×2"),
    273506: (13653, "beast", "damage", "近战武器对野兽伤害 +6", "附魔 175 · 大牙齿×1、小块闪光碎片×1"),
    273507: (13655, "elemental", "damage", "近战武器对元素生物伤害 +6", "附魔 175 · 元素之土×1、小块闪光碎片×1"),
    273533: (13915, "demon", "damage", "近战武器有概率击晕并伤害恶魔", "附魔 230 · 屠魔药水、梦境之尘、小块强光碎片各 1"),
    11302: (8397, "wasteland haunted", "defense", "近战受击触发护盾的概率翻倍", "世界掉落 · 可查拍卖行"),
    11819: (15604, "mountain", "mana", "使用后回蓝量翻倍", "黑石深渊 · 傀儡统帅阿格曼奇"),
    12930: (1318326, "swamp", "spell", "法伤与治疗上限 15 → 30", "黑石塔上层 · 杰德", 30),
    13966: (1287842, "city", "defense", "使用后生命上限增益 620 → 1240，持续 15 秒", "任务 #4974 / #5102 · 与黑手饰物互斥"),
    14557: (20847, "city", "defense", "受击触发小队护甲增益的概率翻倍", "世界掉落 · 可查拍卖行"),
    18469: (1318480, "cave", "mana", "牧师 · 精神 +16", "厄运之槌 · 任务 #7504"),
    18470: (1318478, "forest", "mana", "德鲁伊 · 精神 +16", "厄运之槌 · 任务 #7506"),
    18472: (1318477, "haunted", "mana", "圣骑士 · 每 5 秒回蓝 9", "厄运之槌 · 任务 #7501", 9),
    19120: (1318000, "forest", "attack", "攻击强度 14 → 42", "辛特兰 · 任务 #7862「职位空缺：恶齿村卫兵队长」", 42),
    19287: (23689, "city", "heal", "近战触发自疗的频率翻倍", "暗月马戏团 · 督军套牌任务 #7928"),
    20512: (24865, "wasteland haunted", "mana", "圣骑士 · 使用回蓝 340 → 680", "任务 #8418「铸造力量之石」"),
    21565: (1317443, "forest", "spell", "法术穿透 3 → 10", "战歌峡谷军需官 · 灰谷或贫瘠之地"),
    21566: (1315969, "forest", "spell", "法术穿透 2 → 6", "战歌峡谷军需官 · 灰谷或贫瘠之地"),
    21567: (1317441, "forest", "defense", "全抗性 3 → 10", "战歌峡谷军需官 · 灰谷或贫瘠之地"),
    21568: (1315989, "forest", "defense", "全抗性 2 → 6", "战歌峡谷军需官 · 灰谷或贫瘠之地"),
    249469: (1249110, "snow", "spell", "使用后冰霜与暗影法伤上限 29 → 58，持续 15 秒", "附魔制作 · 配方 #1249107"),
    249470: (1249113, "volcanic", "attack", "使用后攻强 55 → 110，持续 15 秒，火山范围待核", "附魔制作 · 配方 #1249112"),
    270225: (1287561, "forest", "spell", "法伤与治疗上限 8 → 24", "辛特兰 · 恶齿村任务 #7862", 24),
    270226: (1287571, "forest", "utility", "使用后全属性 16 → 32，持续 15 → 30 秒", "荆棘谷 · 任务 #630「瓶中信」"),
    270275: (1318001, "forest", "attack", "攻击强度 14 → 42", "辛特兰 · 任务 #2994「拯救沙普比克」", 42),
    270276: (1318004, "forest", "spell", "法伤与治疗上限 8 → 24", "辛特兰 · 任务 #2994「拯救沙普比克」", 24),
    274760: (1295271, "snow", "damage", "使用标记后，触发火焰伤害所需的攻击或施法次数减半", "永望镇 · 齐皮·菲兹伯特出售"),
    277844: (1302833, "desert", "move", "非战斗使用时额外加速 25% 并隐形", "任务 #97821「幻象之镜」"),
    277910: (1302874, "forest", "defense", "使用时自晕并回血，另加 10 耐力 10 分钟", "获取途径待核 · Wowhead Forever #277910"),
    277950: (1302968, "wasteland", "utility", "延长进食充分效果，废土额外提高 50%", "获取途径待核 · Wowhead Forever #277950"),
    279891: (1308520, "forest", "move", "移动速度 +2%", "任务 #92066「双生熊神」"),
    279892: (1308531, "forest", "mana", "每 5 秒回蓝 4", "任务 #92066「双生熊神」", 4),
    279863: (1320330, "city", "heal", "治疗上限 11 → 22，法伤上限 4 → 8", "Kroog · NPC #262716", 22),
    284193: (1315339, "night", "spell", "夜间智力 +5", "黑海岸 · 莫嘉泽尔"),
    286556: (1320579, "desert", "utility", "使用后范围减速 50% → 80%，持续 10 秒", "塔纳利斯 · 塔纳利斯之魂"),
    286982: (1324686, "swamp", "defense", "格挡后反击自然伤害 22 → 44", "挖掘场：湿地 · 区域怪物掉落"),
    287043: (1308520, "forest", "move", "移动速度 +2%", "Ravasaur Hunter · NPC #253214"),
    272440: (1291105, "city", "defense", "使用后格挡率增益 8% → 16%，持续 15 秒", "荆棘谷 · 皮克希·希基克斯出售"),
    274386: (1293820, "city", "defense", "使用后躲闪率增益 3% → 6%，持续 20 秒", "任务 #96558「士兵的慰藉」"),
    7052: (8747, "swim", "move", "游泳速度 +15%", "裁缝 · 配方 #8766"),
    9452: (11789, "swim", "utility", "水下闭气时长 +50%", "诺莫瑞根 · 粘性辐射尘"),
    10506: (1320643, "swim", "utility", "水下闭气时长 +100%", "工程学 230 · 配方 #12617"),
    19979: (24347, "swim", "move", "游泳时使用可水下呼吸，游速 +25%", "荆棘谷钓鱼大赛 · 任务 #8193"),
    21526: (11789, "swim", "utility", "水下闭气时长 +50%", "任务 #8729「耐普图洛斯的愤怒」"),
    273084: (1291749, "swim", "move", "游泳速度 +33%", "哀嚎洞穴 · 克雷什"),
    286646: (11789, "swim", "utility", "水下闭气时长 +50%", "Gill · NPC #264177"),
    286998: (1324752, "swim", "utility", "水下闭气时长 +25%", "Bladetooth Frenzy · NPC #250187"),
    18047: (1301625, "lava", "defense", "使用后免疫熔岩环境伤害 15 秒", "黑石塔上层 · 古拉鲁克"),
    744: (12257, "plant", "damage", "使用时对植物的火焰伤害翻倍", "任务 #53「琥珀酒」"),
    867: (1330855, "undead", "damage", "法术或攻击触发的神圣伤害对亡灵为 3 倍", "血色修士 · NPC #4303"),
    6953: (1322218, "fire earth", "damage", "圣骑士 · 触发伤害对火、土元素为 3 倍", "职业任务 #1806「正义试炼」"),
    8708: (1317432, "fire earth mountaingiant", "damage", "触发的火焰伤害为 3 倍", "锻造任务 #2765「锻造专家!」"),
    9372: (1294430, "troll", "damage", "延迟的暗影伤害对巨魔翻倍", "祖尔法拉克 · 组合保护者迦萨斯和反击者桑萨斯"),
    9418: (12731, "earth golem titan", "damage", "触发的物理伤害为 3 倍", "奥达曼 · 阿扎达斯"),
    9446: (1292851, "mechanical", "damage", "触发的自然伤害对机械有额外加成", "诺莫瑞根 · 电刑器6000型"),
    9467: (3742, "watermob", "damage", "触发的自然伤害对水生目标翻倍", "祖尔法拉克 · 加兹瑞拉"),
    9477: (1294339, "troll", "damage", "对巨魔触发伤害与昏迷时长翻倍", "祖尔法拉克 · 乌克兹·沙顶"),
    10455: (12766, "troll", "damage", "毒云对巨魔伤害翻倍", "任务 #3373「伊兰尼库斯精华」"),
    10645: (13278, "gnome", "damage", "射线对侏儒伤害翻倍", "侏儒工程学 240 · 配方 #12759"),
    10727: (13183, "beast", "damage", "使用时对野兽伤害翻倍", "地精工程学 240 · 配方 #12908"),
    10758: (1293787, "undead swine", "damage", "触发的神圣伤害对亡灵、猪类为 3 倍", "剃刀高地 · 拉戈斯诺特"),
    10760: (1293783, "swine", "damage", "法术与攻击对猪类附加 2 自然伤害", "剃刀高地 · 腐烂的普雷莫尔"),
    10805: (1299869, "undead", "damage", "吸取生命效果对亡灵的伤害为 3 倍", "阿塔哈卡神庙 · 可悲的奥戈姆"),
    11684: (1301046, "orc", "attack", "攻击兽人时额外攻击触发率翻倍", "黑石深渊 · 达格兰·索瑞森大帝"),
    11750: (1300781, "plant", "spell", "法术触发的火焰伤害对植物为 3 倍", "黑石深渊 · 控火师罗格雷恩"),
    11815: (15600, "dwarf", "attack", "近战攻击矮人时额外攻击触发率为 3 倍", "黑石深渊 · 达格兰·索瑞森大帝"),
    11816: (1300783, "troll orc", "damage", "对巨魔、兽人触发伤害翻倍并惊骇", "黑石深渊 · 安格弗将军"),
    11920: (16414, "undead", "damage", "吸取生命效果对亡灵的伤害翻倍", "黑石深渊 · 战斗傀儡等"),
    12463: (14118, "dragonkin", "damage", "触发的流血对龙类伤害翻倍", "阿塔哈卡神庙 · 德姆塞卡尔"),
    13171: (17283, "plant", "damage", "使用时对植物的火焰伤害翻倍", "任务 #5214「了不起的艾兹拉·格里姆」"),
    13198: (17308, "orc ogre", "utility", "对兽人、食人魔的昏迷时长翻倍", "黑石塔下层 · 霍克·巴什古德"),
    13209: (23930, "undead", "attack", "对亡灵攻击强度 +78", "银色黎明 · 任务 #5213「活跃的探子」", 78),
    13243: (17350, "undead", "defense", "受亡灵攻击时格挡增益触发率翻倍", "东瘟疫之地 · #5264 → #5265「银色黎明宝箱」三选一"),
    # https://foreverdb.net/item/13246 — the permanent Vs Undead stat is
    # separate from spell 17352. Only its unconditional 12 counts as a delta.
    13246: (17352, "undead", "attack", "基础攻强 +14，对亡灵常驻再加 12。命中可触发 10 秒攻强 +100，对亡灵另加 100", "东瘟疫之地 · #5264 → #5265「银色黎明宝箱」三选一", 12),
    13382: (6251, "undead", "damage", "召唤的火炮对亡灵伤害翻倍", "斯坦索姆 · 炮手威利"),
    13965: (1318944, "orc ogre", "damage", "使用标记兽人或食人魔，暴击增益 5% → 10%", "任务 #4974 / #5102 · 与暴君印记互斥"),
    17064: (1305424, "dragonkin", "mana", "击杀有经验的龙类回蓝 235，诸神之鳞 2 件对龙类法伤 +53", "奥妮克希亚的巢穴 · 奥妮克希亚"),
    17733: (21951, "earth golem titan", "mana", "命中土元素、魔像、泰坦造物时触发回蓝提高", "玛拉顿 · 兰斯利德"),
    17943: (1294794, "earth golem titan", "mana", "命中土元素、魔像、泰坦造物时触发回蓝为 3 倍", "玛拉顿 · 兰斯利德"),
    18324: (1302166, "watermob", "damage", "触发的自然伤害对水生目标为 3 倍", "厄运之槌 · 海多斯博恩"),
    18348: (22850, "dragonkin", "attack", "触发增益后对龙类额外增加 36 攻强", "任务 #7509「铸造奎尔塞拉」"),
    18388: (1302279, "earth golem titan", "damage", "触发的物理伤害为 3 倍", "厄运之槌 · 托塞德林王子"),
    18467: (1318479, "demon", "spell", "术士 · 对恶魔法伤上限 18 → 36", "厄运之槌 · 任务 #7502", 36),
    18471: (1318476, "demon", "spell", "萨满 · 对恶魔法伤上限 18 → 36", "厄运之槌 · 任务 #7505", 36),
    18498: (1302344, "plant", "damage", "触发的奥术伤害对植物为 3 倍", "厄运之槌 · 卫兵摩尔达"),
    18537: (1318938, "mechanical", "attack", "对机械攻击强度 30 → 60", "厄运之槌北区 · 戈多克贡品", 60),
    18538: (1302354, "plant", "damage", "触发的火焰伤害对植物为 3 倍", "厄运之槌北区 · 戈多克贡品"),
    19289: (23686, "watermob", "damage", "触发的闪电对水生目标伤害翻倍", "暗月马戏团 · 元素套牌任务 #7929"),
    19812: (24198, "undead", "spell", "对亡灵法伤上限 +46", "银色黎明 · 任务 #5213「活跃的探子」", 46),
    22268: (1318931, "dragonkin", "spell", "触发的法伤加成对龙类翻倍", "黑石塔上层 · 达基萨斯将军"),
    22321: (27656, "orc", "damage", "近战和远程触发的火焰伤害对兽人为 3 倍", "黑石塔下层 · 维姆萨拉克"),
    219345: (443265, "demon beast", "utility", "额外定身恶魔和野兽 6 秒", "任务 #81919「降服焰兽」"),
    249397: (1302545, "undead", "damage", "圣骑士 · 对亡灵伤害 +1%", "附魔制作 · 配方 #1248754"),
    260205: (1318159, "naga satyr", "damage", "触发的奥术伤害对娜迦和萨特翻倍", "任务 #89053「你的最终奖励」"),
    267369: (1282503, "wolf worgen", "damage", "圣骑士 · 触发伤害对狼和狼人为 3 倍", "任务 #95140「老火眼」"),
    269741: (1318323, "furbolg", "damage", "法术或攻击熊怪有概率附加自然伤害", "任务 #91696「狩猎时节」"),
    273817: (1319047, "undead", "attack", "对亡灵攻击强度 12 → 24", "暴风城监狱 · 迪克斯特·瓦德", 24),
    273840: (1292674, "murloc", "damage", "法术和攻击附加的暗影伤害对鱼人为 4 倍", "黑暗深渊 · 格里哈斯特"),
    274265: (1293518, "plant", "damage", "触发的自然伤害对植物为 3 倍", "任务 #91923「苦涩的塞拉斯图斯」"),
    274270: (1293568, "plant", "damage", "触发的自然伤害对植物为 3 倍", "任务 #91923「苦涩的塞拉斯图斯」"),
    274271: (1293518, "plant", "damage", "触发的自然伤害对植物为 3 倍", "任务 #91923「苦涩的塞拉斯图斯」"),
    274609: (1295039, "beast serpent", "damage", "使用时对野兽与蛇类伤害翻倍", "Min'loth the Serpent · NPC #260243"),
    274759: (1295270, "plant", "damage", "使用时对植物的物理伤害翻倍", "永望镇 · 齐皮·菲兹伯特出售"),
    274963: (1295744, "watermob", "damage", "疾病对水生目标伤害翻倍", "任务 #95120「悬赏：老腐块」"),
    275347: (1296564, "undead", "utility", "使用可击晕亡灵 6 秒，首领可能免疫", "任务 #92591「最终之死」"),
    276337: (1299440, "demon", "utility", "使用可恐惧附近恶魔 6 秒，首领可能免疫", "任务 #97010「盲目的复仇」"),
    276419: (1299631, "undead", "damage", "触发的神圣伤害对亡灵翻倍", "红衣铸锤师 · NPC #11120"),
    280032: (1311505, "dinosaur", "damage", "触发的自然伤害对恐龙为 3 倍，可能反伤自己", "Bolt · NPC #262081"),
    280071: (1315878, "elemental", "attack", "附近有元素生物时使用，敏捷增益 33 → 66", "Unbound Spirit · NPC #247231"),
    284231: (1315557, "humanoid", "utility", "使用可魅惑人型生物，首领可能免疫", "冬泉谷 · 赫达琳"),
}

# Confirmed conditional effects whose activation or item availability may
# require the player to inspect the target, map, quest, proc or equipment.
TAGS.update({
    "qiraji": "其拉虫人", "elf": "精灵", "winged": "有翼生物", "season": "季节",
    "demonfall": "屠魔峡谷", "psychic": "精神攻击",
    "day": "白昼", "under25": "目标生命低于 25%", "standing": "站定",
    "casting": "目标施法", "front": "正面", "behind": "背后", "frozen": "目标冻结",
    "outdoors": "室外", "duel": "竞技场", "water": "水中或水面",
    "umbrinoth": "Umbrinoth", "warzone": "战歌峡谷", "bagfull": "背包已满",
    "westfall": "西部荒野周边", "silverpine": "银松森林周边", "barrens": "贫瘠之地周边",
    "hillsbrad": "银松与丘陵", "duskwood": "暮色森林", "hyjal": "海加尔山",
    "river": "荆棘谷与河林", "marshes": "尘泥与悲伤沼泽", "nightmare": "梦魇影响区域",
    "silithid": "异种虫", "silithus": "希利苏斯",
})
AREAS.update({
    "warzone": [3277], "westfall": [12, 40, 44, 1581], "silverpine": [85, 130, 209],
    "barrens": [17, 400, 491, 722], "hillsbrad": [130, 267], "duskwood": [10],
    "river": [33, 16591], "hyjal": [616], "marshes": [8, 15], "silithus": [1377],
})

# Many 1.60.1 client rows deliberately hide item names and levels. A matching
# slot + spell is still sufficient to index the ID for manual lookup. Boss
# label here is a navigation hint, never evidence of an automatic trigger.
HYJAL = "海加尔峰 · "
BARROW = "深穴 · "
PENDING = "来源待核实 · 查 Wowhead Forever #"
EXTRA = {
    18903: (23359, "giant", "utility", "仅针对菲拉斯巨人的任务物品", PENDING),
    19991: (24352, "beast", "utility", "仅对野兽有效，攻击移动目标时定身时长翻倍", "任务 #8232「神庙中的绿龙」"),
    211500: (430432, "warzone", "defense", "战歌峡谷受伤及被暴击概率降低 5%", "战歌峡谷军需官 · 灰谷或贫瘠之地"),
    211856: (430432, "warzone", "defense", "战歌峡谷受伤及被暴击概率降低 5%", "战歌峡谷军需官 · 灰谷或贫瘠之地"),
    211857: (430432, "warzone", "defense", "战歌峡谷受伤及被暴击概率降低 5%", "战歌峡谷军需官 · 灰谷或贫瘠之地"),
    274641: (1294617, "qiraji silithid", "utility", "对其拉虫人和异种虫可额外击晕 5 秒", "祖尔法拉克 · 殉教者塞卡"),
    1404: (835, "naga", "utility", "娜迦昏迷延长至 5 秒并返还 80% 冷却", "阿拉希高地 · 纳兹加克王子"),
    2042: (1292011, "westfall", "move", "艾尔文、西部荒野、赤脊山、死亡矿井移速 +2%", "任务 #166「迪菲亚兄弟会」"),
    3078: (1292647, "naga", "damage", "对娜迦附加 2 秒昏迷", "黑暗深渊 · 萨利维丝"),
    4130: (1317740, "outdoors", "utility", "仅室外可寻找附近宝箱", "任务 #618「挑战奈古拉什」"),
    6321: (1292121, "silverpine", "move", "提瑞斯法林地、银松森林、影牙城堡移速 +2%", "影牙城堡 · 席瓦莱恩男爵"),
    6693: (1293199, "barrens", "move", "贫瘠之地、千针石林、剃刀沼泽及高地移速 +3%", "剃刀沼泽 · 卡尔加·刺肋"),
    7506: (8344, "mechanical", "utility", "可尝试控制机械目标，有失败风险", "工程学 · 配方 #9269"),
    10726: (13180, "humanoid", "utility", "可尝试控制人型目标，有失败风险", "工程学 · 配方 #12907"),
    11625: (1300754, "dwarf", "utility", "仅限黑铁矮人，可魅惑 20 秒", "黑石深渊 · 审讯官格斯塔恩"),
    11702: (1300763, "humanoid", "utility", "对人型目标使用剥皮", "黑石深渊 · 格里兹尔"),
    12791: (1300787, "behind", "damage", "从背后触发流血时伤害翻倍", "黑石深渊 · 普拉格"),
    13515: (1299443, "water", "utility", "对水中玩家的昏迷时长翻倍", "斯坦索姆 · 吞咽者拉姆斯登"),
    13544: (1298497, "undead", "heal", "使用附近亡灵尸体恢复生命", "任务 #5384「传令官基尔图诺斯」"),
    18411: (24090, "swim", "move", "小幅提升跑速和游速，同类不叠加", "任务 #7441「普希林和埃斯托尔迪」"),
    18706: (1317285, "duel", "defense", "仅限 The Battle Ring 和 The Maul，受伤 -5%", "古拉巴什竞技场宝箱"),
    19024: (1318318, "duel", "defense", "仅限 The Battle Ring 和 The Maul，受伤 -6%", "任务 #7838「竞技场大师」"),
    19141: (23595, "water", "utility", "在水中或水面可移除全部流血、疾病和中毒", "任务 #7727「熏火龙」"),
    209677: (423298, "swim", "move", "游速 +10%，本季可用性待核", PENDING),
    209678: (423299, "beast", "damage", "物理攻击对野兽伤害 +4，本季可用性待核", PENDING),
    219326: (443278, "humanoid beast dragonkin", "heal", "对人型、野兽或龙类可种下种子，限时击杀后开花", "任务 #81924「守护者的智慧」"),
    224280: (452474, "dragonkin", "damage", "使用后承受龙息，可短暂提高对龙伤害，本季可用性待核", PENDING),
    233490: (1214125, "silithid silithus", "damage", "在希利苏斯对异种虫造成额外伤害，本季可用性待核", PENDING),
    251533: (1309369, "hillsbrad", "move", "银松森林、希尔斯布莱德丘陵移速 +2%", "任务 #92422「拉斯玛尔之怒」"),
    251534: (1309369, "hillsbrad", "move", "银松森林、希尔斯布莱德丘陵移速 +2%", "任务 #92422「拉斯玛尔之怒」"),
    259890: (1265304, "water", "utility", "可水上行走 1 分钟", "任务 #91610「边境冬日渔汛」"),
    260308: (1284734, "swim", "move", "跑速和游速 +5%", "任务 #93269「巅峰邮递」"),
    271217: (1322303, "undead humanoid", "heal", "利用附近人型或亡灵尸体回复生命与资源", "Bjork · NPC #256097"),
    273049: (1292997, "undead", "utility", "使用后 5 分钟杀亡灵经验 +10%", "达拉然城 · Shade of the Archmage"),
    273643: (1292252, "worgen", "utility", "击晕狼人 4 秒", "影牙城堡 · 指挥官斯普林瓦尔"),
    273820: (1292575, "duskwood", "move", "暮色森林移速 +2%", "暴风城监狱 · 迪克斯特·瓦德"),
    274152: (1293306, "swine", "utility", "范围惊骇与沉默猪类 5 秒", "剃刀沼泽 · 鲁古格"),
    275009: (1315972, "ogre", "utility", "使用会自晕，食人魔眩晕 5 秒且返还 50% 冷却", "克罗多克要塞 · Overlord Mugg"),
    276274: (1299351, "water", "utility", "水上行走 5 分钟，攻击或受伤会中断", "荆棘谷 · 贾恩出售"),
    276631: (1300128, "frozen", "damage", "近战对冻结目标额外造成 98 火焰伤害", "制作配方 #1302293"),
    276786: (1309318, "demon", "attack", "对恶魔触发的攻强增益 60 → 120，持续 10 秒", PENDING),
    278203: (1306158, "night", "heal", "夜间治疗上限 22 → 44，法伤上限 7 → 14", HYJAL + "班达拉尔"),
    278211: (1306076, "forest", "move", "森林和草原移速 +5%", HYJAL + "班达拉尔"),
    278216: (1306676, "season", "defense", "格挡反伤的范围和伤害类型随季节变化", HYJAL + "腐朽古树"),
    278217: (1306622, "plant undead", "damage", "触发的自然伤害对植物、亡灵为 3 倍", HYJAL + "腐朽古树"),
    278223: (1306905, "snow", "heal", "雪地治疗上限 +18，法伤上限 +6", PENDING),
    278224: (1306933, "snow", "damage", "冰霜触发在雪地追加 84 火焰伤害", HYJAL + "追踪者静风"),
    278229: (1307315, "undead", "spell", "法术触发的暗影伤害对亡灵为 3 倍", HYJAL + "卡斯里斯"),
    278250: (1306672, "swamp", "heal", "沼泽每 5 秒恢复 30 生命", HYJAL + "腐朽古树"),
    278253: (1306632, "wasteland", "mana", "废土每 5 秒恢复 10 法力", HYJAL + "腐朽古树"),
    278268: (1306699, "mountain", "heal", "山地治疗上限 +18，法伤上限 +6", HYJAL + "迷时军团"),
    278278: (1306786, "beast", "attack", "审判野兽可缩短神圣打击冷却", HYJAL + "希尔维斯翠丝·暮歌"),
    278304: (1308128, "elf", "spell", "法术触发的自然或奥术伤害对精灵为 3 倍", HYJAL + "阿娜拉·寒风"),
    278316: (1306908, "snow", "move", "雪地移速 +3%", HYJAL + "长者敏德雷尔"),
    278433: (1318328, "haunted", "attack", "闹鬼区域攻击强度 36 → 48", HYJAL + "深渊者加拉里斯", 12),
    278440: (1307208, "undead", "attack", "对亡灵施放震击可缩短风暴打击冷却", HYJAL + "深渊者加拉里斯"),
    278450: (1307334, "haunted", "heal", "闹鬼区域治疗上限 +18，法伤上限 +6", HYJAL + "卡斯里斯"),
    278452: (1307760, "bagfull", "attack", "背包全满时力量 +8", PENDING),
    278460: (1307400, "beast", "spell", "对野兽愤怒暴击，虫群持续时间再延长 2 秒", PENDING),
    278461: (1307696, "dragonkin winged", "damage", "对龙类和有翼目标触发的自然伤害为 3 倍", HYJAL + "缚梦者尼苏斯"),
    278476: (1307792, "dragonkin", "heal", "击杀有经验的龙类恢复 235 生命，诸神之鳞 2 件对龙类法伤 +53", PENDING),
    278480: (1308022, "forest", "utility", "森林和草原提高潜行等级", HYJAL + "长者敏德雷尔"),
    278501: (1306900, "under25", "damage", "目标生命低于 25% 时攻击和治疗暴击 +6%", HYJAL + "长者敏德雷尔"),
    278545: (1308023, "day", "heal", "白昼治疗上限 18 → 36，法伤上限 6 → 12", HYJAL + "深渊者加拉里斯"),
    278611: (1308516, "snow", "damage", "雪地暴击增益 1% → 2%", BARROW + "寒嚎"),
    278656: (1308351, "snow", "spell", "雪地法伤与治疗上限 21 → 42", BARROW + "寒嚎", 21),
    278665: (1309191, "casting", "damage", "对正在施法的目标触发奥术伤害为 3 倍", PENDING),
    278915: (1308764, "mountain", "attack", "山地力量 +6", PENDING),
    278920: (1308769, "mountain", "defense", "山地格挡率增益 1% → 2%", BARROW + "阿梅斯拉克斯"),
    278930: (1308816, "water", "damage", "在水中或水面时暴击增益翻倍", BARROW + "悲伤之井"),
    278963: (1308939, "beast", "spell", "对野兽火焰新星伤害使烈焰震击再延长 2 秒", BARROW + "长者纠爪"),
    278969: (1309062, "demon", "attack", "对恶魔撕碎伤害使斜掠再延长 2 秒", PENDING),
    278970: (1309241, "standing", "heal", "站定 5 秒后治疗上限 25 → 50，法伤上限 8 → 16", PENDING),
    278990: (1309320, "demon", "spell", "法术攻击恶魔有机会附加 392 暗影烈焰伤害", PENDING),
    279488: (1308020, "night", "utility", "夜间潜行等级增益翻倍", HYJAL + "荆棘议会"),
    279851: (1319427, "river", "move", "荆棘谷和河林移速 +3%", "任务 #94969"),
    279861: (1319423, "river", "move", "荆棘谷和河林移速 +3%", "任务 #95056"),
    279862: (1310015, "river", "move", "荆棘谷和河林移速 +3%", "任务 #95056"),
    279929: (1319426, "river", "move", "荆棘谷和河林移速 +3%", "任务 #94969"),
    280206: (1307940, "undead demon", "damage", "对亡灵和恶魔触发的神圣伤害为 3 倍", HYJAL + "深渊者加拉里斯"),
    280207: (1308463, "front", "damage", "从正面触发持续暗影伤害时为 3 倍", HYJAL + "荒野之王"),
    280573: (1309322, "demon", "attack", "近战和远程攻击恶魔有机会附加 392 暗影烈焰伤害", PENDING),
    281598: (1311895, "hyjal", "move", "海加尔山移速 +4%", "海加尔山 · 老锈嚎"),
    284699: (1316928, "swim", "utility", "水下闭气时长 +50%", PENDING),
    285089: (1317486, "marshes", "move", "尘泥沼泽及悲伤沼泽移速 +3%", "尘泥沼泽 · 咆哮者杜格斯"),
    286014: (1319256, "umbrinoth", "utility", "对抗 Umbrinoth 时召唤洛伦·拉文洛克助战", PENDING),
    286430: (1320269, "front", "damage", "目标正对你时触发物理伤害翻倍", "Bossman Toof · NPC #264773"),
    287010: (1314065, "mount", "mount", "骑速 +5%，不与同类效果叠加", "克罗多克要塞 · Twilight Outrider", 5),
    289302: (22850, "dragonkin", "attack", "触发增益后对龙类额外增加 36 攻强", PENDING),
}

# The enchant key is the installed item-link enchant ID, never the cast spell
# or the inventory ID of a consumable scroll.
ENCHANTS = {
    7969: (8, 464), 273543: (10, 930), 273472: (16, 249), 273506: (16, 853),
    273507: (16, 854), 273533: (16, 912),
}
SLOT_BY_INVTYPE = {
    1: 1, 2: 2, 3: 3, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 13,
    13: 16, 14: 17, 15: 18, 16: 15, 17: 16, 20: 5, 21: 16, 22: 17, 23: 17,
    25: 18, 26: 18, 28: 18,
}
SLOT_NAMES = {1: "头部", 3: "肩部", 5: "胸部", 7: "腿部", 8: "脚部", 10: "手部"}

# Token drops are noted by slot. Don't guess unconfirmed hands or legs.
TOKENS = {1: "奥妮克希亚", 3: "海加尔峰 · Kathris", 5: "海加尔峰 · The Wild King",
          8: "海加尔峰 · Tracker Stillwind"}
# Each class mask uses 1 << (classID - 1), including the empty death knight slot.
TIER_CLASSES = (128, 8, 256, 4, 1, 1, 16, 16, 2, 2, 2, 64, 64, 64, 1024, 1024, 1024, 1024)
HIT, HASTE, DEF, SPIRIT = "命中 +1%", "攻速与施法速度 +1%", "防御技能 +7", "精神 +10"
HEAL, AVOID = "治疗 +26，法伤 +9", "近战被躲闪、招架率降低 1.2%"
BONUSES = {
    161: ["奥抗 +5", "对人型生物攻强 +15", "背后近战可触发流血", "匕首技能 +1"],
    163: ["暗抗 +10", "对亡灵攻强 +30", "受击可使近战附加神圣伤害，对亡灵为 3 倍", HIT, "低血量受击可获护盾"],
    241: ["全抗性 +10，对龙类法伤上限 +53"],
    261: ["对人型生物攻强 +30", "暴击 +1%，夜间翻倍", "近战可召唤艾斯卡达尔之魂"],
    2098: [HIT, "法术反制冷却 -5 秒", "对元素法伤上限 +21", "强化奥术强化、燃烧及寒冰指"],
    2099: [HIT, "肾击冷却 -3 秒", "对人型生物攻强 +36", "剔骨与死亡印记节省 5 能量"],
    2100: [HIT, "放逐术施法缩短", "对恶魔法伤上限 +21", "生命分流多回 20% 法力"],
    2101: [HASTE, "陷阱冷却 -3 秒", "对野兽攻强 +36", "瞄准射击、多重射击冷却 -1 秒"],
    2102: [HASTE, "破胆怒吼冷却 -30 秒", "对人型生物攻强 +36", "血性狂暴冷却 -30 秒"],
    2103: [DEF, "挑战怒吼冷却 -300 秒", AVOID, "破釜沉舟冷却 -60 秒"],
    2104: [SPIRIT, "防护恐惧结界冷却 -60 秒", HEAL, "苦修与愈合祷言冷却 -1 秒"],
    2105: [HIT, "束缚亡灵时长 +10 秒", "对亡灵法伤上限 +21", "噬灵瘟疫冷却 -60 秒"],
    2106: [HASTE, "制裁之锤冷却 -5 秒", "对亡灵攻强 +36", "审判冷却 -0.5 秒"],
    2107: [SPIRIT, "保护祝福冷却 -30 秒", HEAL, "神圣震击冷却 -1 秒"],
    2108: [DEF, "超度亡灵施法缩短", AVOID, "自律持续时间缩短"],
    2109: [SPIRIT, "增益水、火图腾半径 +10 码", HEAL, "激流冷却 -1 秒"],
    2110: [HASTE, "增益风、地图腾半径 +10 码", "对元素攻强 +36", "风暴打击冷却 -0.5 秒"],
    2111: [HIT, "地缚图腾冷却 -2 秒", "对元素法伤上限 +21", "闪电掌握冷却 -30 秒"],
    2112: [SPIRIT, "复生距离 +15 码，法力消耗减半", HEAL, "迅捷治愈冷却 -3 秒"],
    2113: [DEF, "挑战咆哮冷却 -300 秒", AVOID, "树皮术冷却 -20 秒"],
    2114: [HIT, "自然之握冷却 -3 秒", "对恶魔法伤上限 +21", "虫群时长 +3 秒"],
    2115: [HASTE, "猎豹形态可用休眠", "对恶魔攻强 +36", "变易幻能冷却 -1 秒"],
    2130: ["东、西瘟疫之地骑速 +5%", "近战可触发暗影伤害"],
    2133: ["暗抗 +5", "智力 +10", "低蓝时触发回蓝，闹鬼区域或废土翻倍", "治疗可触发持续回血"],
    2134: ["奥抗 +5", "精神 +10", "法术触发的施法回蓝比例在要塞或城市翻倍", "伤害法术可召唤奥术元素"],
    2135: ["护甲 +100", "防御 +5", "格挡触发的自疗在要塞或城市翻倍", "受击可叠加耐力"],
    2136: ["火抗 +10", "耐力 +15", "剑技能 +1", "近战触发的暴击增益在沼泽翻倍"],
}
# Count, tags, category. A piece alone must never gain a set's effect.
CONDITIONS = {
    161: (3, "humanoid", "attack"), 163: (3, "undead", "attack"),
    261: (2, "humanoid", "attack"),
    2098: (4, "elemental", "spell"), 2099: (4, "humanoid", "attack"),
    2100: (4, "demon", "spell"), 2101: (4, "beast", "attack"),
    2102: (4, "humanoid", "attack"), 2105: (4, "undead", "spell"),
    2106: (4, "undead", "attack"), 2110: (4, "elemental", "attack"),
    2111: (4, "elemental", "spell"), 2114: (4, "demon", "spell"),
    2115: (4, "demon", "attack"), 2130: (2, "mount plague", "mount"),
    2133: (4, "haunted wasteland", "mana"), 2134: (4, "city", "mana"),
    2135: (4, "city", "defense"), 2136: (5, "swamp", "damage"),
}
SET_ROUTES = {
    161: "死亡矿井", 163: "血色修道院", 261: "", 2130: "东瘟疫之地",
    2133: "领主大厅", 2134: "达拉然城", 2135: "克罗多克要塞", 2136: "奥卡兹监狱",
}


def read_local(addons):
    """Read literal records only. Never load or execute an addon as code."""
    records = defaultdict(dict)
    for package in ("ForeverDB", "ForeverDB_Full", "ForeverDB_Locales"):
        directory = addons / package
        if not (directory / (package + ".toc")).is_file():
            raise FileNotFoundError(f"Expected optional build input {directory}")
        for path in sorted(directory.glob(package + "*.lua")):
            section = None
            with path.open(encoding="utf-8-sig") as lines:
                for line in lines:
                    if line.startswith("D."):
                        section = line[2:].partition(" ")[0]
                    if line.startswith(";") and package == "ForeverDB_Locales":
                        match = re.search(r'local t = D.loc\["zhCN"\]\["(\w+)"\]', line)
                        section = "zh_" + match[1] if match else None
                    if section not in {"item", "ieff", "iset", "spell", "area", "npc",
                                       "zh_area", "zh_item", "zh_tset", "zh_npc", "drop"}:
                        continue
                    match = re.match(r"t\[(\d+)\]=(.*)", line)
                    if match:
                        records[section][int(match[1])] = match[2]
    return records


def fields(row):
    return next(csv.reader([row[1:-1]], escapechar="\\"))


def game_name(db, section, key):
    row = db["zh_" + section].get(key)
    if row and row.startswith('"'):
        return json.loads(row)
    base = db[section].get(key)
    if base and base.startswith('{"'):
        return fields(base)[0]
    return None


def item_info(db, item, fallback=None):
    row = fields(db["item"][item])
    record = {"name": game_name(db, "item", item) or fallback}
    if item in ENCHANTS:
        record["slot"], record["enchant"] = ENCHANTS[item]
    else:
        record["slot"] = SLOT_BY_INVTYPE[int(row[6])]
    if row[2].isdigit() and int(row[2]) > 1:
        record["minLevel"] = int(row[2])
    if len(row) > 8 and row[8].isdigit() and int(row[8]) not in (0, 1535, 32767):
        record["classMask"] = int(row[8])
    return record


def single_items(db):
    selected = {**ITEMS, **EXTRA}
    for vendor, rows in (
        ("布蕾安娜·烬风", [(271903, 1318131), (271904, 1316057), (271905, 1316053), (271906, 1318102)]),
        ("克里格·伯桑克", [(272061, 1318124), (272062, 1316051), (272059, 1316055), (272060, 1318129)]),
    ):
        for (item, spell), (kind, text) in zip(rows, [
                ("mana", "每 5 秒回蓝 5 → 15"), ("defense", "全抗性 3 → 8"),
                ("mana", "每 5 秒回蓝 3 → 9"), ("defense", "全抗性 4 → 12")]):
            selected[item] = spell, "forest", kind, text, f"贫瘠之地 · {vendor}出售"
    catalog = {}
    # The effect text shows the active total. Only the extra bonus belongs in
    # the optimizer; the equipped item stats already account for the baseline.
    baseline = {12930: 15, 19120: 14, 270275: 14, 270225: 8, 270276: 8,
                18467: 18, 18471: 18, 18537: 30, 273817: 12, 279863: 11}
    for item, (spell, tags, kind, effect, source, *values) in selected.items():
        if f"{{{spell}," not in db["ieff"][item] or spell not in db["spell"]:
            raise ValueError(f"Recheck item {item} and spell {spell} against the current client")
        entry = item_info(db, item)
        if not entry["name"]:
            entry.update(name=f"待识别装备 #{item}", unknownName=True)
        if source == PENDING:
            source += str(item)
        entry.update(spell=spell, tags=tags.split(), kind=kind, effect=effect, source=source)
        if tags.startswith("mount ") or item == 233490:
            entry["all"] = True
        if values:
            entry["value"] = values[0] - baseline.get(item, 0)
        if not values or item in (282631, 287010) or kind == "mana":
            entry["manual"] = True
        catalog[item] = entry
    # Quest choices and equip limits are separate facts. Check both before
    # adding a pair. https://wuxianwow.com/quest/5213 and Forever items 13209, 19812.
    for item, other in ((13209, 19812), (19812, 13209)):
        catalog[item].update(choiceQuest=5213, choiceWith=other, uniqueGroup="黎明饰品")
    return catalog


# Some hidden items have stat IDs instead of a passive ItemEffect spell.
# These are verified flat *extra* stats. Only count one compatible stat in
# the optimizer. For distinct targets on the same weapon stay manual.
# https://foreverdb.net/item/<id> and
# https://conquestcapped.com/guides/wow-forever/raid-items-special-effects/
# Numeric stats cross-checked by equip slot, source and client stat type.
FLAT = {
    7731: ("undead", "attack", 12, "血色修道院 · 永醒的艾希尔"),
    10573: ("undead", "attack", 15, "剃刀高地 · 区域掉落，可查拍卖行"),
    10805: ("undead", "attack", 15, "阿塔哈卡神庙 · 可悲的奥戈姆"),
    12061: ("dragonkin", "attack", 12, "黑石深渊 · 任务 #4322「冲破牢笼！」"),
    12082: ("dragonkin", "attack", 18, "黑石深渊 · 任务 #4024「烈焰精华」"),
    13017: ("undead", "attack", 33, "世界掉落 · 可查拍卖行"),
    14537: ("undead", "attack", 18, "通灵学院 · 血骨傀儡"),
    18420: ("undead", "attack", 30, "厄运之槌 · 任务 #7462「辛德拉的宝藏」"),
    18758: ("undead", "attack", 21, "通灵学院 · 死亡骑士达克雷尔"),
    228165: ("dragonkin", "attack", 12, "奥妮克希亚的巢穴 · 奥妮克希亚"),
    278209: ("demon", "spell", 18, HYJAL + "班达拉尔"),
    278214: ("elemental", "attack", 30, HYJAL + "班达拉尔"),
    278217: ("elemental", "attack", 30, HYJAL + "腐朽古树"),
    278221: ("undead", "spell", 12, HYJAL + "阿娜拉·寒风"),
    278227: ("elemental", "attack", 21, HYJAL + "Old Gloomlurker"),
    278251: ("elemental", "spell", 16, HYJAL + "腐朽古树"),
    278254: ("undead", "spell", 19, HYJAL + "迷时军团"),
    278260: ("undead", "attack", 9, HYJAL + "迷时军团"),
    278264: ("demon", "attack", 33, HYJAL + "迷时军团"),
    278266: ("demon", "attack", 18, HYJAL + "迷时军团"),
    278390: ("beast", "attack", 15, HYJAL + "追踪者静风"),
    278419: ("elemental", "spell", 35, HYJAL + "Old Gloomlurker"),
    278435: ("undead", "attack", 24, HYJAL + "深渊者加拉里斯"),
    278449: ("undead", "attack", 21, HYJAL + "卡斯里斯"),
    278473: ("dragonkin", "attack", 15, HYJAL + "缚梦者尼苏斯"),
    278504: ("undead", "attack", 42, HYJAL + "深渊者加拉里斯"),
    278511: ("demon", "attack", 30, HYJAL + "腐朽古树"),
    278524: ("demon", "attack", 21, HYJAL + "阿娜拉·寒风"),
    278541: ("humanoid", "spell", 11, HYJAL + "长者敏德雷尔"),
    278555: ("humanoid", "attack", 15, BARROW + "寒嚎"),
    278614: ("giant", "attack", 21, BARROW + "阿梅斯拉克斯"),
    278668: ("beast", "spell", 14, BARROW + "长者纠爪"),
    278918: ("elemental", "attack", 18, BARROW + "阿梅斯拉克斯"),
    278919: ("elemental", "attack", 18, BARROW + "阿梅斯拉克斯"),
    278960: ("beast", "attack", 30, BARROW + "长者纠爪"),
    279864: ("undead", "attack", 6, "任务 #95250「憎恶生物」"),
    279885: ("undead", "attack", 33, "任务 #96078「营火旁的故事」"),
    280206: ("undead", "attack", 33, HYJAL + "深渊者加拉里斯"),
    282778: ("dragonkin", "attack", 12, "奥特兰克山脉 · 纳瑞尔拉萨斯"),
}
# Display labels when the local Item record is redacted. The game supplies
# the actual localized name when available.
REVEALED = {
    278203: "Moonwoven Leggings", 278211: "Grovewalker Treads",
    278217: "Wyr'raendor, the Rotcleaver", 278221: "Eventide Blade",
    278229: "Soulrip Staff", 278250: "Sporebloom Bracers", 278253: "Fallen Grove Sabatons",
    278254: "Footwraps of the Fallen Watch", 278260: "Wraithfang Knives",
    278264: "Vaelorian's Clutches", 278266: "Legionstriders",
    278278: "Libram of the Wild Sky", 278304: "Prism of Duality",
    278390: "Godhunter Grips", 278419: "Old Gloomlurker Eye",
    278435: "Bands of the Abyss", 278449: "Tunic of the Restless",
    278450: "Phantomspeaker Mask", 278460: "Idol of the Wild Court",
    278461: "Secare'alas, Edge of Shattering Skies", 278473: "Sky-Shorn Bracers",
    278476: "Bark of the Scale", 278480: "Foreststalker Treads", 278504: "Gharalis' Nightmare",
    278511: "Kaldorei Resistance Leggings", 278524: "Moon Guard Warhelm",
    278541: "Vest of Unshackled Beasts", 278545: "Dawnbloom Bracers",
    278555: "Deepscar Knucklebreaker", 278611: "Legguards of Bitter Cold",
    278614: "Strataspike", 278656: "Snowrunners", 278668: "The Tangleclaw",
    278918: "Gemcutter's Grips", 278919: "Pulsewalker Boots", 278960: "Crown of the Blackmaw",
    278963: "Totem of Elders", 280206: "Abysswalker Greathammer",
    278214: "Rootbreaker Boots", 278227: "Dreadmire Hatchet", 278251: "Blightbark Hauberk",
}

def add_flat_stats(db, catalog):
    for item, (tag, kind, value, source) in FLAT.items():
        row = catalog.setdefault(item, item_info(db, item))
        unit = "攻强" if kind == "attack" else "法伤"
        effect = f"对{TAGS[tag]}{unit} +{value}"
        if item == 278504:
            effect += "，法伤 +23"
        if "effect" in row:
            effect += "。另有" + row["effect"]
        tags = row.setdefault("tags", [])
        if tag not in tags:
            tags.append(tag)
        if len(tags) == 1 and item != 278504:
            row.pop("manual", None)
            row["value"] = value
        else:
            row["manual"] = True
        row.update(kind=kind, effect=effect, source=source)
        if not row["name"]:
            row.update(name=f"待识别装备 #{item}", unknownName=True)
    for item, name in REVEALED.items():
        if catalog[item].get("unknownName"):
            catalog[item]["name"] = name


def set_data(db, catalog):
    sets = {}
    bonuses_by_id = {key: dict(enumerate(texts, 2)) for key, texts in BONUSES.items()}
    bonuses_by_id[441] = {3: "小幅提高跑速与游速，不与同类叠加"}
    for key in range(533, 537):
        bonuses_by_id[key] = {3: "对亡灵造成的伤害 +2%"}
    for key, bonuses in bonuses_by_id.items():
        row = db["iset"][key]
        parts = re.search(r"items=\{([\d,]+)\}", row)
        items = [int(s) for s in parts[1].split(",")]
        counts = {int(n) for n in re.findall(r"\{(\d+),\d+\}", row.split("items=")[0])}
        if set(bonuses) != counts:
            raise ValueError(f"Set {key} thresholds changed")
        name = game_name(db, "tset", key)
        if not name:
            raise ValueError(f"No Chinese game label for set {key}")
        sets[key] = dict(id=key, name=name, bonuses=bonuses, items=items)
        if key == 441:
            count, tags, kind = 3, "swim", "move"
        elif 533 <= key <= 536:
            count, tags, kind = 3, "undead", "damage"
        elif key in CONDITIONS:
            count, tags, kind = CONDITIONS[key]
        else:
            continue
        for item in items:
            if item in catalog:
                raise ValueError(f"Duplicate scenario {item}")
            meta = item_info(db, item)
            if 2098 <= key <= 2115:
                slot = meta["slot"]
                # Use explicit set + slot labels if Chinese client strings
                # haven't yet been discovered. Don't invent translated names.
                if item not in db["zh_item"]:
                    meta["name"] = name + " · " + SLOT_NAMES[slot]
                meta["classMask"] = TIER_CLASSES[key - 2098]
                token = TOKENS.get(slot)
                route = (token + "令牌" if token else SLOT_NAMES[slot] + "令牌掉落待核")
                route += " · 海加尔山顶找洛伦·拉文洛克兑换"
            elif key == 441:
                route = "制皮 300 · 原始蝙蝠皮系列，开放进度待核"
            elif 533 <= key <= 536:
                how = {5: "末日之影", 9: "笨拙的憎恶", 10: "任务 #9094"}
                route = "天灾入侵 · " + how[meta["slot"]] + "，活动开放后获取"
            elif key == 261:
                route = {18202: HYJAL+"班达拉尔", 18203: HYJAL+"希尔维斯翠丝·暮歌",
                         18204: BARROW+"寒嚎", 18205: "奥妮克希亚的巢穴 · 奥妮克希亚"}[item]
            else:
                npc = int(re.match(r"\{(\d+)", db["drop"][item])[1])
                label = game_name(db, "npc", npc) or f"NPC #{npc}"
                route = " · ".join(part for part in (SET_ROUTES[key], label) if part)
            meta.update(setId=key, pieces=count, tags=tags.split(), kind=kind, manual=True,
                        effect=f"{name} {count} 件：{bonuses[count]}", source=route)
            if key == 261:
                meta["tags"].append("night")
                meta["effect"] += "。3 件夜间暴击增益翻倍"
            if tags.startswith("mount "):
                meta["all"] = True
            catalog[item] = meta
    return sets


def lua(value):
    if isinstance(value, dict):
        def field(k):
            return k if isinstance(k, str) and k.isidentifier() else "[" + lua(k) + "]"
        return "{" + ", ".join(f"{field(k)}={lua(v)}" for k, v in value.items()) + "}"
    if isinstance(value, list):
        return "{" + ", ".join(map(lua, value)) + "}"
    if value is None:
        raise ValueError("Missing catalog fact")
    return json.dumps(value, ensure_ascii=False)


# Historical variants can exist in client tables while being unobtainable
# on the live realm. Keep those references manual and label them explicitly.
VARIANT_EFFECTS = {
    15600: ("dwarf", "攻击矮人时额外攻击触发率提高"),
    422746: ("murloc", "击杀鱼人可收集灵魂"),
    435869: ("troll", "在荆棘谷偷窃巨魔时有额外发现"),
    11789: ("swim", "水下闭气时长 +50%"),
    24090: ("swim", "跑速与游速小幅提高，不与同类叠加"),
    12766: ("troll", "毒云对巨魔伤害翻倍"),
    21951: ("earth golem titan", "攻击土元素、魔像、泰坦造物时触发回蓝增加"),
    3742: ("watermob", "对水生目标触发伤害翻倍"),
    461120: ("water", "可水上行走 10 分钟"),
    16414: ("undead", "对亡灵触发伤害翻倍"),
    15604: ("mountain", "山地使用回蓝翻倍"),
    15494: ("orc", "对兽人触发额外攻击的概率翻倍"),
    1214125: ("silithid silithus", "在希利苏斯对异种虫造成额外伤害"),
    1214143: ("silithid silithus", "在希利苏斯对异种虫造成额外远程伤害"),
    461289: ("demonfall", "可抵御屠魔峡谷附近的幻象"),
    446092: ("psychic", "抵御特定精神攻击"),
    446579: ("nightmare", "仅梦魇区域，近战可获攻速和攻强"),
    446545: ("nightmare", "仅梦魇区域，治疗法术可提高治疗量"),
    446592: ("nightmare", "仅梦魇区域，近战和法术可提高法伤"),
    446518: ("nightmare", "仅梦魇区域，伤害法术可提高施法速度"),
    446620: ("nightmare", "仅梦魇区域，近战和远程可提高攻强"),
    446570: ("nightmare", "仅梦魇区域，伤害法术可提高法伤和躲闪"),
}


def equip_slots(db):
    slots = {}
    for item, raw in db["item"].items():
        item_fields = fields(raw)
        if len(item_fields) > 6 and item_fields[6].isdigit():
            inv = int(item_fields[6])
            # Include the shirt, tabard, bag and ammo categories indexed by
            # World.lua in the audit even though they aren't outfit targets.
            if 1 <= inv <= 28:
                slots[item] = inv
    return slots


def spell_links(db, slots):
    for item in slots:
        for key in re.findall(r"\{(\d+),", db["ieff"].get(item, "")):
            yield item, int(key)


def add_variants(db, catalog):
    for item, spell in spell_links(db, equip_slots(db)):
        if not (200000 <= item < 245000 and spell in VARIANT_EFFECTS) or item in catalog:
            continue
        tags, effect = VARIANT_EFFECTS[spell]
        row = item_info(db, item)
        if not row["name"]:
            row.update(name=f"待核装备 #{item}", unknownName=True)
        row.update(tags=tags.split(), kind="utility", spell=spell, manual=True,
                   effect=effect, source=f"历史版本记录 · 无限服可用性待核 #{item}")
        if tags == "silithid silithus":
            row["all"] = True
        catalog[item] = row


# This is an audit of observed equipment links, not an assertion that every
# client record drops on Forever. Include records with redacted English names.
CONDITIONAL = re.compile(
    r'\b(?:areas?|biomes?|wasteland|desert|cavernous|underground|mountainous|lava|strongholds?|cities|'
    r'haunted|grasslands?|swamps?|marsh|volcanic|snowy|night|day|outdoors?|underwater|swim(?:ming)?|'
    r'mount(?:ed)? speed|while mounted|in water|on water|water breathing|plants?|dragonkin|undead|'
    r'elementals?|beasts?|mechanical|demons?|humanoids?|giants?|golems?|titan-forged|orcs?|ogres?|'
    r'gnomes?|dwar(?:ves|f)|trolls?|serpentine|naga|murlocs?|wolves|furbolgs?|worgen|satyrs?|swine|'
    r'dinosaurs?|aquatic|elves|winged|silithid|twice|doubled|tripled|times as|battleground|'
    r'against (?!you\b|them\b)|Warsong Gulch|The Maul|Umbrinoth|fire elemental|season)\b|'
    r'(?-i:movement speed (?:increased )?by \d+% in [A-Z])', re.I)

# E.g. a summoned mechanical pet, a Lava Burst class rune, an AoE radius or
# double threat is not a situational bonus against a creature or in a biome.
NOT_SCENARIO = {4073, 23075, 1294255, 26789, 30167, 410095, 423300, 469221, 467459, 468540,
                470105, 1213813, 1214214, 1213816, 1214302, 1219083, 1231604, 1234326, 1230944}
UNCONFIRMED = {1472: "deprecated", 3278: "test sword", 20147: "unnamed composite test trinket"}


def audit(db, catalog):
    slots = equip_slots(db)
    links = list(spell_links(db, slots))
    hits, reviewed, ignored, unidentified = set(), set(), set(), set()
    primary = aura_only = missing = 0
    for item, spell in links:
        row = db["spell"].get(spell)
        if not row:
            missing += 1
            continue
        desc = re.search(r'(?<!\w)d="([^"]+)"', row)
        aura = re.search(r'(?<!\w)ad="([^"]+)"', row)
        if desc:
            primary += 1
        elif aura:
            aura_only += 1
        if not any(m and CONDITIONAL.search(m[1]) for m in (desc, aura)):
            continue
        hits.add(item)
        if item in catalog:
            reviewed.add(item)
        elif spell in NOT_SCENARIO:
            ignored.add(item)
        else:
            unidentified.add(item)

    print(f'Client rows {len(db["item"])}, equipment records {len(slots)}, '
          f'outfit slots {sum(v in SLOT_BY_INVTYPE for v in slots.values())}, '
          f'items with spell links {len({item for item, _ in links})}, total links {len(links)}')
    print(f'Links: {primary} descriptions, {aura_only} aura-only, {missing} missing spell, '
          f'{len(links) - primary - aura_only - missing} without descriptive text')
    print(f'Keyword candidates {len(hits)} item IDs, indexed {len(reviewed)}, '
          f'not scenario {len(ignored)}, unconfirmed {len(unidentified)}')
    print("Unconfirmed IDs:", sorted(unidentified))
    print("Unreviewed candidates:", sorted(unidentified - UNCONFIRMED.keys()))
    print("Entries requiring source or availability verification:",
          sorted(i for i, row in catalog.items() if "待核" in row["source"]))
    print("Items with a source hint but a redacted item name:",
          sorted(i for i, r in catalog.items() if "待" in r["name"] and "待核" not in r["source"]))
    if unidentified - UNCONFIRMED.keys():
        raise ValueError("Unreviewed client spell candidates; check the current season first")


def build(db, run_audit=False):
    catalog = single_items(db)
    add_variants(db, catalog)
    add_flat_stats(db, catalog)
    sets = set_data(db, catalog)
    if run_audit:
        audit(db, catalog)
    for key, row in catalog.items():
        if not row["name"] or not row["source"] or not set(row["tags"]) <= TAGS.keys():
            raise ValueError(f"Incomplete item {key}")
    zones = {}
    for tag, ids in AREAS.items():
        labels = []
        for area in ids:
            labels.extend((game_name(db, "area", area), fields(db["area"][area])[0]))
        zones[tag] = list(dict.fromkeys(labels))
    lines = [
        "-- Generated by tools/build_scenario_catalog.py for Forever 1.60.1.",
        "-- Curated game facts; class/set/area labels from Blizzard client data.",
        "-- Sources and item/spell/NPC lookups are documented in the generator.",
        "-- value = incremental stat while active. manual = guide only.",
        "local S = AllSetCore.Scenarios",
        "",
    ]

    def table(name, mapping):
        lines.append("S." + name + " = {")
        for k, v in mapping.items():
            lines.append(f"    [{lua(k)}] = {lua(v)},")
        lines.extend(("}", ""))

    table("Tags", TAGS)
    table("Zones", zones)
    table("BossIDs", {boss: tags.split() for boss, tags in BOSSES.items()})
    lines.append("S.Bosses = {}")
    for boss in BOSSES:
        names = [BOSS_NAMES.get(boss) or game_name(db, "npc", boss)]
        if db["npc"].get(boss, "").startswith('{"'):
            names.append(fields(db["npc"][boss])[0])
        for name in dict.fromkeys(names):
            lines.append(f"S.Bosses[{lua(name)}] = S.BossIDs[{boss}]")
    lines.append("")
    table("Catalog", dict(sorted(catalog.items())))
    table("SetByID", sets)
    lines.extend((
        "S.Sets = {}",
        "for _, set in pairs(S.SetByID) do",
        "    for _, id in ipairs(set.items) do S.Sets[id] = set end",
        "end",
        "",
    ))
    print(f"{len(catalog)} items, {len(sets)} sets, {len(BOSSES)} NPCs,"
          f" {len(set().union(*AREAS.values()))} named areas")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    default = next((p / "Interface" / "AddOns" for p in ROOT.parents
                    if (p / "Interface" / "AddOns" / "ForeverDB").is_dir()), None)
    parser.add_argument("--addons", type=Path, default=default)
    parser.add_argument("--check", action="store_true", help="fail if Catalog.lua differs")
    parser.add_argument("--audit", action="store_true", help="report all equipment spell links and coverage")
    args = parser.parse_args()
    if not args.addons:
        parser.error("Supply --addons pointing to your local Forever Interface/AddOns")
    content = build(read_local(args.addons), args.audit)
    if args.check:
        if OUTPUT.read_text(encoding="utf-8") != content:
            raise SystemExit("Outdated Catalog.lua")
    else:
        OUTPUT.write_bytes(content.encode("utf-8"))


if __name__ == "__main__":
    main()
