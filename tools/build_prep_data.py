#!/usr/bin/env python3
"""
Builds Interface/AddOns/AllSet/Data_Prep.lua from verified
WoW Forever (Interface 16001) local databases:
  - FojjiCore_BiS/EnchantData.lua  (Wowhead Forever class guides + WoWSims Forever 1.0.23)
  - FojjiCore_BiS/SimsSets.lua     (WoWSims Forever 1.0.23 pre-raid sets)
  - DungeonsForeverProf/Data/Recipes/enchanting.lua (exact Forever spell -> reagents)
  - DungeonsForeverProf/Data/Entities.lua (exact bindType BoP flags & icons)
  - DungeonsForeverProf/Data/Locales/zhCN.lua (official Forever zhCN item/spell names)
"""
import re
from pathlib import Path

ADDONS_DIR = Path(r"d:\World of Warcraft\_forever_\Interface\AddOns")
OUT_LUA = Path(__file__).resolve().parents[1] / "Data_Prep.lua"

# ---------------------------------------------------------------------------
# 1. Load DungeonsForeverProf zhCN names + Entities bindType + Enchanting recipes
# ---------------------------------------------------------------------------
zh_text = (ADDONS_DIR / "DungeonsForeverProf" / "Data" / "Locales" / "zhCN.lua").read_text(encoding="utf-8", errors="replace")
ent_text = (ADDONS_DIR / "DungeonsForeverProf" / "Data" / "Entities.lua").read_text(encoding="utf-8", errors="replace")
ench_text = (ADDONS_DIR / "DungeonsForeverProf" / "Data" / "Recipes" / "enchanting.lua").read_text(encoding="utf-8", errors="replace")
fojji_ed = (ADDONS_DIR / "FojjiCore_BiS" / "EnchantData.lua").read_text(encoding="utf-8", errors="replace")

def parse_zh_section(text, key):
    m = re.search(rf'^  {key} = \{{\n(.*?)\n  \}},', text, re.S | re.M)
    out = {}
    if m:
        for line in m.group(1).splitlines():
            m1 = re.match(r'\s*\[(\d+)\] = "([^"]*)"', line)
            # Some entries in the zhCN export still contain the enUS title.
            if m1 and re.search(r"[\u3400-\u9fff]", m1.group(2)):
                out[int(m1.group(1))] = m1.group(2)
    return out

zh_item = parse_zh_section(zh_text, "item")
zh_spell = parse_zh_section(zh_text, "spell")

bind_map = {}
for m in re.finditer(r'\[(\d+)\] = \{[^}]*bindType = (\d+)', ent_text):
    bind_map[int(m.group(1))] = int(m.group(2))

df_reagents = {}
for m in re.finditer(r'\[(\d+)\] = \{(.*?)\n      \},', ench_text, re.S):
    sid = int(m.group(1))
    body = m.group(2)
    if 'outputKind = "enchant"' not in body:
        continue
    rm = re.search(r'reagents = \{(.*?)\n        \},', body, re.S)
    rgs = []
    if rm:
        for r in re.finditer(r'count = (\d+),\s*itemID = (\d+)', rm.group(1)):
            iid, cnt = int(r.group(2)), int(r.group(1))
            rgs.append((iid, cnt, bind_map.get(iid, 0) == 1))
    df_reagents[sid] = rgs

# Parse FojjiCore_BiS EnchantRows flexibly (5 to 9 fields)
def parse_lua_row_fields(line):
    line = line.strip()
    if not line.startswith("{") or not line.endswith("},"):
        return None
    inner = line[1:-2]
    fields = []
    cur = []
    in_str = False
    for ch in inner:
        if ch == '"':
            in_str = not in_str
            cur.append(ch)
        elif ch == ',' and not in_str:
            fields.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
    fields.append("".join(cur).strip())
    parsed = []
    for f in fields:
        if f.startswith('"') and f.endswith('"'):
            parsed.append(f[1:-1])
        else:
            try:
                parsed.append(int(f))
            except ValueError:
                parsed.append(f)
    return parsed

fojji_rows = {}
for line in fojji_ed.splitlines():
    f = parse_lua_row_fields(line)
    if f and len(f) >= 5 and isinstance(f[0], int) and isinstance(f[1], int):
        fojji_rows[f[1]] = {
            "effect": f[0],
            "spell": f[1],
            "en": f[2],
            "slots": f[3],
            "stats": f[4],
            "text": f[5] if len(f) > 5 else "",
            "src": f[6] if len(f) > 6 else "",
            "item": f[7] if len(f) > 7 and isinstance(f[7], int) else 0,
            "notes": f[8] if len(f) > 8 else "",
        }

# Localized fallback item names for quest/libram/consumable items not in DungeonsForeverProf zhCN
EXTRA_ZH_ITEMS = {
    18332: "急速圣典",
    18333: "专注圣典",
    18334: "防护圣典",
    18335: "原始黑钻石",
    11732: "沉思圣典",
    11733: "体质圣典",
    11734: "韧性圣典",
    11736: "坚韧圣典",
    11737: "贪婪圣典",
    11754: "黑钻石",
    11751: "燃烧精华",
    11753: "卡加尔之眼",
    11567: "尖刺水晶",
    11951: "鞭根块茎",
    11952: "夜龙之息",
    11564: "防御水晶",
    11563: "精神水晶",
    11752: "受难者的黑血",
    12217: "龙息红椒",
    12450: "魂能之速",
    12455: "魂能之灰",
    12457: "魂能之寒",
    13180: "斯坦索姆圣水",
    8529: "诺格弗格药剂",
    18269: "戈多克绿酒",
    8410: "土狼兴奋剂",
    8411: "肺片鸡尾酒",
    8412: "厚甲蝎药粉",
    8423: "脑皮层混合饮料",
    8424: "砂囊口香糖",
    20079: "赞扎之魂",
    20080: "赞扎之光",
    20081: "赞扎之速",
    10305: "保护卷轴 IV",
    10306: "精神卷轴 IV",
    10307: "耐力卷轴 IV",
    10308: "智力卷轴 IV",
    10309: "敏捷卷轴 IV",
    10310: "力量卷轴 IV",
    277500: "强效烈焰注入卷轴",
    277501: "强效寒冰注入卷轴",
    277502: "精确注入卷轴",
    277503: "破法注入卷轴",
    13460: "强效神圣防护药水",
    21151: "黑标美味朗姆酒",
    18284: "克雷格的烈酒",
    13813: "神圣太阳果汁",
    23122: "神圣磨刀石",
    23123: "神圣巫师之油",
    20750: "巫师之油",
    20746: "次级巫师之油",
    20747: "次级法力之油",
    241650: "特效褪色的治疗药水",
    260814: "安全型号灵巧炸药",
    260816: "简易投掷瑟银手榴弹",
    20520: "黑暗符文",
    12662: "恶魔符文",
    7676: "菊花茶",
    10646: "地精工兵炸药",
    15993: "瑟银手榴弹",
    16040: "奥术炸弹",
    18641: "致密炸弹",
    13446: "特效治疗药水",
    5634: "自由行动药水",
    12451: "魂能之力",
    12460: "魂能之击",
    12820: "冬泉火酒",
    13810: "神圣太阳果",
    18169: "黎明火焰衬肩",
    18170: "黎明冰霜衬肩",
    18171: "黎明奥术衬肩",
    18172: "黎明自然衬肩",
    18173: "黎明暗影衬肩",
    18182: "黎明多彩衬肩",
    19782: "力量之兆",
    19783: "调和圣印",
    19784: "死亡拥抱",
    19785: "猎鹰召唤",
    19786: "巫毒警觉",
    19787: "洞察之兆",
    19788: "巫毒妖术",
    19789: "预言光环",
    19790: "万物之灵的爱抚",
    20076: "赞达拉魔精徽记",
    20077: "赞达拉力量徽记",
    20078: "赞达拉宁静徽记",
    23545: "天灾威能",
    23547: "天灾坚韧",
    23548: "天灾力量",
    23549: "天灾强固",
}

EXTRA_ZH_SPELLS = {
    # Forever zh-Hans recipe index, matched by spell ID (formula items 249525, 249526, 249523):
    # https://wowforevertalent.com/zh-hans/professions/enchanting/
    1248607: "附魔双手武器 - 强效法术能量",
    1248636: "附魔双手武器 - 强效治疗能量",
    1248668: "附魔双手武器 - 力量",
    22840: "急速秘药",
    22844: "专注秘药",
    22846: "防护秘药",
    15340: "沉思次级秘药",
    15389: "体质次级秘药",
    15391: "坚韧次级秘药 (+125护甲)",
    15394: "韧性次级秘药 (+20火抗)",
    15397: "贪婪次级秘药 (+8力量)",
    15400: "贪婪次级秘药 (+8耐力)",
    15402: "贪婪次级秘药 (+8敏捷)",
    15404: "贪婪次级秘药 (+8智力)",
    15406: "贪婪次级秘药 (+8精神)",
    28161: "野蛮护卫 (+10自然抗)",
    28163: "寒冰护卫 (+10冰抗)",
    28165: "暗影护卫 (+10暗抗)",
    22593: "黎明火焰衬肩",
    22594: "黎明冰霜衬肩",
    22596: "黎明暗影衬肩",
    22597: "黎明自然衬肩",
    22598: "黎明奥术衬肩",
    22599: "黎明多彩衬肩",
    24149: "力量之兆 (ZG战)",
    24160: "调和圣印 (ZG骑)",
    24161: "死亡拥抱 (ZG贼)",
    24162: "猎鹰召唤 (ZG猎)",
    24163: "巫毒警觉 (ZG萨)",
    24164: "洞察之兆 (ZG法)",
    24165: "巫毒妖术 (ZG术)",
    24167: "预言光环 (ZG牧)",
    24168: "万物之灵的爱抚 (ZG德)",
    24420: "赞达拉宁静徽记",
    24421: "赞达拉魔精徽记",
    24422: "赞达拉力量徽记",
    29467: "天灾威能 (NAXX)",
    29475: "天灾坚韧 (NAXX)",
    29480: "天灾强固 (NAXX)",
    29483: "天灾力量 (NAXX)",
    7218: "铁质平衡锤",
    7220: "钢质武器链",
    9783: "秘银马刺",
    12460: "狙击瞄准镜",
    16623: "瑟银盾刺",
    19057: "毛皮护甲片",
    22725: "熔火护甲片",
    22779: "比兹尼克247x128精确瞄准镜",
    1254770: "秘法毛皮护甲片",
    1254772: "力效毛皮护甲片",
    1306907: "蛮皮护甲片",
    1307050: "安全型超级精确瞄准镜",
}

# Arcanum quest materials (tradable + BoP flagged clearly)
QUEST_MATS = {
    22840: [(18332, 1, False), (18335, 1, False), (14344, 2, False), (12938, 2, True)],
    22844: [(18333, 1, False), (18335, 1, False), (14344, 4, False), (12753, 2, True)],
    22846: [(18334, 1, False), (18335, 1, False), (14344, 2, False), (12735, 1, True)],
    15389: [(11733, 1, False), (11754, 1, False), (8411, 1, True), (11952, 4, True)],
    15391: [(11736, 1, False), (11754, 1, False), (11567, 4, True), (11753, 1, True)],
    15394: [(11734, 1, False), (11754, 1, False), (11567, 4, True), (11751, 1, True)],
    15340: [(11732, 1, False), (11754, 1, False), (18269, 1, False), (11752, 1, True)],
    15397: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11564, 4, True)],
    15400: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11564, 4, True)],
    15402: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11564, 4, True)],
    15404: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11564, 4, True)],
    15406: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11564, 4, True)],
}

QUEST_HINTS = {
    22840: "厄运之槌图书馆任务兑换（急速圣典）",
    22844: "厄运之槌图书馆任务兑换（专注圣典）",
    22846: "厄运之槌图书馆任务兑换（防护圣典）",
    15389: "燃烧平原马瑟迪斯任务兑换（需另付30G）",
    15391: "燃烧平原马瑟迪斯任务兑换（坚韧圣典，+125护甲）",
    15394: "燃烧平原马瑟迪斯任务兑换（韧性圣典，+20火抗）",
    15340: "燃烧平原马瑟迪斯任务兑换（需另付30G）",
    15397: "燃烧平原马瑟迪斯任务兑换（需另付30G）",
    15400: "燃烧平原马瑟迪斯任务兑换（需另付30G）",
    15402: "燃烧平原马瑟迪斯任务兑换（需另付30G）",
    15404: "燃烧平原马瑟迪斯任务兑换（需另付30G）",
    15406: "燃烧平原马瑟迪斯任务兑换（需另付30G）",
    22593: "银色黎明尊敬声望兑换",
    22594: "银色黎明尊敬声望兑换",
    22596: "银色黎明尊敬声望兑换",
    22597: "银色黎明尊敬声望兑换",
    22598: "银色黎明尊敬声望兑换",
    22599: "银色黎明崇拜声望兑换",
    28161: "塞纳里奥议会抗性护卫任务兑换",
    28163: "银色黎明冰抗护卫任务兑换",
    28165: "银色黎明暗抗护卫任务兑换",
}

STAT_CN = {
    "STR": "力量", "AGI": "敏捷", "STA": "耐力", "INT": "智力", "SPI": "精神",
    "AP": "攻强", "RAP": "远程攻强", "SP": "法伤", "HEAL": "治疗",
    "SP_FIRE": "火伤", "SP_FROST": "冰伤", "SP_SHADOW": "暗伤",
    "SP_NATURE": "自然伤", "SP_ARCANE": "奥伤", "SP_HOLY": "神圣伤",
    "HIT": "%命中", "CRIT": "%暴击", "HASTE": "%急速", "ATKSPEED": "%攻速",
    "DEF": "防御", "DODGE": "%躲闪", "BLOCK": "%格挡", "BLOCKVAL": "格挡值",
    "ARMOR": "护甲", "MP5": "回蓝/5秒", "WDMG": "武器伤害",
    "HEALTH": "生命", "MANA": "法力",
    "FIRE": "火抗", "FROST": "冰抗", "SHADOW": "暗抗", "NATURE": "自然抗", "ARCANE": "奥抗",
}

EFFECT_TEXT_CN = {
    "Crusader": "十字军触发 (+100力量并回血)",
    "Subtlety": "威胁值 -2%",
    "Threat +2%": "威胁值 +2%",
    "Minor Speed Increase": "移动速度略微提升",
    "Speed Increase": "移动速度提升 (无限服新附魔)",
    "Insight": "洞察触发 (施法概率回蓝)",
    "Revelation": "启示触发 (施法概率增伤)",
    "Recovery": "恢复触发 (受击概率回血/减伤)",
    "Absorption": "吸收伤害触发",
    "Thorium Spike (20-30)": "格挡反伤 20-30",
    "Immune to Disarm": "免疫缴械",
    "Mithril Spurs": "骑乘速度 +4%",
}

def format_stats_cn(stats_str, text_str):
    if stats_str:
        # Check for All Stats / All Resist shortcuts
        kv = {}
        for k, v in re.findall(r'([A-Z0-9_]+)=(-?[\d.]+)', stats_str):
            kv[k] = v
        if all(k in kv for k in ("STR", "AGI", "STA", "INT", "SPI")) and len({kv[k] for k in ("STR", "AGI", "STA", "INT", "SPI")}) == 1:
            return f"+{kv['STR']} 全属性"
        if all(k in kv for k in ("FIRE", "NATURE", "FROST", "SHADOW", "ARCANE")) and len({kv[k] for k in ("FIRE", "NATURE", "FROST", "SHADOW", "ARCANE")}) == 1:
            return f"+{kv['FIRE']} 全抗性"
        parts = []
        skip_rap = ("AP" in kv and "RAP" in kv and kv["AP"] == kv["RAP"])
        for k, v in kv.items():
            if skip_rap and k == "RAP":
                continue
            lbl = STAT_CN.get(k, k)
            if lbl.startswith("%"):
                parts.append(f"+{v}{lbl}")
            else:
                parts.append(f"+{v}{lbl}")
        return " ".join(parts)
    if text_str:
        return EFFECT_TEXT_CN.get(text_str, text_str)
    return ""

# Curated list of all endgame P1 & P2 enchant spells to include in ENCHANT_DB
CURATED_SPELLS = [
    # Head / Legs Arcanums (P1 + Resistance Guards)
    22840, 22844, 22846, 15389, 15391, 15394, 15340, 15397, 15400, 15402, 15404, 15406,
    28161, 28163, 28165,
    # Head / Legs ZG (P2)
    24149, 24160, 24161, 24162, 24163, 24164, 24165, 24167, 24168,
    # Neck (Forever new P1!)
    1249019, 1249059, 1249057, 1249058, 1249060,
    # Shoulders (P1 Argent Dawn + P2 ZG/NAXX)
    22599, 22596, 22593, 22594, 22597, 22598,
    24420, 24421, 24422, 29467, 29475, 29480, 29483,
    # Back (incl. Greater Fire / Nature Resistance)
    1219587, 25084, 25086, 20015, 20014, 13882, 13522, 25081, 25082,
    # Chest
    20025, 20026, 20028, 1249071, 13941,
    # Wrist
    20010, 20011, 1248599, 1220624, 1248661, 1248665, 23802, 23801, 20008, 20009, 13945,
    # Hands
    1248640, 20013, 25080, 20012, 13948, 1213622, 1213626, 1248645, 25073, 25074, 25078, 25079, 25072,
    # Feet
    20023, 1328948, 13890, 20020, 20024, 9783,
    # Weapons (1H & 2H)
    20034, 23799, 23800, 27837, 1248668, 20030, 20031, 7218, 7220,
    1219580, 1248607, 1248636, 1248805, 1248757, 1248760, 23803, 23804, 20035, 20036, 22749, 22750,
    # Off-Hand & Shield (Forever new!)
    1219579, 1219577, 1219578, 1219581, 1220623, 20017, 20016, 16623, 13689,
    # Armor Kits (Chest/Hands/Legs/Feet - direct AH items!)
    1254770, 1254772, 19057, 1306907, 22725,
    # Ranged Scopes (direct AH items!)
    12460, 1307050, 22779,
]

# ---------------------------------------------------------------------------
# 2. All 28 Specs Enchant Guide (Wowhead Forever primary + WoWSims Forever 1.0.23)
# Format per slot: list of spellIDs in priority order (P1 first; P2 appended if relevant).
# Weapon slots carry BOTH 2H and 1H choices so engine auto-picks matching equipped weapon!
# ---------------------------------------------------------------------------
SPEC_ENCHANTS = {
    # === WARRIOR ===
    "WARRIOR:arms": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [22840, 15397, 24149],
            "neck":     [1249019, 1249059],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [20010, 1248599],
            "hands":    [1248640, 20013, 13948],
            "legs":     [22840, 15397, 1254772, 24149],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [20034, 1248668, 20030, 7218],
            "offhand":  [20034, 23799],
            "ranged":   [12460, 1307050],
        },
    },
    "WARRIOR:fury": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [22840, 15397, 24149],
            "neck":     [1249019, 1249059],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [20010, 1248599],
            "hands":    [1248640, 20013, 13948],
            "legs":     [22840, 15397, 1254772, 24149],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [20034, 23799, 1248668],
            "offhand":  [20034, 23799, 23800],
            "ranged":   [12460, 1307050],
        },
    },
    "WARRIOR:protection": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [15389, 22846, 15391, 15394, 22840, 24149],
            "neck":     [1249060, 1249059, 1249019],
            "shoulder": [22599, 29480, 24422],
            "back":     [25086, 20015, 1219587, 25081, 25082],
            "chest":    [20026, 20025, 1306907, 1249071],
            "wrist":    [20011, 1248665, 20010],
            "hands":    [20013, 1248640, 25080, 1306907, 25072],
            "legs":     [15389, 1306907, 22846, 15391, 15394, 24149],
            "feet":     [20020, 1328948, 20023, 1306907],
            "mainhand": [20034, 1248760, 23800, 23799],
            "offhand":  [1219581, 20017, 16623, 1220623],
            "ranged":   [12460, 1307050],
        },
    },
    # === PALADIN ===
    "PALADIN:holy": {
        "source": "Wowhead / 无限服推荐",
        "slots": {
            "head":     [22844, 15404, 24160],
            "neck":     [1249058, 1249057],
            "shoulder": [22599, 24420, 29475],
            "back":     [25084, 20014],
            "chest":    [20028, 20025, 1254770],
            "wrist":    [23802, 1248661, 23801],
            "hands":    [1254770, 25079],
            "legs":     [22844, 15404, 1254770, 24160],
            "feet":     [1328948, 13890, 1254770],
            "mainhand": [1248757, 23804, 1248636, 22750],
            "offhand":  [1220623, 1219579, 1219577, 1219581],
            "ranged":   [],
        },
    },
    "PALADIN:protection": {
        "source": "Wowhead / 无限服推荐",
        "slots": {
            "head":     [15389, 22846, 22844, 24160],
            "neck":     [1249060, 1249057],
            "shoulder": [22599, 29480, 24421],
            "back":     [25086, 20015, 20014],
            "chest":    [20026, 20025, 1306907, 1249071],
            "wrist":    [20011, 1248665, 1220624],
            "hands":    [1306907, 1213622, 25072],
            "legs":     [15389, 1306907, 22846, 24160],
            "feet":     [20020, 1328948, 1306907],
            "mainhand": [1248760, 1248805, 20034, 22749],
            "offhand":  [1219581, 16623, 20017, 1220623],
            "ranged":   [],
        },
    },
    "PALADIN:retribution": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22840, 15397, 24160],
            "neck":     [1249057, 1249019],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1220624, 20010],
            "hands":    [1213622, 13948, 20013, 1248640],
            "legs":     [22840, 15397, 1254772, 24160],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [20034, 1219580, 7218, 1248668],
            "offhand":  [],
            "ranged":   [],
        },
    },
    # === HUNTER ===
    "HUNTER:beastmastery": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22840, 15402, 24162],
            "neck":     [1249059],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1248599, 20010],
            "hands":    [20012, 25080, 13948],
            "legs":     [22840, 15402, 1254772, 24162],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [27837, 23800],
            "offhand":  [23800],
            "ranged":   [12460, 1307050, 22779],
        },
    },
    "HUNTER:marksmanship": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [15402, 22840, 24162],
            "neck":     [1249059],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1248599],
            "hands":    [20012, 25080],
            "legs":     [15402, 22840, 1254772, 24162],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [27837, 23800],
            "offhand":  [23800],
            "ranged":   [12460, 1307050, 22779],
        },
    },
    "HUNTER:survival": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22840, 15402, 24162],
            "neck":     [1249059],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1248599],
            "hands":    [13948, 20012, 25080],
            "legs":     [22840, 15402, 1254772, 24162],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [27837, 23800],
            "offhand":  [23800],
            "ranged":   [12460, 1307050, 22779],
        },
    },
    # === ROGUE ===
    "ROGUE:assassination": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [15402, 22840, 24161],
            "neck":     [1249059, 1249019],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1248599, 20010],
            "hands":    [20012, 25080, 13948],
            "legs":     [15402, 22840, 1254772, 24161],
            "feet":     [1328948, 20023, 13890],
            "mainhand": [20034, 23800, 20031],
            "offhand":  [20034, 23800],
            "ranged":   [12460, 1307050],
        },
    },
    "ROGUE:combat": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [15402, 22840, 24161],
            "neck":     [1249059, 1249019],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1248599, 20010],
            "hands":    [20012, 25080, 13948],
            "legs":     [15402, 22840, 1254772, 24161],
            "feet":     [1328948, 20023, 13890],
            "mainhand": [20034, 23800, 20031],
            "offhand":  [20034, 23800],
            "ranged":   [12460, 1307050],
        },
    },
    "ROGUE:subtlety": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [15402, 22840, 24161],
            "neck":     [1249059, 1249019],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1248599, 20010],
            "hands":    [20012, 25080, 13948],
            "legs":     [15402, 22840, 1254772, 24161],
            "feet":     [1328948, 20023, 13890],
            "mainhand": [20034, 23800, 20031],
            "offhand":  [20034, 23800],
            "ranged":   [12460, 1307050],
        },
    },
    # === PRIEST ===
    "PRIEST:discipline": {
        "source": "Wowhead / 无限服推荐",
        "slots": {
            "head":     [22844, 15406, 24167],
            "neck":     [1249058, 1249057],
            "shoulder": [22599, 24420, 29475],
            "back":     [25084, 20014],
            "chest":    [20025, 20028, 1254770],
            "wrist":    [23802, 23801, 1248661],
            "hands":    [1254770, 25079],
            "legs":     [22844, 15406, 1254770, 24167],
            "feet":     [1328948, 13890, 1254770],
            "mainhand": [1248636, 1248757, 23803, 22750],
            "offhand":  [1219579, 1219578, 1219577],
            "ranged":   [],
        },
    },
    "PRIEST:holy": {
        "source": "Wowhead / 无限服推荐",
        "slots": {
            "head":     [22844, 15406, 24167],
            "neck":     [1249058, 1249057],
            "shoulder": [22599, 24420, 29475],
            "back":     [25084, 20014],
            "chest":    [20025, 20028, 1254770],
            "wrist":    [23802, 23801, 1248661],
            "hands":    [1254770, 25079],
            "legs":     [22844, 15406, 1254770, 24167],
            "feet":     [1328948, 13890, 1254770],
            "mainhand": [1248636, 1248757, 23803, 22750],
            "offhand":  [1219579, 1219578, 1219577],
            "ranged":   [],
        },
    },
    "PRIEST:shadow": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22844, 24167],
            "neck":     [1249057],
            "shoulder": [22596, 22599, 24421, 29467],
            "back":     [20014, 13522, 25084],
            "chest":    [1254770, 20028, 20025],
            "wrist":    [1220624, 1248661],
            "hands":    [1254770, 25073],
            "legs":     [22844, 1254770, 24167],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1219580, 1248757, 1248805, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    # === SHAMAN ===
    "SHAMAN:elemental": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22844, 24163],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [1254770, 20025, 20028],
            "wrist":    [1220624, 1248661],
            "hands":    [1248645, 1254770],
            "legs":     [22844, 1254770, 24163],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1248805, 1219580, 1248757, 22749],
            "offhand":  [1219579, 1220623, 1219581],
            "ranged":   [],
        },
    },
    "SHAMAN:enhancement": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22840, 15397, 24163],
            "neck":     [1249019, 1249059],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [20010, 1248599],
            "hands":    [1248640, 13948, 20013],
            "legs":     [22840, 15397, 1254772, 24163],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [20034, 1248668, 23799],
            "offhand":  [20034, 23799, 1220623],
            "ranged":   [],
        },
    },
    "SHAMAN:restoration": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22844, 15404, 24163],
            "neck":     [1249058, 1249057],
            "shoulder": [22599, 24420, 29475],
            "back":     [25084, 20014],
            "chest":    [1254770, 20028, 20025],
            "wrist":    [23802, 23801, 1248661],
            "hands":    [1254770, 25079],
            "legs":     [22844, 1254770, 24163],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1248636, 1248757, 23804, 22750],
            "offhand":  [1219579, 1220623, 1219581],
            "ranged":   [],
        },
    },
    # === MAGE ===
    "MAGE:arcane": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22844, 24164],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [1254770, 20028, 20025],
            "wrist":    [1220624, 1248661],
            "hands":    [1254770, 1213626, 13948],
            "legs":     [22844, 1254770, 24164],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1219580, 1248805, 1248607, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    "MAGE:fire": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22844, 24164],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [1254770, 20028, 20025],
            "wrist":    [1220624, 1248661],
            "hands":    [25078, 1254770, 13948],
            "legs":     [22844, 1254770, 24164],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1219580, 1248805, 1248607, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    "MAGE:frost": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22844, 24164],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [20028, 1254770, 20025],
            "wrist":    [1220624, 1248661],
            "hands":    [25074, 1254770],
            "legs":     [22844, 1254770, 24164],
            "feet":     [1328948, 1254770, 13890],
            "mainhand": [1219580, 1248805, 1248607, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    # === WARLOCK ===
    "WARLOCK:affliction": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [22844, 24165],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [1254770, 20025, 20028],
            "wrist":    [1220624, 1248661],
            "hands":    [25073, 1254770],
            "legs":     [22844, 1254770, 24165],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1219580, 1248805, 1248607, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    "WARLOCK:demonology": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [22844, 24165],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [1254770, 20025, 20028],
            "wrist":    [1220624, 1248661],
            "hands":    [25073, 25078, 1254770],
            "legs":     [22844, 1254770, 24165],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1219580, 1248805, 1248607, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    "WARLOCK:destruction": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [22844, 24165],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [1254770, 20025, 20028],
            "wrist":    [1220624, 1248661],
            "hands":    [25078, 25073, 1254770],
            "legs":     [22844, 1254770, 24165],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1219580, 1248805, 1248607, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    # === DRUID ===
    "DRUID:balance": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [22844, 24168],
            "neck":     [1249057],
            "shoulder": [22599, 24421, 29467],
            "back":     [25084, 20014],
            "chest":    [1254770, 20025, 20028],
            "wrist":    [1220624, 1248661],
            "hands":    [1213626, 1248645, 1254770],
            "legs":     [22844, 1254770, 24168],
            "feet":     [1254770, 1328948, 13890],
            "mainhand": [1219580, 1248805, 1248607, 22749],
            "offhand":  [1219579, 1219577],
            "ranged":   [],
        },
    },
    "DRUID:feralcat": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [15402, 22840, 24168],
            "neck":     [1249059, 1249019],
            "shoulder": [22599, 24422, 29483],
            "back":     [1219587, 13882],
            "chest":    [20025, 1254772],
            "wrist":    [1248599, 20010],
            "hands":    [20012, 25080, 1248640],
            "legs":     [15402, 22840, 1254772, 24168],
            "feet":     [20023, 1328948, 13890],
            "mainhand": [27837, 1248668, 20030, 23800],
            "offhand":  [1219579],
            "ranged":   [],
        },
    },
    "DRUID:feralbear": {
        "source": "WoWSims / Wowhead 无限服",
        "slots": {
            "head":     [15400, 15389, 15391, 22846, 15394, 24168],
            "neck":     [1249060, 1249059],
            "shoulder": [22599, 29480, 24422],
            "back":     [20015, 25086, 1219587, 25081, 25082],
            "chest":    [1306907, 19057, 20026, 20025],
            "wrist":    [20011, 1248665, 1248599],
            "hands":    [1306907, 19057, 25080, 20012, 25072],
            "legs":     [1306907, 19057, 15400, 15389, 15391, 24168],
            "feet":     [1328948, 13890, 20023, 1306907],
            "mainhand": [1248760, 27837, 23800],
            "offhand":  [],
            "ranged":   [],
        },
    },
    "DRUID:restoration": {
        "source": "Wowhead 无限服",
        "slots": {
            "head":     [15406, 22844, 24168],
            "neck":     [1249058, 1249057],
            "shoulder": [22599, 24420, 29475],
            "back":     [20014, 25084],
            "chest":    [20025, 20028, 1254770],
            "wrist":    [23802, 23801, 1248661],
            "hands":    [1254770, 25079],
            "legs":     [15406, 22844, 1254770, 24168],
            "feet":     [1328948, 13890, 1254770],
            "mainhand": [1248757, 1248636, 23803, 22750],
            "offhand":  [1219579, 1219578, 1219577],
            "ranged":   [],
        },
    },
}

# ---------------------------------------------------------------------------
# 3. Endgame Forever Consumables Catalog (verified 16001 IDs from ForeverDB,
#    DungeonsForeverProf, live Forever P1 AH data & 蜗牛药剂合剂解析)
# Format: (id, cat, fallbackName, fallbackDesc, defaultQty[, flagsDict])
#   flags: phase (1=P1 default, 2=P2+/ZG/AQ/Naxx/Hyjal), bop (True),
#          eng (True=requires Engineering), noEng (True=usable without Engineering),
#          cls ("MAGE"/"ROGUE"/"HUNTER"/"WARRIOR"), situational (True=Boss/manual),
#          tags (list of mutual-exclusion stat slots, e.g. ["crit","agi"])
# ---------------------------------------------------------------------------
RAID_CONSUMABLES = [
    # --- Flasks ---
    (13510,  "flask",   "泰坦合剂",         "生命上限 +1200（持续2小时，死亡不消失，可与坚韧叠加）", 2, {"tags": ["flask"]}),
    (13512,  "flask",   "超级能量合剂",     "法术伤害 +150（仅增伤不加治疗，持续2小时，死亡不消失）", 2, {"tags": ["flask"]}),
    (13511,  "flask",   "精炼智慧合剂",     "法力上限 +2000（治疗核心合剂，持续2小时，死亡不消失）", 2, {"tags": ["flask"]}),
    (13513,  "flask",   "多重抗性合剂",     "全抗性 +25（特定高压抗性Boss按需勾选）", 2, {"situational": True, "tags": ["flask"]}),
    (274274, "flask",   "自然侵攻合剂",     "P2+ 海山合剂：耐力 +30，暴击 +2%（当前未开）", 2, {"phase": 2, "tags": ["flask"]}),
    (274275, "flask",   "自然精确合剂",     "P2+ 海山合剂：耐力 +30，精准/减躲招 2%（当前未开）", 2, {"phase": 2, "tags": ["flask"]}),
    (274273, "flask",   "自然精准合剂",     "P2+ 海山合剂：耐力 +30，命中 +2%（当前未开）", 2, {"phase": 2, "tags": ["flask"]}),
    (274276, "flask",   "自然迅捷合剂",     "P2+ 海山合剂：耐力 +30，急速 +2%（当前未开）", 2, {"phase": 2, "tags": ["flask"]}),
    (13506,  "flask",   "石化合剂",         "应急保命：石化免疫伤害（非坦克常规合剂，按需自选）", 1, {"situational": True}),

    # --- Battle & Guardian Elixirs + Firewater + Blasted Lands/Zanza ---
    (13452,  "elixir",  "猫鼬药剂",         "敏捷 +25，全系暴击 +2%（与灰熊/夜枭/巨鲸等暴击药互斥）", 5, {"tags": ["crit", "agi"]}),
    (9187,   "elixir",  "强效敏捷药剂",     "敏捷 +25（搭配灰熊药剂凑全属性，与猫鼬互斥）", 5, {"tags": ["agi"]}),
    (250351, "elixir",  "灰熊药剂",         "无限服药剂：力量 +25，全系暴击 +2%（与猫鼬/强效力量互斥）", 5, {"tags": ["crit", "str"]}),
    (9206,   "elixir",  "强效力量药剂",     "力量 +25（搭配猫鼬药剂凑全属性，与灰熊互斥）", 5, {"tags": ["str"]}),
    (250350, "elixir",  "凶猛药剂",         "无限服药剂：力量 +18，敏捷 +18（双修简化备选，与力/敏药互斥）", 5, {"situational": True, "tags": ["str", "agi"]}),
    (13453,  "elixir",  "蛮力药剂",         "力量 +18，耐力 +18（与力量药剂互斥）", 5, {"situational": True, "tags": ["str"]}),
    (250328, "elixir",  "狡诈药剂",         "无限服药剂：敏捷 +25，智力 +25（与敏捷药互斥，智力不与团本Buff叠加）", 5, {"situational": True, "tags": ["agi"]}),
    (12820,  "elixir",  "冬泉火酒",         "近战攻击强度 +35（与提纯火酒同效互斥，自动选低价）", 5, {"tags": ["firewater"]}),
    (246948, "elixir",  "提纯火酒",         "无限服炼金火酒：近战攻击强度 +35（与冬泉火酒同效互斥）", 5, {"tags": ["firewater"]}),
    (13454,  "elixir",  "强效奥法药剂",     "全系法术伤害 +35（法系核心药剂）", 5),
    (9264,   "elixir",  "暗影之力药剂",     "暗影法术伤害 +40（暗牧/术士核心）", 5),
    (250343, "elixir",  "自然能量药剂",     "无限服药剂：自然法术伤害 +40（元素/鸟德核心）", 5),
    (21546,  "elixir",  "神圣能量药剂",     "无限服药剂：神圣伤害 +40（防骑/惩戒骑核心增伤）", 5),
    (6373,   "elixir",  "火力药剂",         "火焰伤害 +10（P1初级火伤药剂，强效版为P2+）", 5, {"situational": True}),
    (17708,  "elixir",  "冰霜之力药剂",     "冰霜伤害 +15（冬幕节低阶冰伤药剂，按需选配）", 5, {"situational": True}),
    (250333, "elixir",  "强效牧师药剂",     "无限服治疗核心：治疗效果 +40", 5),
    (250341, "elixir",  "强效魔血药剂",     "无限服顶级回蓝：每5秒恢复 20 点法力（贸易局图纸）", 5, {"tags": ["mp5"]}),
    (20007,  "elixir",  "魔血药剂",         "P2+ 祖格配方：每5秒恢复 12 点法力（P1请用强效魔血）", 5, {"phase": 2, "tags": ["mp5"]}),
    (250336, "elixir",  "邪恶恢复药剂",     "无限服续航药剂：每5秒回血9、回蓝10（按需备选）", 5, {"situational": True}),
    (250337, "elixir",  "夜枭药剂",         "无限服药剂：智力 +25，全系暴击 +2%（暴击药同效比价，智力不与团本Buff叠加）", 5, {"tags": ["crit"]}),
    (250348, "elixir",  "巨鲸药剂",         "无限服药剂：精神 +25，全系暴击 +2%（暴击药同效比价，精神不与团本Buff叠加）", 5, {"tags": ["crit"]}),
    (250338, "elixir",  "先知药剂",         "无限服药剂：精神 +25，全系暴击 +2%（暴击药同效比价，精神不与团本Buff叠加）", 5, {"tags": ["crit"]}),
    (13447,  "elixir",  "先知药剂(经典)",   "智力 +18，精神 +18（无暴击，与团本Buff不叠加，仅野团备选）", 5, {"situational": True}),
    (9179,   "elixir",  "强效聪颖药剂",     "智力 +25（与法师奥术智慧不叠加，仅无Buff小队备选）", 5, {"situational": True}),
    (250329, "elixir",  "密集阵药剂",       "无限服坦克核心：生命 +400，护甲 +500（与强效坚韧+强效防御互斥，自动比价）", 5, {"tags": ["hp_elix", "armor_elix"]}),
    (250335, "elixir",  "强效坚韧药剂",     "无限服生存药剂：生命上限 +400（与密集阵互斥，可与泰坦合剂叠加）", 5, {"tags": ["hp_elix"]}),
    (13445,  "elixir",  "强效防御药剂",     "护甲 +450（搭配强效坚韧替代密集阵，与密集阵互斥）", 5, {"tags": ["armor_elix"]}),
    (9088,   "elixir",  "阿尔萨斯的礼物",   "暗抗 +10，受击使攻击者物理易伤（坦克团队易伤可选）", 5, {"situational": True}),
    (20004,  "elixir",  "特效巨魔之血药剂", "P2+ 祖格配方：每5秒回血20（坦克基本不吃）", 5, {"phase": 2, "situational": True}),

    # --- Combat, Mana, Protection & Utility Potions ---
    (250943, "potion",  "特效狂乱药水",     "无限服爆发药水：攻击强度 +80（持续30秒）", 10),
    (250937, "potion",  "特效法术爆破药水", "无限服爆发药水：法术伤害 +47（持续30秒）", 10),
    (250949, "potion",  "特效修补药水",     "无限服爆发药水：治疗效果 +88（持续30秒）", 10),
    (13442,  "potion",  "强效怒气药水",     "立即获得 45-75 怒气并+60力量（战士爆发核心）", 10, {"cls": "WARRIOR"}),
    (13444,  "potion",  "特效法力药水",     "恢复 1350-2250 点法力（蓝条职业必带）", 15),
    (13446,  "potion",  "特效治疗药水",     "恢复 1050-1750 点生命（应急保命大红）", 10),
    (241650, "potion",  "特效褪色的治疗药水", "无限服防骑神器：瞬回约2800血，附带中毒/疾病（骑士清洁术秒驱！）", 10),
    (13455,  "potion",  "强效石盾药水",     "护甲 +2000（持续2分钟，坦克高压常驻必带）", 10),
    (20520,  "potion",  "黑暗符文",         "消耗生命立即回蓝 900-1500（与法力药水独立CD）", 10),
    (12662,  "potion",  "恶魔符文",         "消耗生命立即回蓝 900-1500（恶魔掉落拾绑，与黑暗符文共CD）", 10, {"bop": True, "situational": True}),
    (7676,   "potion",  "菊花茶",           "立即恢复 100 点能量（盗贼爆发核心）", 10, {"cls": "ROGUE"}),
    # Situational / Boss-specific potions (NEVER auto-checked in presets!)
    (9224,   "potion",  "屠魔药水",         "对恶魔攻击强度 +180（持续5分钟，恶魔Boss按需勾选）", 5, {"situational": True}),
    (250955, "potion",  "屠兽药水",         "无限服种族药水：对野兽攻击强度 +180（野兽Boss按需勾选）", 5, {"situational": True}),
    (250954, "potion",  "元素清除药水",     "无限服种族药水：对元素生物法伤 +105（元素Boss按需勾选）", 5, {"situational": True}),
    (250953, "potion",  "龙火药水",         "无限服AOE药水：火焰吐息（盗贼/猫德小怪战可选）", 5, {"situational": True}),
    (250951, "potion",  "腐蚀烟雾药水",     "无限服AOE药水：范围腐蚀伤害（小怪战可选）", 5, {"situational": True}),
    (250950, "potion",  "毒血药水",         "无限服炼金药水：毒系爆发（按需可选）", 5, {"situational": True}),
    (3387,   "potion",  "有限无敌药水",     "6秒免疫物理攻击（OT/保命按需勾选）", 5, {"situational": True}),
    (5634,   "potion",  "自由行动药水",     "30秒免疫定身与昏迷（特定机制Boss按需勾选）", 5, {"situational": True}),
    (20008,  "potion",  "活力行动药水",     "立即解除并免疫定身/昏迷（按需勾选）", 5, {"situational": True}),
    (9030,   "potion",  "滋补药剂",         "每5秒自动驱散自身诅咒/毒/病（仅MC老1等特殊Boss按需勾选）", 5, {"situational": True}),
    (13462,  "potion",  "净化药水",         "立即移除诅咒/疾病/中毒（特殊Boss按需勾选）", 5, {"situational": True}),
    (19440,  "potion",  "特效抗毒药剂",     "移除高阶中毒（不占药水CD，仅上毒Boss按需勾选）", 5, {"situational": True}),
    (18253,  "potion",  "特效活力药水",     "同时恢复大量生命与法力（按需可选）", 5, {"situational": True}),
    (20002,  "potion",  "强效昏睡药水",     "12秒引导恢复大量生命与法力（按需可选）", 5, {"situational": True}),
    (2459,   "potion",  "迅捷药水",         "15秒移动速度 +50%（跑位/竞速按需可选）", 5, {"situational": True}),
    (13458,  "potion",  "强效自然防护药水", "吸收自然伤害（海山/特定Boss按需勾选）", 5, {"situational": True}),
    (13457,  "potion",  "强效火焰防护药水", "吸收火焰伤害（MC/黑龙等火伤Boss按需勾选）", 5, {"situational": True}),
    (13459,  "potion",  "强效暗影防护药水", "吸收暗影伤害（暗伤Boss按需勾选）", 5, {"situational": True}),
    (13456,  "potion",  "强效冰霜防护药水", "吸收冰霜伤害（冰伤Boss按需勾选）", 5, {"situational": True}),
    (13461,  "potion",  "强效奥术防护药水", "吸收奥术伤害（奥伤Boss按需勾选）", 5, {"situational": True}),
    (13460,  "potion",  "强效神圣防护药水", "吸收神圣伤害（特殊Boss按需勾选）", 5, {"situational": True}),

    # --- Endgame Foods, Teas & Stacking Drinks ---
    (250068, "food",    "美味海龟肉汤",     "无限服P1顶级耐力料理：耐力 +20（与蛤蜊扁面条同效自动比价）", 20, {"tags": ["food"]}),
    (250081, "food",    "蛤蜊扁面条",       "无限服P1顶级耐力料理：耐力 +20（与美味海龟肉汤同效自动比价）", 20, {"tags": ["food"]}),
    (21023,  "food",    "迪尔格的超美味奇美拉肉片", "P2+ 未开放：耐力 +25（P1请用海龟肉汤/蛤蜊扁面条）", 20, {"phase": 2, "tags": ["food"]}),
    (286152, "food",    "板鳞鱼",           "护甲料理（综合收益低于+20耐力食物，按需手动勾选）", 20, {"situational": True, "tags": ["food"]}),
    (250071, "food",    "冒热气的雄鹿排",   "无限服顶级力量料理：力量 +20（力量料理同效自动比价）", 20, {"tags": ["food"]}),
    (250070, "food",    "熊肉普切塔",       "无限服顶级力量料理：力量 +20（力量料理同效自动比价）", 20, {"tags": ["food"]}),
    (20452,  "food",    "沙漠肉丸子",       "顶级力量料理：力量 +20（力量料理同效自动比价）", 20, {"tags": ["food"]}),
    (250069, "food",    "黑椒侧腹肉",       "无限服顶级敏捷料理：敏捷 +20（敏捷料理同效自动比价）", 20, {"tags": ["food"]}),
    (250072, "food",    "迅击肉排",         "无限服顶级敏捷料理：敏捷 +20（敏捷料理同效自动比价）", 20, {"tags": ["food"]}),
    (13933,  "food",    "炖龙虾",           "无限服顶级法伤料理：法术伤害 +28（法伤料理同效自动比价）", 20, {"tags": ["food"]}),
    (13935,  "food",    "烤鲑鱼",           "无限服顶级法伤料理：法术伤害 +28（法伤料理同效自动比价）", 20, {"tags": ["food"]}),
    (249870, "food",    "先知茶",           "无限服顶级治疗料理：治疗效果 +44", 20, {"tags": ["food"]}),
    (13934,  "food",    "大鱼片",           "攻击强度 +40（物理备选料理）", 20, {"situational": True, "tags": ["food"]}),
    (13928,  "food",    "烤鱿鱼",           "暴击/敏捷经典料理（按需备选）", 20, {"situational": True, "tags": ["food"]}),
    (13932,  "food",    "水煮阳鳞鲑鱼",     "次级攻强鱼料理（按需备选）", 20, {"situational": True, "tags": ["food"]}),
    (13931,  "food",    "夜鳞鱼汤",         "每5秒回蓝 8 点（续航备选料理）", 20, {"situational": True, "tags": ["food"]}),
    (249876, "food",    "邪恶冰沙",         "无限服精神料理：精神 +20（按需备选）", 20, {"situational": True, "tags": ["food"]}),
    (250067, "food",    "蝙蝠肉碎",         "无限服智力料理：智力 +20（按需备选）", 20, {"situational": True, "tags": ["food"]}),
    (250075, "food",    "史前手撕迅猛龙肉", "无限服智力料理：智力 +20（按需备选）", 20, {"situational": True, "tags": ["food"]}),
    (250066, "food",    "翱翔的潘普洛纳",   "无限服智力料理：智力 +20（按需备选）", 20, {"situational": True, "tags": ["food"]}),
    (18254,  "food",    "洛恩塔姆薯块",     "智力 +10（按需备选）", 20, {"situational": True, "tags": ["food"]}),
    (21151,  "food",    "黑标美味朗姆酒",   "耐力 +15（无限服=225血！酒类Buff可与食物叠加）", 10, {"tags": ["rum"]}),
    (18284,  "food",    "克雷格的烈酒",     "精神 +25 智力 -5（酒类Buff，治疗续航按需可选）", 10, {"situational": True, "tags": ["rum"]}),

    # --- Weapon Enhancements: Stones, Oils, Mage Imbues & Rogue Poisons ---
    (12404,  "weapon",  "致密磨刀石",       "P1物理利刃核心：武器伤害 +8（30分钟，自动匹配利刃武器）", 5),
    (12643,  "weapon",  "致密平衡石",       "P1物理钝器核心：武器伤害 +8（30分钟，自动匹配钝器武器）", 5),
    (18262,  "weapon",  "元素磨刀石",       "P2+ 未开放：近战武器暴击 +2%（P1请用致密磨刀石/平衡石）", 4, {"phase": 2}),
    (23122,  "weapon",  "神圣磨刀石",       "P2+ 天灾/Naxx未开放：对亡灵攻强 +100", 4, {"phase": 2}),
    (20750,  "weapon",  "巫师之油",         "P1法系涂油核心：法术伤害 +24（5次充能，卓越油需开祖格）", 2, {"tags": ["weapon_oil"]}),
    (20747,  "weapon",  "次级法力之油",     "P1治疗涂油核心：每5秒回蓝 8（5次充能，卓越油需开祖格）", 2, {"tags": ["weapon_oil"]}),
    (20746,  "weapon",  "次级巫师之油",     "P1经济法系涂油：法术伤害 +16（5次充能）", 2, {"situational": True, "tags": ["weapon_oil"]}),
    (20749,  "weapon",  "卓越巫师之油",     "P2+ 祖格未开：法伤 +36，法术暴击 +1%（5次充能）", 2, {"phase": 2, "tags": ["weapon_oil"]}),
    (20748,  "weapon",  "卓越法力之油",     "P2+ 祖格未开：每5秒回蓝 12，治疗 +25（5次充能）", 2, {"phase": 2, "tags": ["weapon_oil"]}),
    (23123,  "weapon",  "神圣巫师之油",     "P2+ 天灾/Naxx未开放：对亡灵法伤 +60", 2, {"phase": 2, "tags": ["weapon_oil"]}),
    # Mage-exclusive Forever Weapon Imbue Scrolls (strictly hidden for non-Mages!)
    (277500, "weapon",  "强效烈焰注入卷轴", "法师专属法杖灌注：火焰强化", 4, {"cls": "MAGE"}),
    (277501, "weapon",  "强效寒冰注入卷轴", "法师专属法杖灌注：寒冰强化", 4, {"cls": "MAGE"}),
    (277502, "weapon",  "精确注入卷轴",     "法师专属法杖灌注：精确强化", 4, {"cls": "MAGE", "situational": True}),
    (277503, "weapon",  "破法注入卷轴",     "法师专属法杖灌注：破法强化", 4, {"cls": "MAGE", "situational": True}),
    (277494, "weapon",  "精准注入卷轴",     "法师专属法杖灌注：命中强化", 4, {"cls": "MAGE", "situational": True}),
    (277495, "weapon",  "加速注入卷轴",     "法师专属法杖灌注：施法加速", 4, {"cls": "MAGE"}),
    (277498, "weapon",  "法力之刃注入卷轴", "法师专属匕首灌注：法力/输出强化", 4, {"cls": "MAGE", "situational": True}),
    (277489, "weapon",  "火花注入卷轴",     "法师专属单手剑灌注：火花强化", 4, {"cls": "MAGE", "situational": True}),
    # Rogue Poisons (strictly hidden for non-Rogues!)
    (8928,   "weapon",  "速效毒药 VI",      "盗贼主副手核心毒药（无限服可与磨刀石叠加，自制拾绑）", 20, {"bop": True, "cls": "ROGUE"}),
    (20844,  "weapon",  "致命毒药 V",       "盗贼持续毒伤核心（刺杀/长战，自制拾绑）", 20, {"bop": True, "cls": "ROGUE", "situational": True}),
    (10922,  "weapon",  "致伤毒药 IV",      "减治疗毒药（特定Boss，自制拾绑）", 10, {"bop": True, "cls": "ROGUE", "situational": True}),
    (3776,   "weapon",  "致残毒药 II",      "减速毒药（控制小怪，自制拾绑）", 10, {"bop": True, "cls": "ROGUE", "situational": True}),
    (9186,   "weapon",  "麻痹毒药 III",     "延长施法毒药（法系Boss，自制拾绑）", 10, {"bop": True, "cls": "ROGUE", "situational": True}),

    # --- Engineering & No-Eng Explosives / Gadgets (cat = "utility") ---
    (260814, "utility", "安全型号灵巧炸药", "无限服免工程炸药：全职业可用范围爆发（无需工程学）", 5, {"noEng": True, "situational": True}),
    (260816, "utility", "简易投掷瑟银手榴弹", "无限服免工程手榴弹：全职业可用打断/AOE（无需工程学）", 10, {"noEng": True, "situational": True}),
    (260817, "utility", "简易投掷暗影炸弹", "无限服免工程炸弹：全职业可用暗影爆发（无需工程学）", 10, {"noEng": True, "situational": True}),
    (260818, "utility", "简易投掷法力炸弹", "无限服免工程炸弹：全职业可用沉默/炸蓝（无需工程学）", 10, {"noEng": True, "situational": True}),
    (10646,  "utility", "地精工兵炸药",     "高额范围爆发伤害（需工程学，团本抢伤害/AOE）", 5, {"eng": True, "situational": True}),
    (18641,  "utility", "致密炸弹",         "范围物理炸弹（需工程学，常用补伤害）", 10, {"eng": True, "situational": True}),
    (15993,  "utility", "瑟银手榴弹",       "远程晕眩/打断（需工程学，实用控制）", 10, {"eng": True, "situational": True}),
    (16005,  "utility", "黑铁炸弹",         "高阶范围晕眩炸弹（需工程学）", 10, {"eng": True, "situational": True}),
    (16040,  "utility", "奥术炸弹",         "范围沉默 + 吸蓝（需工程学）", 5, {"eng": True, "situational": True}),
    (18232,  "utility", "修理机器人74A型",  "团本现场修装/买杂物神器（需工程学）", 1, {"eng": True, "situational": True}),

    # --- Other Enhancements: Scrolls, Jujus, Chili, Felwood, Crystals, Blasted Lands, Zanza, Bandages, Ammo, Familiars (cat = "other") ---
    (10305,  "other",   "保护卷轴 IV",      "护甲 +240（30分钟，可叠加蚊子腿，坦克按需勾选）", 5, {"situational": True}),
    (10310,  "other",   "力量卷轴 IV",      "力量 +17（与力量药剂不叠加，仅无药剂备选）", 5, {"situational": True, "tags": ["str"]}),
    (10309,  "other",   "敏捷卷轴 IV",      "敏捷 +17（与敏捷药剂不叠加，仅无药剂备选）", 5, {"situational": True, "tags": ["agi"]}),
    (10307,  "other",   "耐力卷轴 IV",      "耐力 +16（与牧师耐力Buff不叠加，仅无牧师备选）", 5, {"situational": True}),
    (10308,  "other",   "智力卷轴 IV",      "智力 +16（与法师智力Buff不叠加，仅无法师备选）", 5, {"situational": True}),
    (10306,  "other",   "精神卷轴 IV",      "精神 +15（与牧师精神Buff不叠加，仅无精神Buff备选）", 5, {"situational": True}),
    (12217,  "other",   "龙息红椒",         "近战击中喷火伤害（可与食物叠加，冲榜物理可选）", 10, {"situational": True}),
    (12451,  "other",   "魂能之力",         "力量 +30（30分钟，仅冲榜可选，开荒性价比低）", 5, {"situational": True}),
    (12460,  "other",   "魂能之击",         "攻强 +40（比火酒仅多5AP且刷取麻烦，开荒性价比低）", 5, {"situational": True}),
    (12450,  "other",   "魂能之速",         "攻击速度 +3%（20秒，物理爆发可选）", 5, {"situational": True}),
    (12455,  "other",   "魂能之灰",         "火焰抗性 +15（10分钟，火抗Boss补抗）", 5, {"situational": True}),
    (12457,  "other",   "魂能之寒",         "冰霜抗性 +15（10分钟，冰抗Boss补抗）", 5, {"situational": True}),
    (14530,  "other",   "厚符文布绷带",     "8秒回复 2000+ 生命（开荒急救按需自备）", 20, {"situational": True}),
    (18042,  "other",   "瑟银之箭",         "60级猎人弓/弩高伤弹药（按组补货）", 200, {"cls": "HUNTER"}),
    (15997,  "other",   "瑟银弹",           "60级猎人枪械高伤弹药（按组补货）", 200, {"cls": "HUNTER", "situational": True}),
    (277493, "other",   "猫魔宠卷轴",       "法师专属无限服魔宠卷轴（猫魔宠）", 4, {"cls": "MAGE"}),
    (277483, "other",   "青蛙魔宠卷轴",     "法师专属无限服魔宠卷轴（青蛙魔宠）", 4, {"cls": "MAGE", "situational": True}),
    (275069, "other",   "老鼠魔宠卷轴",     "法师专属无限服魔宠卷轴（老鼠魔宠）", 4, {"cls": "MAGE", "situational": True}),
    (13180,  "other",   "斯坦索姆圣水",     "亡灵范围爆发伤害（斯坦索姆掉落，自备拾绑）", 5, {"bop": True, "situational": True}),
    (11951,  "other",   "鞭根块茎",         "独立CD瞬回生命 700-900（费伍德采集，自备拾绑）", 10, {"bop": True, "situational": True}),
    (11952,  "other",   "夜龙之息",         "独立CD瞬回生命与法力（费伍德采集，自备拾绑）", 10, {"bop": True, "situational": True}),
    (11564,  "other",   "防御水晶",         "护甲 +200（安戈洛水晶任务，自备拾绑）", 5, {"bop": True, "situational": True}),
    (11567,  "other",   "尖刺水晶",         "近战反伤荆棘效果（安戈洛水晶任务，自备拾绑）", 5, {"bop": True, "situational": True}),
    (8529,   "other",   "诺格弗格药剂",     "缓落/变身功能药水（加基森NPC购买，自备拾绑）", 20, {"bop": True, "situational": True}),
    (13810,  "other",   "神圣太阳果",       "银色黎明声望：力量 +10（自备拾绑）", 10, {"bop": True, "situational": True, "tags": ["food"]}),
    (13813,  "other",   "神圣太阳果汁",     "银色黎明声望：精神 +10（自备拾绑）", 10, {"bop": True, "situational": True, "tags": ["food"]}),
    (8410,   "other",   "土狼兴奋剂",       "诅咒之地任务：力量 +25（与力量药剂不叠加，自备拾绑）", 2, {"bop": True, "situational": True, "tags": ["str"]}),
    (8412,   "other",   "厚甲蝎药粉",       "诅咒之地任务：敏捷 +25（与敏捷药剂不叠加，自备拾绑）", 2, {"bop": True, "situational": True, "tags": ["agi"]}),
    (8411,   "other",   "肺片鸡尾酒",       "诅咒之地任务：耐力 +25（与赞扎冲突，自备拾绑）", 2, {"bop": True, "situational": True}),
    (8423,   "other",   "脑皮层混合饮料",   "诅咒之地任务：智力 +25（与团本智力Buff冲突，自备拾绑）", 2, {"bop": True, "situational": True}),
    (8424,   "other",   "砂囊口香糖",       "诅咒之地任务：精神 +25（与团本精神Buff冲突，自备拾绑）", 2, {"bop": True, "situational": True}),
    (20079,  "other",   "赞扎之魂",         "P2+ 祖格未开：耐力 +50，精神 +50（自备拾绑）", 1, {"phase": 2, "bop": True, "situational": True}),
    (20081,  "other",   "赞扎之速",         "P2+ 祖格未开：移动速度 +20%（自备拾绑）", 1, {"phase": 2, "bop": True, "situational": True}),
    (20080,  "other",   "赞扎之光",         "P2+ 祖格未开：反射法术几率（自备拾绑）", 1, {"phase": 2, "bop": True, "situational": True}),
]

# Built-in Role Combo Packs (蜗牛视频角色分流 + 自由自定义支持)
RAID_ROLE_PACKS = [
    {
        "key": "str_melee", "name": "力量近战", "short": "力量近战", "group": "melee",
        "desc": "狂暴/武器战、惩戒骑、增强萨、猫德（力敏暴击+火酒+力量料理自动比价）",
        "items": [250335, 21151, 250943],
        "groups": ["phys_crit_str_agi", "ap_firewater", "food_str", "weapon_melee"],
        "classItems": {"WARRIOR": [13442], "PALADIN": [21546, 13444], "SHAMAN": [13444], "DRUID": [13444]},
    },
    {
        "key": "agi_melee", "name": "敏捷近战", "short": "敏捷近战", "group": "melee",
        "desc": "盗贼与纯敏近战输出（猫鼬+火酒+敏捷料理+磨刀石自动比价）",
        "items": [250335, 21151, 250943],
        "groups": ["agi_crit", "ap_firewater", "food_agi", "weapon_melee"],
        "classItems": {"ROGUE": [7676]},
    },
    {
        "key": "agi_ranged", "name": "敏捷远程", "short": "敏捷远程", "group": "ranged",
        "desc": "猎人全系远程输出（猫鼬+敏捷料理+狂乱+大蓝+瑟银箭）",
        "items": [250335, 21151, 250943, 13444],
        "groups": ["agi_crit", "food_agi"],
        "classItems": {"HUNTER": [18042]},
    },
    {
        "key": "caster_all", "name": "法系 · 全部通用", "short": "法系·通用", "group": "caster",
        "desc": "全系通用法伤套餐（超能+奥法+强效魔血+最省暴击药+法伤料理+巫师油）",
        "items": [13512, 13454, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        "groups": ["caster_crit", "food_sp"],
        "classItems": {"MAGE": [277495, 277493]},
    },
    {
        "key": "caster_shadow", "name": "法系 · 暗影专攻", "short": "法系·暗影", "group": "caster",
        "desc": "暗牧 / 术士专攻（法系通用 + 暗影之力药剂 +40暗伤）",
        "items": [13512, 13454, 9264, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        "groups": ["caster_crit", "food_sp"],
    },
    {
        "key": "caster_nature", "name": "法系 · 自然专攻", "short": "法系·自然", "group": "caster",
        "desc": "元素萨 / 平衡德专攻（法系通用 + 自然能量药剂 +40自然伤）",
        "items": [13512, 13454, 250343, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        "groups": ["caster_crit", "food_sp"],
    },
    {
        "key": "caster_fire", "name": "法系 · 火焰专攻", "short": "法系·火焰", "group": "caster",
        "desc": "火法 / 毁灭术专攻（法系通用 + 火力药剂 + 法师烈焰卷轴）",
        "items": [13512, 13454, 6373, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        "groups": ["caster_crit", "food_sp"],
        "classItems": {"MAGE": [277500, 277493]},
    },
    {
        "key": "caster_frost", "name": "法系 · 冰霜专攻", "short": "法系·冰霜", "group": "caster",
        "desc": "冰法专攻（法系通用 + 冰霜之力药剂 + 法师寒冰卷轴）",
        "items": [13512, 13454, 17708, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        "groups": ["caster_crit", "food_sp"],
        "classItems": {"MAGE": [277501, 277493]},
    },
    {
        "key": "caster_holy", "name": "法系 · 神圣专攻", "short": "法系·神圣", "group": "caster",
        "desc": "神圣输出专攻（法系通用 + 神圣能量药剂 +40神圣伤）",
        "items": [13512, 13454, 21546, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        "groups": ["caster_crit", "food_sp"],
    },
    {
        "key": "healer", "name": "治疗", "short": "治疗", "group": "healer",
        "desc": "奶骑/神牧/戒律/奶萨/奶德（精炼智慧+强效牧师+强效魔血+最省暴击药+先知茶+次级法力油）",
        "items": [13511, 250333, 250341, 250335, 21151, 13444, 250949, 20520, 249870, 20747],
        "groups": ["caster_crit"],
    },
    {
        "key": "tank_phys", "name": "坦克 · 物理坦", "short": "物理坦克", "group": "tank",
        "desc": "防战 / 熊坦（泰坦+密集阵/坚韧强防比价+力敏暴击比价+耐力食物比价+石盾）",
        "items": [13510, 21151, 13455, 13446],
        "groups": ["phys_crit_str_agi", "tank_defense", "ap_firewater", "food_sta", "weapon_melee"],
    },
    {
        "key": "tank_paladin", "name": "坦克 · 防骑FQ", "short": "防骑FQ", "group": "tank",
        "desc": "防骑（泰坦+只要猫鼬不要力量+神圣能量+密集阵比价+特效褪色治疗+耐力食物比价）",
        "items": [13510, 21546, 13454, 250341, 21151, 13455, 241650, 13444, 20750],
        "groups": ["agi_crit", "tank_defense", "food_sta"],
    },
]

SPEC_DEFAULT_PACK = {
    "WARRIOR:arms": "str_melee",
    "WARRIOR:fury": "str_melee",
    "WARRIOR:protection": "tank_phys",
    "PALADIN:holy": "healer",
    "PALADIN:protection": "tank_paladin",
    "PALADIN:retribution": "str_melee",
    "HUNTER:beastmastery": "agi_ranged",
    "HUNTER:marksmanship": "agi_ranged",
    "HUNTER:survival": "agi_ranged",
    "ROGUE:assassination": "agi_melee",
    "ROGUE:combat": "agi_melee",
    "ROGUE:subtlety": "agi_melee",
    "PRIEST:discipline": "healer",
    "PRIEST:holy": "healer",
    "PRIEST:shadow": "caster_shadow",
    "SHAMAN:elemental": "caster_nature",
    "SHAMAN:enhancement": "str_melee",
    "SHAMAN:restoration": "healer",
    "MAGE:arcane": "caster_all",
    "MAGE:fire": "caster_fire",
    "MAGE:frost": "caster_frost",
    "WARLOCK:affliction": "caster_shadow",
    "WARLOCK:demonology": "caster_shadow",
    "WARLOCK:destruction": "caster_shadow",
    "DRUID:balance": "caster_nature",
    "DRUID:feralcat": "str_melee",
    "DRUID:feralbear": "tank_phys",
    "DRUID:restoration": "healer",
}

# Mutually-exclusive auto-priced choice groups (evaluated live from AH prices!)
RAID_CHOICE_GROUPS = {
    "phys_crit_str_agi": {
        "name": "物理暴击+力敏组合",
        "summary": "同效 +25力量 +25敏捷 +2%暴击（属性互斥，自动选拍卖行最省组合）",
        "options": [
            {"key": "mongoose_str", "label": "猫鼬+强效力量", "items": [13452, 9206]},
            {"key": "grizzly_agi",  "label": "灰熊+强效敏捷", "items": [250351, 9187]},
            {"key": "owl_both",     "label": "夜枭+双属性药", "items": [250337, 9206, 9187], "budgetOnly": True},
            {"key": "whale_both",   "label": "巨鲸+双属性药", "items": [250348, 9206, 9187], "budgetOnly": True},
            {"key": "sages_both",   "label": "先知+双属性药", "items": [250338, 9206, 9187], "budgetOnly": True},
        ],
    },
    "agi_crit": {
        "name": "敏捷+2%暴击药剂",
        "summary": "同效 +25敏捷 +2%暴击（防骑/盗贼/猎人无需力量，默认猫鼬并自动比价）",
        "options": [
            {"key": "mongoose",   "label": "猫鼬药剂",      "items": [13452]},
            {"key": "owl_agi",    "label": "夜枭+强效敏捷", "items": [250337, 9187], "budgetOnly": True},
            {"key": "whale_agi",  "label": "巨鲸+强效敏捷", "items": [250348, 9187], "budgetOnly": True},
        ],
    },
    "caster_crit": {
        "name": "法系/治疗 2%暴击药剂",
        "summary": "全系通用 +2%暴击（智力/精神不与团本Buff叠加，哪个便宜喝哪个！）",
        "options": [
            {"key": "mongoose", "label": "猫鼬药剂", "items": [13452]},
            {"key": "owl",      "label": "夜枭药剂", "items": [250337]},
            {"key": "whale",    "label": "巨鲸药剂", "items": [250348]},
            {"key": "sages",    "label": "先知药剂", "items": [250338]},
            {"key": "grizzly",  "label": "灰熊药剂", "items": [250351], "budgetOnly": True},
        ],
    },
    "tank_defense": {
        "name": "坦克生命+护甲组合",
        "summary": "密集阵(+400血+500甲) 与 强效坚韧+强效防御(+400血+450甲) 不叠加，自动选便宜",
        "options": [
            {"key": "phalanx",  "label": "密集阵药剂",    "items": [250329]},
            {"key": "fort_def", "label": "强效坚韧+强防", "items": [250335, 13445]},
        ],
    },
    "ap_firewater": {
        "name": "近战攻强火酒二选一",
        "summary": "同效 近战攻强 +35（冬泉火酒与提纯火酒不叠加，自动选便宜）",
        "options": [
            {"key": "winterfall", "label": "冬泉火酒", "items": [12820]},
            {"key": "purified",   "label": "提纯火酒", "items": [246948]},
        ],
    },
    "food_sta": {
        "name": "P1 耐力食物二选一",
        "summary": "同效 耐力 +20（奇美拉肉片P1未开，自动对比海龟肉汤与蛤蜊扁面条物价）",
        "options": [
            {"key": "turtle", "label": "美味海龟肉汤", "items": [250068]},
            {"key": "clam",   "label": "蛤蜊扁面条",   "items": [250081]},
        ],
    },
    "food_str": {
        "name": "力量+20料理自动比价",
        "summary": "同效 力量 +20（雄鹿排 / 熊肉普切塔 / 沙漠肉丸子自动选最便宜）",
        "options": [
            {"key": "venison",  "label": "冒热气的雄鹿排", "items": [250071]},
            {"key": "bear",     "label": "熊肉普切塔",     "items": [250070]},
            {"key": "dumpling", "label": "沙漠肉丸子",     "items": [20452]},
        ],
    },
    "food_agi": {
        "name": "敏捷+20料理自动比价",
        "summary": "同效 敏捷 +20（黑椒侧腹肉 / 迅击肉排自动选最便宜）",
        "options": [
            {"key": "flank", "label": "黑椒侧腹肉", "items": [250069]},
            {"key": "steak", "label": "迅击肉排",   "items": [250072]},
        ],
    },
    "food_sp": {
        "name": "法伤+28料理自动比价",
        "summary": "同效 法术伤害 +28（炖龙虾 / 烤鲑鱼自动选最便宜）",
        "options": [
            {"key": "lobster", "label": "炖龙虾", "items": [13933]},
            {"key": "salmon",  "label": "烤鲑鱼", "items": [13935]},
        ],
    },
    "weapon_melee": {
        "name": "P1 近战武器磨刀/平衡石",
        "summary": "自动根据你装备的利刃/钝器匹配致密磨刀石或平衡石（元素/神圣磨刀石P1未开）",
        "matchWeapon": True,
        "options": [
            {"key": "sharp", "label": "致密磨刀石(利刃)", "items": [12404]},
            {"key": "blunt", "label": "致密平衡石(钝器)", "items": [12643]},
        ],
    },
}

# Per-spec P1 consumable presets (aligned with 蜗牛视频 + 无限服P1实测反馈):
#   core: fixed items checked by "★ 团本满配"
#   raidGroups: choice groups auto-resolved by live AH prices in "★ 团本满配"
#   dungeon: fixed items checked by "日常五人本"
#   dungeonGroups: choice groups auto-resolved in "日常五人本"
#   extra: situational / boss-specific / P2+ optional items (manual check only!)
def mk_preset(core, raid_groups, dungeon, dungeon_groups, extra):
    return {
        "core": core,
        "raidGroups": raid_groups,
        "dungeon": dungeon,
        "dungeonGroups": dungeon_groups,
        "extra": extra,
    }

COMMON_PROT_EXTRA = [13458, 13457, 13459, 13456, 13461, 3387, 5634, 9030, 19440, 14530]
COMMON_BOMB_EXTRA = [260814, 260816, 10646, 15993, 18641]

SPEC_CONSUMABLES = {
    # === WARRIOR ===
    "WARRIOR:arms": mk_preset(
        core=[250335, 21151, 250943, 13442],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_str", "weapon_melee"],
        dungeon=[13442],
        dungeon_groups=["phys_crit_str_agi", "food_str", "weapon_melee"],
        extra=[13510, 274274, 274275, 250350, 9224, 250955, 13446, 13934, 18262, 23122, 20079, 12451, 12460] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "WARRIOR:fury": mk_preset(
        core=[250335, 21151, 250943, 13442],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_str", "weapon_melee"],
        dungeon=[13442],
        dungeon_groups=["phys_crit_str_agi", "food_str", "weapon_melee"],
        extra=[13510, 274274, 274275, 274273, 250350, 9224, 250955, 13446, 13934, 18262, 23122, 20079, 12451, 12460] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "WARRIOR:protection": mk_preset(
        core=[13510, 21151, 13455, 13446],
        raid_groups=["phys_crit_str_agi", "tank_defense", "ap_firewater", "food_sta", "weapon_melee"],
        dungeon=[13455, 13446],
        dungeon_groups=["tank_defense", "food_sta", "weapon_melee"],
        extra=[13513, 274275, 9088, 13442, 9224, 250955, 286152, 21023, 18262, 23122, 20079, 10305] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    # === PALADIN ===
    "PALADIN:holy": mk_preset(
        core=[13511, 250333, 250341, 250335, 21151, 13444, 250949, 20520, 249870, 20747],
        raid_groups=["caster_crit"],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[274276, 13513, 250336, 20007, 12662, 241650, 13446, 18253, 20002, 13931, 249876, 18284, 20748, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 10646],
    ),
    "PALADIN:protection": mk_preset(
        core=[13510, 21546, 13454, 250341, 21151, 13455, 241650, 13444, 20750],
        raid_groups=["agi_crit", "tank_defense", "food_sta"],
        dungeon=[13455, 241650, 13444, 20747],
        dungeon_groups=["agi_crit", "tank_defense", "food_sta"],
        extra=[13513, 274275, 9088, 250336, 13446, 20520, 12662, 250954, 286152, 21023, 20747, 20749, 20748, 23123, 20079, 10305] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "PALADIN:retribution": mk_preset(
        core=[21546, 250335, 21151, 250943, 13444],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_str", "weapon_melee"],
        dungeon=[21546, 13444],
        dungeon_groups=["phys_crit_str_agi", "food_str", "weapon_melee"],
        extra=[13510, 274274, 274276, 13454, 250341, 20520, 241650, 13446, 9224, 250955, 13934, 18262, 23122, 20750, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    # === HUNTER ===
    "HUNTER:beastmastery": mk_preset(
        core=[250335, 21151, 250943, 13444, 18042],
        raid_groups=["agi_crit", "food_agi"],
        dungeon=[13444, 18042],
        dungeon_groups=["agi_crit", "food_agi"],
        extra=[13510, 274274, 274273, 274276, 250328, 250341, 20520, 9224, 250955, 13446, 13928, 15997, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "HUNTER:marksmanship": mk_preset(
        core=[250335, 21151, 250943, 13444, 18042],
        raid_groups=["agi_crit", "food_agi"],
        dungeon=[13444, 18042],
        dungeon_groups=["agi_crit", "food_agi"],
        extra=[13510, 274274, 274273, 274276, 250328, 250341, 20520, 9224, 250955, 13446, 13928, 15997, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "HUNTER:survival": mk_preset(
        core=[250335, 21151, 250943, 13444, 18042],
        raid_groups=["agi_crit", "food_agi", "weapon_melee"],
        dungeon=[13444, 18042],
        dungeon_groups=["agi_crit", "food_agi"],
        extra=[13510, 274274, 274275, 274276, 250328, 250341, 12820, 20520, 9224, 250955, 13446, 13928, 18262, 15997, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    # === ROGUE ===
    "ROGUE:assassination": mk_preset(
        core=[250335, 21151, 250943, 7676],
        raid_groups=["agi_crit", "ap_firewater", "food_agi", "weapon_melee"],
        dungeon=[7676],
        dungeon_groups=["agi_crit", "food_agi", "weapon_melee"],
        extra=[13510, 274274, 274275, 274276, 250350, 9224, 250955, 250953, 250951, 250950, 13446, 13928, 18262, 23122, 8928, 20844, 10922, 3776, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "ROGUE:combat": mk_preset(
        core=[250335, 21151, 250943, 7676],
        raid_groups=["agi_crit", "ap_firewater", "food_agi", "weapon_melee"],
        dungeon=[7676],
        dungeon_groups=["agi_crit", "food_agi", "weapon_melee"],
        extra=[13510, 274274, 274275, 274276, 250350, 9224, 250955, 250953, 250951, 13446, 13928, 18262, 23122, 8928, 20844, 10922, 3776, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "ROGUE:subtlety": mk_preset(
        core=[250335, 21151, 250943, 7676],
        raid_groups=["agi_crit", "ap_firewater", "food_agi", "weapon_melee"],
        dungeon=[7676],
        dungeon_groups=["agi_crit", "food_agi", "weapon_melee"],
        extra=[13510, 274274, 274275, 274276, 250350, 9224, 250955, 250953, 250951, 13446, 13928, 18262, 23122, 8928, 20844, 10922, 3776, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    # === PRIEST ===
    "PRIEST:discipline": mk_preset(
        core=[13511, 250333, 250341, 250335, 21151, 13444, 250949, 20520, 249870, 20747],
        raid_groups=["caster_crit"],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[274276, 13513, 250336, 20007, 12662, 13446, 18253, 20002, 13931, 249876, 18284, 20748, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 10646],
    ),
    "PRIEST:holy": mk_preset(
        core=[13511, 250333, 250341, 250335, 21151, 13444, 250949, 20520, 249870, 20747],
        raid_groups=["caster_crit"],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[274276, 13513, 250336, 20007, 12662, 13446, 18253, 20002, 13931, 249876, 18284, 20748, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 10646],
    ),
    "PRIEST:shadow": mk_preset(
        core=[13512, 13454, 9264, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 9264, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[274276, 274274, 20007, 250336, 12662, 250954, 13446, 250067, 13931, 20749, 20747, 20748, 23123, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 260817, 10646],
    ),
    # === SHAMAN ===
    "SHAMAN:elemental": mk_preset(
        core=[13512, 13454, 250343, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 250343, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[274274, 274276, 20007, 250336, 12662, 250954, 13446, 250067, 13931, 20749, 20747, 20748, 23123, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "SHAMAN:enhancement": mk_preset(
        core=[250335, 21151, 250943, 13444],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_str"],
        dungeon=[13444],
        dungeon_groups=["phys_crit_str_agi", "food_str"],
        extra=[13510, 274274, 274275, 274276, 250350, 250341, 20520, 9224, 250955, 13446, 13934, 18262, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "SHAMAN:restoration": mk_preset(
        core=[13511, 250333, 250341, 250335, 21151, 13444, 250949, 20520, 249870, 20747],
        raid_groups=["caster_crit"],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[274276, 13513, 250336, 20007, 12662, 13446, 18253, 20002, 13931, 249876, 18284, 20748, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 10646],
    ),
    # === MAGE ===
    "MAGE:arcane": mk_preset(
        core=[13512, 13454, 250341, 250335, 21151, 250937, 13444, 20520, 20750, 277495, 277493],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 13444, 20750, 277495],
        dungeon_groups=["food_sp"],
        extra=[13511, 274276, 274274, 20007, 250336, 12662, 250954, 13446, 250067, 18254, 13931, 20749, 20747, 20748, 23123, 277502, 277503, 277494, 277498, 277489, 277483, 275069, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 260818, 10646],
    ),
    "MAGE:fire": mk_preset(
        core=[13512, 13454, 250341, 250335, 21151, 250937, 13444, 20520, 20750, 277500, 277493],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 13444, 20750, 277500],
        dungeon_groups=["food_sp"],
        extra=[274274, 274276, 6373, 20007, 250336, 12662, 250954, 250953, 13446, 250067, 18254, 13931, 20749, 23123, 277495, 277494, 277498, 277489, 277483, 275069, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 260818, 10646],
    ),
    "MAGE:frost": mk_preset(
        core=[13512, 13454, 250341, 250335, 21151, 250937, 13444, 20520, 20750, 277501, 277493],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 13444, 20750, 277501],
        dungeon_groups=["food_sp"],
        extra=[274274, 274276, 17708, 20007, 250336, 12662, 250954, 13446, 250067, 18254, 13931, 20749, 23123, 277495, 277494, 277498, 277489, 277483, 275069, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 260818, 10646],
    ),
    # === WARLOCK ===
    "WARLOCK:affliction": mk_preset(
        core=[13512, 13454, 9264, 250335, 21151, 250937, 13444, 20750],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 9264, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[274276, 274274, 250341, 20007, 20520, 12662, 250954, 13446, 250067, 18254, 20749, 23123, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 260817, 10646],
    ),
    "WARLOCK:demonology": mk_preset(
        core=[13512, 13454, 9264, 250335, 21151, 250937, 13444, 20750],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 9264, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[274276, 274274, 6373, 250341, 20007, 20520, 12662, 250954, 13446, 250067, 18254, 20749, 23123, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 260817, 10646],
    ),
    "WARLOCK:destruction": mk_preset(
        core=[13512, 13454, 9264, 250335, 21151, 250937, 13444, 20750],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 9264, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[274274, 274276, 6373, 250341, 20007, 20520, 12662, 250954, 250953, 13446, 250067, 18254, 20749, 23123, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 260817, 10646],
    ),
    # === DRUID ===
    "DRUID:balance": mk_preset(
        core=[13512, 13454, 250343, 250341, 250335, 21151, 250937, 13444, 20520, 20750],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 250343, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[274274, 274276, 20007, 250336, 12662, 250954, 13446, 250067, 13931, 20749, 20747, 20748, 23123, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 10646],
    ),
    "DRUID:feralcat": mk_preset(
        core=[250335, 21151, 250943, 13444],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_str"],
        dungeon=[],
        dungeon_groups=["phys_crit_str_agi", "food_str"],
        extra=[13510, 274274, 274275, 274276, 250350, 20520, 9224, 250955, 250953, 250951, 13446, 13934, 250069, 20079] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "DRUID:feralbear": mk_preset(
        core=[13510, 21151, 13455, 13446],
        raid_groups=["phys_crit_str_agi", "tank_defense", "ap_firewater", "food_sta"],
        dungeon=[13455, 13446],
        dungeon_groups=["tank_defense", "food_sta"],
        extra=[13513, 274275, 9088, 9224, 250955, 286152, 21023, 20079, 10305] + COMMON_PROT_EXTRA + COMMON_BOMB_EXTRA,
    ),
    "DRUID:restoration": mk_preset(
        core=[13511, 250333, 250341, 250335, 21151, 13444, 250949, 20520, 249870, 20747],
        raid_groups=["caster_crit"],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[274276, 13513, 250336, 20007, 12662, 13446, 18253, 20002, 13931, 249876, 18284, 20748, 20079] + COMMON_PROT_EXTRA + [260814, 260816, 10646],
    ),
}

def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'

def get_item_zh(iid):
    return zh_item.get(iid) or EXTRA_ZH_ITEMS.get(iid) or f"物品#{iid}"

# ---------------------------------------------------------------------------
# 4. Generate Data_Prep.lua
# ---------------------------------------------------------------------------
lines = []
lines.append("local _, G = ...")
lines.append("")
lines.append("-------------------------------------------------------------------------------")
lines.append("-- AllSet · Forever (16001) Enchants, Reagents & Raid Consumables")
lines.append("-- Auto-generated by tools/build_prep_data.py from verified Forever 16001 data:")
lines.append("--   * Wowhead Forever Class Guides & WoWSims Forever 1.0.23")
lines.append("--   * Forever Enchanting Recipes (exact multi-reagent & BoP flags)")
lines.append("--   * Forever Endgame Flasks, Elixirs, Burst Potions, Food & Imbue Scrolls")
lines.append("-------------------------------------------------------------------------------")
lines.append("")

# 12 Enchantable slots (matching Fojji Gear Checker Forever)
lines.append("G.ENCHANT_SLOTS = {")
SLOT_DEFS = [
    ("head",     1,  "头部", "头"),
    ("neck",     2,  "颈部", "颈"),
    ("shoulder", 3,  "肩部", "肩"),
    ("back",     15, "披风", "背"),
    ("chest",    5,  "胸部", "胸"),
    ("wrist",    9,  "手腕", "腕"),
    ("hands",    10, "手部", "手"),
    ("legs",     7,  "腿部", "腿"),
    ("feet",     8,  "脚部", "脚"),
    ("mainhand", 16, "主手", "主"),
    ("offhand",  17, "副手", "副"),
    ("ranged",   18, "远程", "远"),
]
for idx, (k, inv, nm, sh) in enumerate(SLOT_DEFS, 1):
    lines.append(f'    {{ index = {idx}, key = "{k}", invSlot = {inv}, name = "{nm}", short = "{sh}" }},')
lines.append("}")
lines.append("G.ENCHANT_SLOT_BY_KEY = {}")
lines.append("for _, s in ipairs(G.ENCHANT_SLOTS) do G.ENCHANT_SLOT_BY_KEY[s.key] = s end")
lines.append("")

# 28 Specs
SPECS_META = [
    ("WARRIOR", "arms",         "武器战士", "武器", 1, "str_2h"),
    ("WARRIOR", "fury",         "狂暴战士", "狂暴", 2, "str_dw"),
    ("WARRIOR", "protection",   "防护战士", "防战", 3, "tank_plate"),
    ("PALADIN", "holy",         "神圣骑士", "奶骑", 1, "healer"),
    ("PALADIN", "protection",   "防护骑士", "防骑", 2, "tank_plate"),
    ("PALADIN", "retribution",  "惩戒骑士", "惩戒", 3, "str_2h"),
    ("HUNTER",  "beastmastery", "兽王猎人", "兽王", 1, "ranged_agi"),
    ("HUNTER",  "marksmanship", "射击猎人", "射击", 2, "ranged_agi"),
    ("HUNTER",  "survival",     "生存猎人", "生存", 3, "ranged_agi"),
    ("ROGUE",   "assassination","刺杀潜行者","刺杀", 1, "agi_dw"),
    ("ROGUE",   "combat",       "战斗潜行者","战斗", 2, "agi_dw"),
    ("ROGUE",   "subtlety",     "敏锐潜行者","敏锐", 3, "agi_dw"),
    ("PRIEST",  "discipline",   "戒律牧师", "戒律", 1, "healer"),
    ("PRIEST",  "holy",         "神圣牧师", "神牧", 2, "healer"),
    ("PRIEST",  "shadow",       "暗影牧师", "暗牧", 3, "caster_dps"),
    ("SHAMAN",  "elemental",    "元素萨满", "元素", 1, "caster_dps"),
    ("SHAMAN",  "enhancement",  "增强萨满", "增强", 2, "str_2h"),
    ("SHAMAN",  "restoration",  "恢复萨满", "奶萨", 3, "healer"),
    ("MAGE",    "arcane",       "奥术法师", "奥法", 1, "caster_dps"),
    ("MAGE",    "fire",         "火焰法师", "火法", 2, "caster_dps"),
    ("MAGE",    "frost",        "冰霜法师", "冰法", 3, "caster_dps"),
    ("WARLOCK", "affliction",   "痛苦术士", "痛苦", 1, "caster_dps"),
    ("WARLOCK", "demonology",   "恶魔术士", "恶魔", 2, "caster_dps"),
    ("WARLOCK", "destruction",  "毁灭术士", "毁灭", 3, "caster_dps"),
    ("DRUID",   "balance",      "平衡德鲁伊","鸟德", 1, "caster_dps"),
    ("DRUID",   "feralcat",     "野性猫德", "猫德", 2, "feral_dps"),
    ("DRUID",   "feralbear",    "野性熊坦", "熊坦", 2, "tank_bear"),
    ("DRUID",   "restoration",  "恢复德鲁伊","奶德", 3, "healer"),
]

lines.append("G.PREP_SPECS = {")
for cls, sp, nm, sh, tab, prof in SPECS_META:
    key = f"{cls}:{sp}"
    lines.append(f'    {{ key = "{key}", class = "{cls}", spec = "{sp}", name = "{nm}", short = "{sh}", tab = {tab}, profileKey = "{prof}" }},')
lines.append("}")
lines.append("G.PREP_SPEC_BY_KEY = {}")
lines.append("for _, sp in ipairs(G.PREP_SPECS) do G.PREP_SPEC_BY_KEY[sp.key] = sp end")
lines.append("")

# Collect all item names for reagents & consumables so we have instant Chinese names before cache warms
item_name_table = {}
for row in RAID_CONSUMABLES:
    iid, cat, nm, desc, qty = row[0], row[1], row[2], row[3], row[4]
    if iid in zh_item and iid not in (8410, 8412, 8423, 13447, 21151):
        item_name_table[iid] = zh_item[iid]
    else:
        item_name_table[iid] = EXTRA_ZH_ITEMS.get(iid) or zh_item.get(iid) or nm

# ENCHANT_DB
lines.append("G.ENCHANT_DB = {")
missing_check = []
seen_spells = set()
for sid in CURATED_SPELLS:
    if sid in seen_spells:
        continue
    seen_spells.add(sid)
    row = fojji_rows.get(sid)
    if not row:
        missing_check.append(sid)
        continue
    eff = row["effect"]
    zh_nm = zh_spell.get(sid) or EXTRA_ZH_SPELLS.get(sid)
    if not zh_nm:
        raise ValueError(f"Missing verified zhCN enchant name for spell {sid}: {row['en']}")
    stats_cn = format_stats_cn(row["stats"], row["text"])
    phase = 2 if ("p2" in row["notes"]) else 1

    # Determine weaponKind / slots
    raw_slots = row["slots"].split()
    wkind = None
    norm_slots = []
    for tok in raw_slots:
        if tok in ("weapon", "twohand", "shield", "held"):
            wkind = tok
            if tok == "weapon":
                norm_slots.extend(["mainhand", "offhand"])
            elif tok == "twohand":
                norm_slots.append("mainhand")
            else:
                norm_slots.append("offhand")
        elif tok == "ranged":
            wkind = "scope"
            norm_slots.append("ranged")
        else:
            norm_slots.append(tok)

    item_id = row["item"]
    reagents = []
    if sid in QUEST_MATS:
        kind = "quest"
        reagents = QUEST_MATS[sid]
        src_hint = QUEST_HINTS.get(sid, "任务/声望兑换")
    elif item_id > 0:
        if sid in QUEST_HINTS or phase == 2 and ("drop:" in row["src"] or "quest:" in row["src"]):
            kind = "quest"
            src_hint = QUEST_HINTS.get(sid, "团本/声望兑换（非AH成品）")
        else:
            kind = "item"
            src_hint = "AH 直购成品（可直接使用）"
            item_name_table[item_id] = get_item_zh(item_id)
    elif sid in df_reagents:
        kind = "enchant"
        reagents = df_reagents[sid]
        src_hint = "附魔师代工（自动拆解原材料）"
    else:
        kind = "enchant"
        src_hint = "附魔师代工"
        missing_check.append(sid)

    for riid, _, _ in reagents:
        item_name_table[riid] = get_item_zh(riid)

    slot_lua = "{ " + ", ".join(f'{s} = true' for s in dict.fromkeys(norm_slots)) + " }"
    if reagents:
        rg_lua = "{ " + ", ".join(
            f"{{ id = {riid}, count = {rcnt}" + (", bop = true }" if rbop else " }")
            for riid, rcnt, rbop in reagents
        ) + " }"
    else:
        rg_lua = "nil"

    wkind_lua = f'"{wkind}"' if wkind else "nil"
    item_lua = str(item_id) if item_id > 0 else "nil"

    lines.append(
        f'    [{sid}] = {{ spell = {sid}, effect = {eff}, name = {lua_str(zh_nm)}, stats = {lua_str(stats_cn)}, '
        f'kind = "{kind}", phase = {phase}, wkind = {wkind_lua}, itemID = {item_lua}, '
        f'slots = {slot_lua}, reagents = {rg_lua}, hint = {lua_str(src_hint)} }},'
    )
lines.append("}")
lines.append("")
lines.append("G.ENCHANT_BY_EFFECT = {}")
lines.append("for _, e in pairs(G.ENCHANT_DB) do")
lines.append("    G.ENCHANT_BY_EFFECT[e.effect] = G.ENCHANT_BY_EFFECT[e.effect] or {}")
lines.append("    G.ENCHANT_BY_EFFECT[e.effect][#G.ENCHANT_BY_EFFECT[e.effect] + 1] = e")
lines.append("end")
lines.append("")

# SPEC_ENCHANTS
lines.append("G.SPEC_ENCHANTS = {")
for sp_key, info in SPEC_ENCHANTS.items():
    lines.append(f'    ["{sp_key}"] = {{ source = {lua_str(info["source"])}, slots = {{')
    for s_key, s_list in info["slots"].items():
        if s_list:
            ids_str = ", ".join(str(x) for x in s_list)
            lines.append(f'        {s_key} = {{ {ids_str} }},')
    lines.append("    } },")
lines.append("}")
lines.append("")

# RAID CONSUMABLE CATEGORIES & CATALOG
lines.append("G.RAID_SUPPLY_CATS = {")
RAID_CATS = [
    (1, "flask",   "合剂",         "合剂", "2小时强力增益，死亡不消失（含P1经典与P2+海山合剂）"),
    (2, "elixir",  "战斗/守护药剂", "药剂", "互斥组合自动比价：猫鼬+强力 / 灰熊+强敏 / 密集阵 / 暴击药"),
    (3, "potion",  "爆发/应急药水", "药水", "大蓝大红、爆发药水、石盾符文（抗性/驱散按需自选）"),
    (4, "food",    "满级增益料理", "料理", "P1顶级料理自动比价（海龟/蛤蜊、雄鹿/熊肉、炖龙虾/鲑鱼）"),
    (5, "weapon",  "武器涂油/磨刀", "武器", "P1致密磨刀/平衡石、巫师油、次级法力油与职业专属"),
    (6, "utility", "工程/炸药道具", "工程", "自动识别工程学：工兵炸药 / 免工程灵巧炸药与手榴弹"),
    (7, "other",   "其他",         "其他", "卷轴、魂能、龙息红椒、诅咒之地/赞扎、绷带与杂项增强"),
]
for idx, key, nm, sh, hint in RAID_CATS:
    lines.append(f'    {{ index = {idx}, key = "{key}", name = "{nm}", short = "{sh}", hint = "{hint}", slotHint = "{hint}" }},')
lines.append("}")
lines.append("")

lines.append("G.RAID_ROLE_PACKS = {")
for pk in RAID_ROLE_PACKS:
    it_str = ", ".join(str(x) for x in pk["items"])
    gr_str = ", ".join(lua_str(x) for x in pk["groups"])
    ci = pk.get("classItems")
    if ci:
        ci_parts = []
        for c_k, c_list in ci.items():
            ci_parts.append(f'{c_k} = {{ ' + ', '.join(str(x) for x in c_list) + ' }')
        ci_lua = ", classItems = { " + ", ".join(ci_parts) + " }"
    else:
        ci_lua = ""
    lines.append(
        f'    {{ key = {lua_str(pk["key"])}, name = {lua_str(pk["name"])}, short = {lua_str(pk["short"])}, '
        f'group = {lua_str(pk["group"])}, desc = {lua_str(pk["desc"])}, '
        f'items = {{ {it_str} }}, groups = {{ {gr_str} }}{ci_lua} }},'
    )
lines.append("}")
lines.append("G.RAID_ROLE_PACK_BY_KEY = {}")
lines.append("for _, pk in ipairs(G.RAID_ROLE_PACKS) do G.RAID_ROLE_PACK_BY_KEY[pk.key] = pk end")
lines.append("")
lines.append("G.SPEC_DEFAULT_PACK = {")
for sp_k, pk_k in SPEC_DEFAULT_PACK.items():
    lines.append(f'    [{lua_str(sp_k)}] = {lua_str(pk_k)},')
lines.append("}")
lines.append("")

lines.append("G.RAID_CONSUMABLES = {")
for row in RAID_CONSUMABLES:
    iid, cat, nm, desc, dqty = row[0], row[1], row[2], row[3], row[4]
    flags = row[5] if len(row) > 5 and isinstance(row[5], dict) else {}
    real_nm = EXTRA_ZH_ITEMS.get(iid) or zh_item.get(iid) or nm
    # Prefer official zh_item for standard items, keep explicit disambiguated fallback for 13447/8410/etc.
    if iid in zh_item and iid not in (8410, 8412, 8423, 13447, 21151):
        real_nm = zh_item[iid]
    parts = [
        f'id = {iid}',
        f'cat = "{cat}"',
        f'name = {lua_str(real_nm)}',
        f'desc = {lua_str(desc)}',
        f'defaultQty = {dqty}',
        f'phase = {flags.get("phase", 1)}',
    ]
    if flags.get("bop"):
        parts.append('bop = true')
    if flags.get("eng"):
        parts.append('eng = true')
    if flags.get("noEng"):
        parts.append('noEng = true')
    if flags.get("cls"):
        parts.append(f'class = "{flags["cls"]}"')
    if flags.get("situational"):
        parts.append('situational = true')
    if flags.get("tags"):
        t_lua = "{ " + ", ".join(f'{t} = true' for t in flags["tags"]) + " }"
        parts.append(f'tags = {t_lua}')
    lines.append(f'    [{iid}] = {{ ' + ', '.join(parts) + ' },')
lines.append("}")
lines.append("")

lines.append("G.RAID_CHOICE_GROUPS = {")
for gkey, gdef in RAID_CHOICE_GROUPS.items():
    mw = ", matchWeapon = true" if gdef.get("matchWeapon") else ""
    lines.append(f'    ["{gkey}"] = {{ key = "{gkey}", name = {lua_str(gdef["name"])}, summary = {lua_str(gdef["summary"])}{mw}, options = {{')
    for opt in gdef["options"]:
        it_str = ", ".join(str(x) for x in opt["items"])
        bo = ", budgetOnly = true" if opt.get("budgetOnly") else ""
        lines.append(f'        {{ key = "{opt["key"]}", label = {lua_str(opt["label"])}, items = {{ {it_str} }}{bo} }},')
    lines.append("    } },")
lines.append("}")
lines.append("")

lines.append("G.SPEC_CONSUMABLES = {")
for sp_key, preset in SPEC_CONSUMABLES.items():
    c_str = ", ".join(str(x) for x in preset["core"])
    rg_str = ", ".join(lua_str(x) for x in preset["raidGroups"])
    d_str = ", ".join(str(x) for x in preset["dungeon"])
    dg_str = ", ".join(lua_str(x) for x in preset["dungeonGroups"])
    e_str = ", ".join(str(x) for x in preset["extra"])
    lines.append(
        f'    ["{sp_key}"] = {{ core = {{ {c_str} }}, raidGroups = {{ {rg_str} }}, '
        f'dungeon = {{ {d_str} }}, dungeonGroups = {{ {dg_str} }}, extra = {{ {e_str} }} }},'
    )
lines.append("}")
lines.append("")

# Pre-populated zhCN item names & tracked item ID set for Scan.lua price capture
lines.append("G.PREP_ITEM_NAMES = {")
for iid in sorted(item_name_table):
    lines.append(f'    [{iid}] = {lua_str(item_name_table[iid])},')
lines.append("}")
lines.append("")
lines.append("-- Item IDs whose AH unit prices should be captured during AllSet full scans")
lines.append("G.prepTrackedItemIDs = {}")
lines.append("for iid in pairs(G.PREP_ITEM_NAMES) do G.prepTrackedItemIDs[iid] = true end")
lines.append("for iid in pairs(G.RAID_CONSUMABLES) do G.prepTrackedItemIDs[iid] = true end")
lines.append("")

OUT_LUA.write_text("\n".join(lines), encoding="utf-8")
print(f"Generated {OUT_LUA} ({len(lines)} lines)")
print(f"  Enchants: {len(seen_spells)}, Missing: {missing_check}")
print(f"  Specs: {len(SPEC_ENCHANTS)}, Raid Consumables: {len(RAID_CONSUMABLES)}, Tracked Items: {len(item_name_table)}")
