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
import json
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

# WoW Forever hotfix (2026-12-08) reduced these reagent counts; DungeonsForeverProf may
# still export the old values. Source: https://www.wowhead.com/forever/news/massive-crafting-cost-nerfs-in-wow-forever-384156
# spell -> {itemID: (old, new)}. Drop an entry once the upstream export carries the new count.
REAGENT_HOTFIX = {
    1249019: {11178: (4, 2)},                               # 附魔项链 - 力量
    1249059: {11178: (8, 2), 249430: (4, 2)},               # 附魔项链 - 敏捷
    1249057: {11178: (3, 2), 249409: (4, 2), 249430: (4, 2)},  # 附魔项链 - 法术强度
    1249058: {11178: (5, 2)},                               # 附魔项链 - 治疗强度
    1249060: {249409: (4, 2), 249430: (4, 2)},              # 附魔项链 - 偏斜
    1248640: {7076: (4, 2)},                                # 附魔手套 - 超强力量
    1213622: {12735: (2, 1), 13180: (5, 2)},                # 附魔手套 - 神圣能量
    1213626: {12753: (2, 1)},                               # 附魔手套 - 奥术强化
    1248607: {20725: (4, 2), 248819: (4, 2)},               # Enchant 2H Weapon - Mighty Spell Power
    1248805: {249409: (4, 2)},                              # 附魔武器 - 启示
}
for sid, fixes in REAGENT_HOTFIX.items():
    rgs = df_reagents.get(sid)
    if rgs is None:
        continue
    for idx, (iid, cnt, bop) in enumerate(rgs):
        if iid in fixes:
            old, new = fixes[iid]
            if cnt not in (old, new):
                raise SystemExit(f"REAGENT_HOTFIX {sid}/{iid}: upstream count {cnt}, expected {old} or {new}")
            rgs[idx] = (iid, new, bop)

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
    11734: "坚韧圣典",
    11736: "恢复圣典",
    11737: "贪婪圣典",
    11754: "黑钻石",
    11751: "燃烧精华",
    11753: "卡加尔之眼",
    11567: "尖刺水晶",
    11951: "鞭根块茎",
    11952: "夜龙之息",
    11564: "防御水晶",
    11563: "精神水晶",
    11752: "被折磨者的血液",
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
    7676: "蓟叶茶",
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
    18169: "火焰黎明衬肩",
    18170: "冰霜黎明衬肩",
    18171: "奥术黎明衬肩",
    18172: "自然黎明衬肩",
    18173: "暗影黎明衬肩",
    18182: "多彩黎明衬肩",
    19782: "力量的证明",
    19783: "调和的徽记",
    19784: "死亡的拥抱",
    19785: "猎鹰的召唤",
    19786: "巫毒的警觉",
    19787: "魔法的视域",
    19788: "不祥的妖术",
    19789: "预言的光环",
    19790: "灵魂的安抚",
    20076: "赞达拉魔精徽记",
    20077: "赞达拉力量徽记",
    20078: "赞达拉宁静徽记",
    23545: "天灾的力量",
    23547: "天灾的活力",
    23548: "天灾的威严",
    23549: "天灾的坚韧",
    # Forever item tooltips, used for enhancements whose use-spell has a generic name.
    6041: "钢质武器链",
    6043: "铁质平衡锤",
    7969: "秘银马刺",
    10548: "狙击瞄准镜",
    11622: "次级冥思秘药",
    11642: "次级体质秘药",
    11643: "次级坚韧秘药",
    11644: "次级适应秘药",
    11645: "次级贪婪秘药",
    11646: "次级贪婪秘药",
    11647: "次级贪婪秘药",
    11648: "次级贪婪秘药",
    11649: "次级贪婪秘药",
    12645: "瑟银盾刺",
    15564: "毛皮护甲片",
    18251: "熔火护甲片",
    18283: "比兹尼克247x128精确瞄准镜",
    18329: "急速秘药",
    18330: "专注秘药",
    18331: "防护秘药",
    22635: "野性戒卫",
    22636: "寒冰戒卫",
    22638: "暗影戒卫",
    252487: "秘法毛皮护甲片",
    252488: "力效毛皮护甲片",
    279258: "蛮皮护甲片",
    279272: "安全型超级精确瞄准镜",
}

EXTRA_ZH_SPELLS = {
    # Forever zh-Hans recipe index, matched by spell ID (formula items 249525, 249526, 249523):
    # https://wowforevertalent.com/zh-hans/professions/enchanting/
    1248607: "附魔双手武器 - 强效法术能量",
    1248636: "附魔双手武器 - 强效治疗能量",
    1248668: "附魔双手武器 - 力量",
}

# Wowhead Forever quests 7483–7485, 4463 and 4481–4484; bound materials stay out of AH shopping.
QUEST_MATS = {
    22840: [(18332, 1, False), (18335, 1, False), (14344, 2, False), (12938, 2, True)],
    22844: [(18333, 1, False), (18335, 1, False), (14344, 4, False), (12753, 2, True)],
    22846: [(18334, 1, False), (18335, 1, False), (14344, 2, False), (12735, 1, True)],
    15389: [(11733, 1, False), (11754, 1, False), (8411, 1, True), (11952, 4, True)],
    15391: [(11734, 1, False), (11754, 1, False), (11564, 4, True), (11753, 1, True)],
    15394: [(11736, 1, False), (11754, 1, False), (11567, 4, True), (11751, 1, True)],
    15340: [(11732, 1, False), (11754, 1, False), (8424, 1, True), (11752, 1, True)],
    15397: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11563, 4, True)],
    15400: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11563, 4, True)],
    15402: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11563, 4, True)],
    15404: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11563, 4, True)],
    15406: [(11737, 1, False), (11754, 1, False), (11951, 4, True), (11563, 4, True)],
}

QUEST_HINTS = {
    22840: "厄运之槌图书馆任务兑换（急速圣典）",
    22844: "厄运之槌图书馆任务兑换（专注圣典）",
    22846: "厄运之槌图书馆任务兑换（防护圣典）",
    15389: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15391: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15394: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15340: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15397: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15400: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15402: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15404: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    15406: "燃烧平原马瑟迪斯任务兑换（另付30金）",
    22593: "银色黎明崇敬，完成黎明衬肩任务后购买",
    22594: "银色黎明崇敬，完成黎明衬肩任务后购买",
    22596: "银色黎明崇敬，完成黎明衬肩任务后购买",
    22597: "银色黎明崇敬，完成黎明衬肩任务后购买",
    22598: "银色黎明崇敬，完成黎明衬肩任务后购买",
    22599: "银色黎明崇拜声望兑换",
    28161: "祖尔格拉布找无眠者赞扎，以急速、专注或防护秘药任一份兑换",
    28163: "东瘟疫之地圣光之愿礼拜堂任务兑换",
    28165: "东瘟疫之地圣光之愿礼拜堂任务兑换",
}

STAT_CN = {
    "STR": "力量", "AGI": "敏捷", "STA": "耐力", "INT": "智力", "SPI": "精神",
    "AP": "攻强", "RAP": "远程攻强", "SP": "法术强度", "HEAL": "治疗",
    "SP_FIRE": "火伤", "SP_FROST": "冰伤", "SP_SHADOW": "暗伤",
    "SP_NATURE": "自然伤", "SP_ARCANE": "奥伤", "SP_HOLY": "神圣伤",
    "HIT": "%命中", "CRIT": "%暴击", "HASTE": "%急速", "ATKSPEED": "%攻速",
    "DEF": "防御", "DODGE": "%躲闪", "BLOCK": "%格挡", "BLOCKVAL": "格挡值",
    "ARMOR": "护甲", "MP5": "回蓝/5秒", "WDMG": "武器伤害",
    "HEALTH": "生命", "MANA": "法力",
    "FIRE": "火抗", "FROST": "冰抗", "SHADOW": "暗抗", "NATURE": "自然抗", "ARCANE": "奥抗",
}

EFFECT_TEXT_CN = {
    "Crusader": "攻击触发：回复75–125点生命，力量+100，持续15秒",
    "Subtlety": "威胁值 -2%",
    "Threat +2%": "威胁值 +2%",
    "Minor Speed Increase": "移动速度 +4%",
    "Speed Increase": "移动速度 +8%",
    "Insight": "施法有几率使精神提高100%，持续10秒",
    "Revelation": "非周期法术未暴击时有几率使下次非周期法术暴击率提高100%，自身暴击率越高越难触发",
    "Recovery": "攻击被躲闪或招架时回复5%最大生命值，每10秒至多一次",
    "Absorption": "被击中时有25%几率吸收50点伤害，每5秒至多一次",
    "Thorium Spike (20-30)": "格挡反伤 20-30",
    "Immune to Disarm": "免疫缴械",
    "Mithril Spurs": "骑乘速度 +4%",
}

# These effects distinguish spell hit/crit from other attacks in their Forever tooltips.
SPELL_STAT_LABELS = {24164: {"HIT": "%法术命中"}, 29467: {"CRIT": "%法术暴击"}}

def format_stats_cn(stats_str, text_str, spell_id):
    if stats_str:
        # Check for All Stats / All Resist shortcuts
        kv = {}
        for k, v in re.findall(r'([A-Z0-9_]+)=(-?[\d.]+)', stats_str):
            kv[k] = v
        # Forever build 1.60.1.71346, effect 1503. Older simulator exports still say +100.
        # https://maxdps.com/forever/patch-notes/1-60-1-71346
        if spell_id == 15389 and kv.get("HEALTH") == "100":
            kv["HEALTH"] = "150"
        if all(k in kv for k in ("STR", "AGI", "STA", "INT", "SPI")) and len({kv[k] for k in ("STR", "AGI", "STA", "INT", "SPI")}) == 1:
            return f"+{kv['STR']} 全属性"
        if all(k in kv for k in ("FIRE", "NATURE", "FROST", "SHADOW", "ARCANE")) and len({kv[k] for k in ("FIRE", "NATURE", "FROST", "SHADOW", "ARCANE")}) == 1:
            return f"+{kv['FIRE']} 全抗性"
        # The simulator stores common spell power plus *additional* healing.
        # The spell tooltip gives total healing and spell damage separately.
        labels = SPELL_STAT_LABELS.get(spell_id, {})
        if "SP" in kv and "HEAL" in kv:
            kv["HEAL"] = f"{float(kv['SP']) + float(kv['HEAL']):g}"
            labels = {**labels, "SP": "法伤"}
        parts = []
        skip_rap = ("AP" in kv and "RAP" in kv and kv["AP"] == kv["RAP"])
        for k, v in kv.items():
            if skip_rap and k == "RAP":
                continue
            lbl = labels.get(k, STAT_CN.get(k, k))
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
# 2. Extra manual choices from the former presets, including later phases.
# Format per slot: list of spellIDs in priority order (P1 first; P2 appended if relevant).
# Weapon slots carry BOTH 2H and 1H choices so engine auto-picks matching equipped weapon!
# ---------------------------------------------------------------------------
MANUAL_ENCHANTS = {
    # === WARRIOR ===
    "WARRIOR:arms": {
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
# Explicit level-60 guide order, separate from the choices available in the slot picker.
SPEC_ENCHANTS = json.loads(Path(__file__).with_name("wowhead_enchants.json").read_text(encoding="utf-8"))
assert SPEC_ENCHANTS.keys() == MANUAL_ENCHANTS.keys()
# Where a guide gives a single rank, allow only the adjacent rank of the same effect for budgeting.
NEXT_ENCHANT_RANK = {
    1219587: 13882, 20014: 13794, 20015: 13746,  # cloak
    20025: 13941, 20028: 13917,                # chest
    1248599: 1248500, 20010: 13939, 20011: 13945, 1248661: 20008, 23802: 1248498,  # bracers
    1248640: 20013, 20013: 13887, 20012: 13815,  # gloves
    20023: 13935, 20020: 13836, 1328948: 13890,  # boots
    1248636: 22750, 1219580: 1248607, 1219581: 20017,  # weapons and shields
    1254770: 1254767, 12460: 12459,             # armor kits and scopes
}
for guide in SPEC_ENCHANTS.values():
    for spells in guide["slots"].values():
        for sid in spells:
            if sid not in CURATED_SPELLS:
                CURATED_SPELLS.append(sid)
for sid in NEXT_ENCHANT_RANK.values():
    if sid not in CURATED_SPELLS:
        CURATED_SPELLS.append(sid)

# 3. Endgame Forever Consumables Catalog (verified 16001 IDs from ForeverDB,
#    DungeonsForeverProf, live Forever P1 AH data & 蜗牛药剂合剂解析)
# Format: (id, cat, fallbackName, fallbackDesc, defaultQty[, flagsDict])
#   flags: phase (1=current availability, 2=P2+ filter), bop (True),
#          eng (True=requires Engineering), noEng (True=usable without Engineering),
#          cls ("MAGE"/"ROGUE"/"HUNTER"/"WARRIOR"), situational (True=Boss/manual),
#          tags (list of mutual-exclusion stat slots, e.g. ["crit","agi"])
# ---------------------------------------------------------------------------
RAID_CONSUMABLES = [
    # --- Flasks ---
    (13510,  "flask",   "泰坦合剂",         "使玩家的生命值上限提高1200点，持续2小时", 2, {"tags": ["flask"]}),
    (13512,  "flask",   "超级能量合剂",     "使法术和魔法效果所造成的伤害提高最多150点，持续2小时", 2, {"tags": ["flask"]}),
    (13511,  "flask",   "精炼智慧合剂",     "使玩家的法力值上限提高2000点，持续2小时", 2, {"tags": ["flask"]}),
    (13513,  "flask",   "多重抗性合剂",     "使你对所有魔法的抗性提高25点，持续2小时", 2, {"situational": True, "tags": ["flask"]}),
    (274274, "flask",   "自然侵攻合剂",     "使你的耐力提高30点。在海加尔山、海加尔峰和深穴内，你还会获得2%的爆击几率。持续2小时", 2, {"tags": ["flask"], "regional": True}),
    (274275, "flask",   "自然精确合剂",     "使你的耐力提高30点。在海加尔山、海加尔峰和深穴内，你的攻击被躲闪或招架的几率还会降低2%。持续2小时", 2, {"tags": ["flask"], "regional": True}),
    (274273, "flask",   "自然精准合剂",     "使你的耐力提高30点。在海加尔山、海加尔峰和深穴内，你还会获得2%的命中几率。持续2小时", 2, {"tags": ["flask"], "regional": True}),
    (274276, "flask",   "自然迅捷合剂",     "使你的耐力提高30点。在海加尔山、海加尔峰和深穴内，你还会获得2%的急速。持续2小时", 2, {"tags": ["flask"], "regional": True}),
    (13506,  "flask",   "石化合剂",         "石化1分钟，免疫伤害，期间无法移动、攻击或施法", 1, {"situational": True, "tags": ["flask"]}),

    # --- Elixirs and Juju, resolved per stat ---
    # CN 2026-12-12: 30-minute stat elixirs now last 1 hour, both firewaters 30 minutes.
    # https://wow.blizzard.cn/news/24315281/index.html
    (13452,  "elixir",  "猫鼬药剂",         "敏捷 +25，暴击 +2%，持续1小时", 5, {"effects": {"agi": 25, "crit": 2}}),
    (9187,   "elixir",  "强效敏捷药剂",     "使敏捷提高25点，持续1小时", 5, {"effects": {"agi": 25}}),
    (250351, "elixir",  "灰熊药剂",         "力量 +25，暴击 +2%，持续1小时", 5, {"effects": {"str": 25, "crit": 2}}),
    (9206,   "elixir",  "强效力量药剂",     "使你的力量提高25点，持续1小时", 5, {"effects": {"str": 25}}),
    (250350, "elixir",  "凶猛药剂",         "力量和敏捷提高18点，持续1小时", 5, {"situational": True, "effects": {"str": 18, "agi": 18}}),
    (13453,  "elixir",  "蛮力药剂",         "使你的力量和耐力提高18点，持续1小时", 5, {"situational": True, "effects": {"str": 18, "sta": 18}}),
    (250328, "elixir",  "狡诈药剂",         "敏捷和智力提高25点，持续1小时", 5, {"situational": True, "effects": {"agi": 25, "int": 25}}),
    (12820,  "elixir",  "冬泉火酒",         "使你的近战攻击强度提高35点，体型增大，持续30分钟", 5, {"tags": ["firewater"]}),
    (246948, "elixir",  "提纯火酒",         "使你的近战攻击强度提高35点，体型增大，持续30分钟", 5, {"tags": ["firewater"]}),
    (13454,  "elixir",  "强效奥法药剂",     "使你的法术造成的伤害提高最多35点，持续1小时", 5, {"effects": {"spellpower": 35}}),
    (9264,   "elixir",  "暗影之力药剂",     "使你的暗影法术造成的伤害提高40点，持续1小时", 5, {"effects": {"shadow": 40}}),
    (250343, "elixir",  "自然能量药剂",     "自然法术伤害提高最多40点，持续1小时", 5, {"effects": {"nature": 40}}),
    (21546,  "elixir",  "神圣能量药剂",     "使法术的神圣伤害提高最多40点，持续1小时", 5, {"effects": {"holy": 40}}),
    (6373,   "elixir",  "火力药剂",         "使你的火焰法术造成的伤害提高10点，持续1小时", 5, {"effects": {"fire": 10}}),
    (17708,  "elixir",  "冰霜之力药剂",     "法术的冰霜伤害提高最多15点，持续1小时", 5, {"effects": {"frost": 15}}),
    (250333, "elixir",  "强效牧师药剂",     "治疗效果最多提高40点，持续1小时", 5, {"effects": {"healing": 40}}),
    (250341, "elixir",  "强效魔血药剂",     "每5秒恢复20点法力值，持续1小时", 5, {"effects": {"mp5": 20}}),
    (20007,  "elixir",  "魔血药剂",         "每5秒回复12点法力值，持续1小时", 5, {"phase": 2, "effects": {"mp5": 12}}),
    (250336, "elixir",  "邪恶恢复药剂",     "每5秒恢复9点生命值和10点法力值，持续1小时", 5, {"situational": True, "effects": {"hp5": 9, "mp5": 10}}),
    (250337, "elixir",  "夜枭药剂",         "智力 +25，暴击 +2%，持续1小时", 5, {"effects": {"int": 25, "crit": 2}}),
    (250348, "elixir",  "巨鲸药剂",         "精神 +25，暴击 +2%，持续1小时", 5, {"effects": {"spirit": 25, "crit": 2}}),
    (250338, "elixir",  "先知药剂",         "精神 +25，暴击 +2%，持续1小时", 5, {"effects": {"spirit": 25, "crit": 2}}),
    (13447,  "elixir",  "先知药剂(经典)",   "智力和精神提高18点，持续1小时", 5, {"situational": True, "effects": {"int": 18, "spirit": 18}}),
    (9179,   "elixir",  "强效聪颖药剂",     "使智力提高25点，持续1小时", 5, {"situational": True, "effects": {"int": 25}}),
    (250329, "elixir",  "密集阵药剂",       "最大生命值提高400点，护甲值提高500点，持续1小时", 5, {"effects": {"hp": 400, "armor": 500}}),
    (250335, "elixir",  "强效坚韧药剂",     "最大生命值提高400点，持续1小时", 5, {"effects": {"hp": 400}}),
    (13445,  "elixir",  "强效防御药剂",     "护甲值提高450点，持续1小时", 5, {"effects": {"armor": 450}}),
    (9088,   "elixir",  "阿尔萨斯的礼物",   "暗影抗性 +10，受近战攻击时有30%几率使攻击者受到的物理伤害提高8点", 5, {"situational": True}),
    (20004,  "elixir",  "特效巨魔之血药剂", "每5秒回复20点生命值，持续1小时", 5, {"phase": 2, "situational": True, "effects": {"hp5": 20}}),

    # --- Combat, Mana, Protection & Utility Potions ---
    (250943, "potion",  "特效狂乱药水",     "攻击强度提高80点，持续30秒", 10),
    (250937, "potion",  "特效法术爆破药水", "法术伤害提高47点，持续30秒", 10),
    (250949, "potion",  "特效修补药水",     "法术治疗效果提高88点，持续30秒", 10),
    (13442,  "potion",  "强效怒气药水",     "怒气值提高45–75点，力量提高60点，持续20秒", 10, {"classes": ["WARRIOR", "DRUID"]}),
    (13444,  "potion",  "特效法力药水",     "恢复1350–2250点法力值", 15),
    (13446,  "potion",  "特效治疗药水",     "恢复1050–1750点生命值", 10),
    (241650, "potion",  "特效褪色的治疗药水", "恢复2625–2975点生命，随后因中毒或疾病逐渐失去本次治疗量的75%", 10),
    (13455,  "potion",  "强效石盾药水",     "护甲值提高2000点，持续2分钟", 10),
    (20520,  "potion",  "黑暗符文",         "消耗600–1000点生命，恢复900–1500点法力", 10),
    (12662,  "potion",  "恶魔符文",         "消耗600–1000点生命，恢复900–1500点法力", 10, {"bop": True, "situational": True}),
    (7676,   "potion",  "蓟叶茶",           "立即恢复100点能量值", 10, {"classes": ["ROGUE", "DRUID"]}),
    # Situational / Boss-specific potions (NEVER auto-checked in presets!)
    (9224,   "potion",  "屠魔药水",         "使你对恶魔的攻击强度提高180点，持续5分钟", 5, {"situational": True}),
    (250955, "potion",  "屠兽药水",         "对野兽的攻击强度提高180点，持续5分钟", 5, {"situational": True}),
    (250954, "potion",  "元素清除药水",     "对元素生物的法术伤害提高105点，持续5分钟", 5, {"situational": True}),
    (250953, "potion",  "龙火药水",         "对前方造成280点火焰伤害，随后每2秒造成35点伤害，持续8秒", 5, {"situational": True}),
    (250951, "potion",  "腐蚀烟雾药水",     "目标区域形成烟雾，每秒造成31–35点自然伤害，持续12秒", 5, {"situational": True}),
    (250950, "potion",  "毒血药水",         "获得10层毒血，受到流血伤害时向附近敌人传播一层，结束时每层造成325点自然伤害", 5, {"situational": True}),
    (3387,   "potion",  "有限无敌药水",     "饮用者在接下来的6秒内对物理攻击免疫", 5, {"situational": True}),
    (5634,   "potion",  "自由行动药水",     "使你对昏迷和移动限制效果免疫，持续30秒，但并不会解除已有的移动限制效果", 5, {"situational": True}),
    (20008,  "potion",  "活力行动药水",     "使你对昏迷和移动限制效果免疫，持续5秒。同时也会移除已有的昏迷和移动限制效果", 5, {"situational": True}),
    (9030,   "potion",  "滋补药剂",         "每5秒从你身上驱散1个魔法、诅咒、中毒或疾病效果。持续30秒", 5, {"situational": True}),
    (13462,  "potion",  "净化药水",         "尝试移除饮用者身上的一个诅咒/灾祸效果、一个疾病效果和一个中毒效果", 5, {"situational": True}),
    (19440,  "potion",  "特效抗毒药剂",     "解除目标身上的中毒效果，最高可解除65级的毒药", 5, {"situational": True}),
    (18253,  "potion",  "特效活力药水",     "回复1440–1760点法力值和生命值", 5, {"situational": True}),
    (20002,  "potion",  "强效昏睡药水",     "使饮用者进入无梦的睡眠，持续12秒。在这段时间内，饮用者可以回复2100点生命值和2100点法力值", 5, {"situational": True}),
    (2459,   "potion",  "迅捷药水",         "使你的奔跑速度提高50%，持续15秒", 5, {"situational": True}),
    (13458,  "potion",  "强效自然防护药水", "吸收1950–3250点自然伤害，持续2分钟", 5, {"situational": True}),
    (13457,  "potion",  "强效火焰防护药水", "吸收1950–3250点火焰伤害，持续2分钟", 5, {"situational": True}),
    (13459,  "potion",  "强效暗影防护药水", "吸收1950–3250点暗影伤害，持续2分钟", 5, {"situational": True}),
    (13456,  "potion",  "强效冰霜防护药水", "吸收1950–3250点冰霜伤害，持续2分钟", 5, {"situational": True}),
    (13461,  "potion",  "强效奥术防护药水", "吸收1950–3250点奥术伤害。防护效果持续2分钟", 5, {"situational": True}),
    (13460,  "potion",  "强效神圣防护药水", "吸收1950–3250点神圣伤害，持续2分钟", 5, {"situational": True}),

    # --- Endgame Foods, Teas & Stacking Drinks ---
    (250068, "food",    "美味海龟肉汤",     "饱食后耐力提高20点，持续15分钟", 20, {"tags": ["food"]}),
    (250081, "food",    "蛤蜊扁面条",       "饱食后耐力提高20点，持续15分钟", 20, {"tags": ["food"]}),
    (21023,  "food",    "迪尔格的超美味奇美拉肉片", "饱食使耐力提高25点，持续15分钟", 20, {"phase": 2, "tags": ["food"]}),
    (286152, "food",    "板鳞鱼",           "饱食后护甲值提高150点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (250071, "food",    "冒热气的雄鹿排",   "饱食后力量提高20点，持续15分钟", 20, {"tags": ["food"]}),
    (250070, "food",    "熊肉普切塔",       "饱食后力量提高20点，持续15分钟", 20, {"tags": ["food"]}),
    (20452,  "food",    "沙漠肉丸子",       "饱食后力量提高20点，持续15分钟", 20, {"tags": ["food"]}),
    (250069, "food",    "黑椒侧腹肉",       "饱食后敏捷提高20点，持续15分钟", 20, {"tags": ["food"]}),
    (250072, "food",    "迅击肉排",         "饱食后敏捷提高20点，持续15分钟", 20, {"tags": ["food"]}),
    (13933,  "food",    "炖龙虾",           "饱食后法术伤害提高28点，持续15分钟", 20, {"tags": ["food"]}),
    (13935,  "food",    "烤鲑鱼",           "饱食后法术伤害提高28点，持续15分钟", 20, {"tags": ["food"]}),
    (249870, "food",    "先知茶",           "饱食后治疗强度提高44点，持续15分钟", 20, {"tags": ["food"]}),
    (13934,  "food",    "大鱼片",           "饱食后攻击强度提高40点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (13928,  "food",    "烤鱿鱼",           "饱食后爆击几率提高1%，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (13932,  "food",    "水煮阳鳞鲑鱼",     "饱食后攻击强度提高40点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (13931,  "food",    "夜鳞鱼汤",         "饱食后法术伤害提高22点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (249876, "food",    "邪恶冰沙",         "饱食后精神提高20点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (250067, "food",    "蝙蝠肉碎",         "饱食后智力提高20点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (250075, "food",    "史前手撕迅猛龙肉", "饱食后智力提高20点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (250066, "food",    "翱翔的潘普洛纳",   "饱食后智力提高20点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (18254,  "food",    "洛恩塔姆薯块",     "饱食后智力提高15点，持续15分钟", 20, {"situational": True, "tags": ["food"]}),
    (21151,  "food",    "黑标美味朗姆酒",   "使你的耐力提高15点，持续15分钟", 10, {"tags": ["rum"]}),
    (18284,  "food",    "克雷格的烈酒",     "精神提高25点，但智力降低5点，持续15分钟", 10, {"situational": True, "tags": ["rum"]}),

    # --- Weapon Enhancements: Stones, Oils, Mage Imbues & Rogue Poisons ---
    (12404,  "weapon",  "致密磨刀石",       "使锋利武器所造成的伤害提高8点，持续30分钟", 5),
    (12643,  "weapon",  "致密平衡石",       "使钝器的武器伤害提高8点，持续30分钟", 5),
    (18262,  "weapon",  "元素磨刀石",       "使一件近战武器的爆击几率提高2%，持续30分钟", 4, {"phase": 2}),
    (23122,  "weapon",  "神圣磨刀石",       "使用在武器上，使你对亡灵的攻击强度提高100点，效果持续1小时", 4, {"phase": 2}),
    (20750,  "weapon",  "巫师之油",         "涂在武器上，使法术伤害和治疗效果提高最多24点。持续30分钟", 2, {"tags": ["weapon_oil"]}),
    (20747,  "weapon",  "次级法力之油",     "涂在武器上，每5秒为施法者回复10点法力值，并使治疗效果提高最多20点。持续30分钟", 2, {"tags": ["weapon_oil"]}),
    (20746,  "weapon",  "次级巫师之油",     "涂在武器上，使法术伤害和治疗效果提高最多16点。持续30分钟", 2, {"situational": True, "tags": ["weapon_oil"]}),
    (20749,  "weapon",  "卓越巫师之油",     "涂在武器上，使法术伤害和治疗效果提高最多36点，并使法术爆击几率提高1%。持续30分钟", 2, {"phase": 2, "tags": ["weapon_oil"]}),
    (20748,  "weapon",  "卓越法力之油",     "涂在武器上，每5秒为施法者恢复15点法力值，并使治疗法术的效果提高最多30点。持续30分钟", 2, {"phase": 2, "tags": ["weapon_oil"]}),
    (23123,  "weapon",  "神圣巫师之油",     "使用在武器上，使你的法术对亡灵的伤害提高最多60点，持续1小时", 2, {"phase": 2, "tags": ["weapon_oil"]}),
    (3824,   "weapon",  "暗影之油",         "附加在武器上，可以使你在击中敌人时有一定几率对其施放暗影箭III。持续30分钟", 5, {"tags": ["weapon_oil"]}),
    (3829,   "weapon",  "冰霜之油",         "涂在近战武器上之后，有10%的几率在击中敌人时施放寒冰箭。持续30分钟", 5, {"tags": ["weapon_oil"]}),
    # Mage-exclusive Forever Weapon Imbue Scrolls (strictly hidden for non-Mages!)
    (277500, "weapon",  "强效烈焰注入卷轴", "为一把法杖注入魔法，持续1小时，使火焰法术和效果造成的伤害最多提高20点", 4, {"cls": "MAGE", "tags": ["imbue"]}),
    (277501, "weapon",  "强效寒冰注入卷轴", "为一把法杖注入魔法，持续1小时，使冰霜法术和效果造成的伤害最多提高20点", 4, {"cls": "MAGE", "tags": ["imbue"]}),
    (277502, "weapon",  "精确注入卷轴",     "为一把法杖注入魔法，持续1小时，使你的爆击几率提高1.0%", 4, {"cls": "MAGE", "tags": ["imbue"], "situational": True}),
    (277503, "weapon",  "破法注入卷轴",     "为一把法杖注入魔法，持续1小时，使火焰法术和效果造成的伤害提高最多4点", 4, {"cls": "MAGE", "tags": ["imbue"], "situational": True}),
    (277494, "weapon",  "精准注入卷轴",     "为一把法杖注入魔法，持续1小时，使你的法术命中几率提高0.5%", 4, {"cls": "MAGE", "tags": ["imbue"], "situational": True}),
    (277495, "weapon",  "加速注入卷轴",     "为一把法杖注入魔法，持续1小时，使你的伤害性法术有几率提高你使用魔杖的攻击速度", 4, {"cls": "MAGE", "tags": ["imbue"]}),
    (277498, "weapon",  "法力之刃注入卷轴", "为一把匕首注入魔法，持续1小时，使其在击中目标时偶尔会为你恢复法力值", 4, {"cls": "MAGE", "tags": ["imbue"], "situational": True}),
    (277489, "weapon",  "火花注入卷轴",     "为一把剑注入魔法，持续1小时，使你在受到近战攻击时有时会重置火焰冲击的冷却时间", 4, {"cls": "MAGE", "tags": ["imbue"], "situational": True}),
    # Rogue Poisons (strictly hidden for non-Rogues!)
    (8928,   "weapon",  "速效毒药 VI",      "攻击有20%几率立即造成76–100点自然伤害", 20, {"bop": True, "cls": "ROGUE"}),
    (8985,   "weapon",  "致命毒药 IV",      "攻击有30%几率在12秒内造成96点自然伤害，最多叠加5层", 20, {"bop": True, "cls": "ROGUE"}),
    (20844,  "weapon",  "致命毒药 V",       "攻击有30%几率在12秒内造成92点自然伤害，最多叠加5层", 20, {"bop": True, "cls": "ROGUE", "situational": True}),
    (10922,  "weapon",  "致伤毒药 IV",      "攻击有30%几率使目标受到的治疗降低165点，持续15秒，最多叠加5层", 10, {"bop": True, "cls": "ROGUE", "situational": True}),
    (3776,   "weapon",  "致残毒药 II",      "攻击有30%几率使目标减速70%，持续12秒", 10, {"bop": True, "cls": "ROGUE", "situational": True}),
    (9186,   "weapon",  "麻痹毒药 III",     "攻击有20%几率使目标施法时间延长60%，持续14秒", 10, {"bop": True, "cls": "ROGUE", "situational": True}),

    # --- Engineering & No-Eng Explosives / Gadgets (cat = "utility") ---
    (260814, "utility", "安全型号灵巧炸药", "对半径5码范围内的目标造成340–460点火焰伤害", 5, {"noEng": True, "situational": True}),
    (260816, "utility", "简易投掷瑟银手榴弹", "造成300–500点火焰伤害，并使半径3码范围内的目标昏迷，持续3秒。任何伤害都会打断此效果", 10, {"noEng": True, "situational": True}),
    (260817, "utility", "简易投掷暗影炸弹", "造成225–675点火焰伤害，并使半径5码范围内的目标昏迷，持续4秒。任何伤害都会打断此效果", 10, {"noEng": True, "situational": True}),
    (260818, "utility", "简易投掷法力炸弹", "燃烧675–1125点法力，造成相当于燃烧量一半的伤害，并沉默5秒", 10, {"noEng": True, "situational": True}),
    (10646,  "utility", "地精工兵炸药",     "触发之后发生爆炸，对附近的所有敌人造成450–750点火焰伤害，对你造成375–625点伤害", 5, {"eng": True, "situational": True}),
    (18641,  "utility", "致密炸弹",         "对半径5码范围内的目标造成340–460点火焰伤害", 10, {"eng": True, "situational": True}),
    (15993,  "utility", "瑟银手榴弹",       "造成300–500点火焰伤害，并使半径3码范围内的目标昏迷，持续3秒。任何伤害都会打断此效果", 10, {"eng": True, "situational": True}),
    (16005,  "utility", "黑铁炸弹",         "对5码范围内的目标造成火焰伤害并击昏4秒，受到伤害会解除昏迷", 10, {"eng": True, "situational": True}),
    (16040,  "utility", "奥术炸弹",         "燃烧675–1125点法力，造成相当于燃烧量一半的伤害，并沉默5秒", 5, {"eng": True, "situational": True}),
    (18232,  "utility", "修理机器人74A型",  "部署修理机器人，可修理装备和出售物品，持续10分钟", 1, {"eng": True, "situational": True}),

    # --- Other Enhancements: Scrolls, Jujus, Chili, Felwood, Crystals, Blasted Lands, Zanza, Bandages, Ammo, Familiars (cat = "other") ---
    (10305,  "other",   "保护卷轴 IV",      "使目标的护甲提高240点，持续30分钟", 5, {"situational": True}),
    (10310,  "other",   "力量卷轴 IV",      "使目标的力量提高17点，持续30分钟", 5, {"situational": True, "tags": ["str"]}),
    (10309,  "other",   "敏捷卷轴 IV",      "使目标的敏捷提高17点，持续30分钟", 5, {"situational": True, "tags": ["agi"]}),
    (10307,  "other",   "耐力卷轴 IV",      "使目标的耐力提高16点，持续30分钟", 5, {"situational": True}),
    (10308,  "other",   "智力卷轴 IV",      "使目标的智力提高16点，持续30分钟", 5, {"situational": True}),
    (10306,  "other",   "精神卷轴 IV",      "使目标的精神提高15点，持续30分钟", 5, {"situational": True}),
    (12217,  "other",   "龙息红椒",         "在10分钟内有可能在击中敌人时对其喷出烈焰", 10, {"situational": True}),
    (12451,  "other",   "魂能之力",         "使目标的力量提高30点，持续30分钟", 5, {"situational": True, "effects": {"str": 30}, "bop": True}),
    (12460,  "other",   "魂能之击",         "使你的攻击强度提高40点，持续10分钟", 5, {"situational": True, "bop": True, "tags": ["firewater"]}),
    (12450,  "other",   "魂能之速",         "使目标的攻击速度提高3%，持续20秒", 5, {"situational": True, "bop": True}),
    (12455,  "other",   "魂能之灰",         "使你的火焰抗性提高15点，持续10分钟", 5, {"situational": True, "bop": True}),
    (12457,  "other",   "魂能之寒",         "使你的冰霜抗性提高15点，持续10分钟", 5, {"situational": True, "bop": True}),
    (14530,  "other",   "厚符文布绷带",     "在8秒内恢复2000点生命值", 20, {"situational": True}),
    (18042,  "other",   "瑟银之箭",         "远程武器每秒伤害 +17.5", 200, {"cls": "HUNTER"}),
    (15997,  "other",   "瑟银弹",           "远程武器每秒伤害 +17.5", 200, {"cls": "HUNTER", "situational": True}),
    (277493, "other",   "猫魔宠卷轴",       "召唤一只忠诚的猫魔宠，持续1小时。它的存在会使你的智力提高12点", 4, {"cls": "MAGE"}),
    (277483, "other",   "青蛙魔宠卷轴",     "召唤一只忠诚的青蛙魔宠，持续1小时。它的存在会使你的智力提高6点", 4, {"cls": "MAGE", "situational": True}),
    (275069, "other",   "老鼠魔宠卷轴",     "召唤一只忠诚的老鼠魔宠，持续1小时。它的存在会使你的智力提高2点", 4, {"cls": "MAGE", "situational": True}),
    (13180,  "other",   "斯坦索姆圣水",     "对半径10码范围内的亡灵造成438-562点伤害", 5, {"bop": True, "situational": True}),
    # Forever 1.60.1.71346: healing increased, mana unchanged. Wowhead Forever spells
    # 15700, 15701, 23692, 19199, 11732 and 1226814. Tea's tooltip still combines both effects.
    (11951,  "other",   "鞭根块茎",         "恢复875–1125点生命", 10, {"bop": True, "situational": True}),
    (11952,  "other",   "夜龙之息",         "恢复492–570点生命和394–456点法力", 10, {"bop": True, "situational": True}),
    (11564,  "other",   "防御水晶",         "使目标的护甲提高200点，持续30分钟", 5, {"bop": True, "situational": True}),
    (11567,  "other",   "尖刺水晶",         "一层水晶护盾环绕着友方目标，对任何使用近战武器击中他的敌人造成12点伤害。持续10分钟", 5, {"bop": True, "situational": True}),
    (8529,   "other",   "诺格弗格药剂",     "随机获得缓落、缩小或骷髅变身效果", 20, {"bop": True, "situational": True}),
    (13810,  "other",   "神圣太阳果",       "恢复1859点生命，力量提高10点，持续10分钟", 10, {"bop": True, "situational": True, "tags": ["food"]}),
    (13813,  "other",   "神圣太阳果汁",     "恢复4240点法力，精神提高10点，持续10分钟", 10, {"bop": True, "situational": True, "tags": ["food"]}),
    (8410,   "other",   "土狼兴奋剂",       "使用后力量提高25点，效果持续60分钟", 1, {"bop": True, "situational": True, "tags": ["blasted"], "maxQty": 1}),
    (8412,   "other",   "厚甲蝎药粉",       "使用后敏捷提高25点，效果持续60分钟", 1, {"bop": True, "situational": True, "tags": ["blasted"], "maxQty": 1}),
    (8411,   "other",   "肺片鸡尾酒",       "使用后耐力提高25点，效果持续60分钟", 1, {"bop": True, "situational": True, "maxQty": 1, "tags": ["blasted"]}),
    (8423,   "other",   "脑皮层混合饮料",   "使用后智力提高25点，效果持续60分钟", 1, {"bop": True, "situational": True, "maxQty": 1, "tags": ["blasted"]}),
    (8424,   "other",   "砂囊口香糖",       "使用后精神提高25点，效果持续60分钟", 1, {"bop": True, "situational": True, "maxQty": 1, "tags": ["blasted"]}),
    (20079,  "other",   "赞扎之魂",         "精神和耐力各提高50点，持续2小时", 1, {"phase": 2, "bop": True, "situational": True}),
    (20081,  "other",   "赞扎之速",         "移动速度提高20%，持续2小时", 1, {"phase": 2, "bop": True, "situational": True}),
    (20080,  "other",   "赞扎之光",         "自动反射首个攻击性法术，之后有3%几率反射，持续2小时", 1, {"phase": 2, "bop": True, "situational": True}),
    (9172, "potion", "隐形药水", "使饮用者隐形，持续18秒", 5, {"situational": True}),
    (21537, "other", "春节饺子", "每秒恢复总生命值和法力值的4%，持续25秒", 10, {"bop": True}),
    (8007, "other", "法力黄水晶", "恢复775–925点法力值", 1, {"cls": "MAGE", "bop": True, "maxQty": 1}),
    (5513, "other", "法力翡翠", "恢复550–650点法力值", 1, {"cls": "MAGE", "bop": True, "maxQty": 1}),
    (5514, "other", "法力玛瑙", "恢复375–425点法力值", 1, {"cls": "MAGE", "bop": True, "maxQty": 1}),
    # Forever guide and zhCN tooltips, keyed by item ID.
    (9155, "elixir", "奥法药剂", "使你的法术造成的伤害提高最多20点，持续1小时", 5, {'effects': {'spellpower': 20}}),
    (250342, "elixir", "次级奥法药剂", "法术伤害提高最多15点，持续1小时", 5, {'effects': {'spellpower': 15}}),
    (247754, "elixir", "初级奥法药剂", "法术伤害提高最多5点，持续1小时", 5, {'effects': {'spellpower': 5}}),
    (250354, "elixir", "智力药剂", "智力提高10点，持续1小时", 5, {'effects': {'int': 10}}),
    (250353, "elixir", "次级智力药剂", "智力提高6点，持续1小时", 5, {'effects': {'int': 6}}),
    (250347, "elixir", "强效精神药剂", "精神提高18点，持续1小时", 5, {'effects': {'spirit': 18}}),
    (250334, "elixir", "坚韧药剂", "最大生命值提高200点，持续1小时", 5, {'effects': {'hp': 200}}),
    (3825, "elixir", "次级坚韧药剂", "使玩家的生命值上限提高120点，持续1小时", 5, {'effects': {'hp': 120}}),
    (2458, "elixir", "初级坚韧药剂", "使玩家的生命值上限提高27点，持续1小时", 5, {'effects': {'hp': 27}}),
    (250340, "elixir", "次级魔血药剂", "每5秒恢复6点法力值，持续1小时", 5, {'effects': {'mp5': 6}}),
    (250339, "elixir", "初级魔血药剂", "每5秒恢复3点法力值，持续1小时", 5, {'effects': {'mp5': 3}}),
    (3826, "elixir", "巨魔之血药剂", "每5秒恢复12点生命值，持续1小时", 5, {'effects': {'hp5': 12}}),
    (247755, "elixir", "初级威力药剂", "物理伤害提高1点，持续1小时", 5, {'effects': {'physical': 1}}),
    (5206, "elixir", "沼精之根", "使你的攻击伤害提高1点，持续10分钟", 5, {'effects': {'physical': 1}}),
    (19301, "other", "奥特兰克魔法点心", "在30秒内恢复5302点生命值和4240点法力值", 10, {'bop': True}),
    (15723, "other", "糖水茶", "恢复1313–2188点生命和1050–1750点法力", 1, {'bop': True}),
    (5633, "potion", "暴怒药水", "使怒气值提高30到60点", 5, {'classes': ['WARRIOR', 'DRUID']}),
    (277499, "utility", "强效霜爆术卷轴", "对半径5码范围内的所有敌人造成448–568点冰霜伤害", 5, {'cls': 'MAGE'}),
    (18588, "utility", "简易投掷炸弹 II", "对半径5码范围内的目标造成213–287点火焰伤害（前提是炸弹可以正常工作）", 10, {'noEng': True}),
    (9421, "other", "特效治疗石", "立即恢复1800点生命", 1, {'bop': True, 'maxQty': 1}),
    (8008, "other", "法力红宝石", "恢复1000–1200点法力值", 1, {'bop': True, 'maxQty': 1, 'cls': 'MAGE'}),
    (13603, "weapon", "特效法术石", "用暗影能量附魔你的武器，使你的法术急速提高2%，并使你的暗影法术所造成的伤害提高最多21点", 1, {'bop': True, 'maxQty': 1, 'cls': 'WARLOCK', 'tags': ['imbue']}),
    (13701, "weapon", "特效火焰石", "用火焰能量附魔你的武器，使你的法术爆击几率提高2%，并使你的火焰法术所造成的伤害提高最多21点", 1, {'bop': True, 'maxQty': 1, 'cls': 'WARLOCK', 'tags': ['imbue']}),
    (274387, "other", "迅捷羽毛箭", "远程武器每秒伤害 +24.5", 200, {'cls': 'HUNTER'}),
    (274388, "other", "迅捷打击弹", "远程武器每秒伤害 +24.5", 200, {'cls': 'HUNTER'}),
    (13724, "other", "可口的魔法点心", "在30秒内恢复2585点生命值和4240点法力值", 10, {'bop': True}),
    (8079, "other", "魔法晶水", "在30秒内恢复总计4038点法力值", 20, {'bop': True}),
    (267341, "food", "甜爪果酱", "饱食后在海加尔山时移动速度提高15%，持续15分钟", 10, {'tags': ['food']}),
    (227286, "food", "温热的奇特奶油朗姆酒", "使你的耐力提高15点，持续45分钟", 1, {'bop': True, 'tags': ['rum'], 'maxQty': 1}),
    (21114, "food", "黑暗美味朗姆酒", "使你的耐力提高10点，持续15分钟", 10, {'tags': ['rum']}),
    (18269, "food", "戈多克绿酒", "使你的耐力提高10点，持续15分钟", 10, {'bop': True, 'tags': ['rum']}),

]

# Mutually-exclusive auto-priced choice groups (evaluated live from AH prices!)
RAID_CHOICE_GROUPS = {
    "phys_crit_str_agi": {
        "name": "物理暴击+力敏组合",
        "summary": "目标为 +25力量、+25敏捷和一份2%暴击，各项分别取最高值，按拍卖行价格选择组合。",
        "options": [
            {"key": "mongoose_str", "label": "猫鼬+强效力量", "items": [13452, 9206]},
            {"key": "grizzly_agi",  "label": "灰熊+强效敏捷", "items": [250351, 9187]},
            {"key": "mongoose_grizzly", "label": "猫鼬+灰熊（暴击只计一次）", "items": [13452, 250351]},
            {"key": "owl_both",     "label": "夜枭+双属性药", "items": [250337, 9206, 9187], "budgetOnly": True},
            {"key": "whale_both",   "label": "巨鲸+双属性药", "items": [250348, 9206, 9187], "budgetOnly": True},
            {"key": "sages_both",   "label": "先知+双属性药", "items": [250338, 9206, 9187], "budgetOnly": True},
        ],
    },
    "agi_crit": {
        "name": "敏捷+2%暴击药剂",
        "summary": "同效 +25敏捷 +2%暴击，默认使用猫鼬药剂",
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
        "summary": "两种火酒均为 +35攻强、30分钟，自动比价。魂能之击为 +40攻强、10分钟，需自备。",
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
    "food_ap": {
        "name": "攻强料理",
        "summary": "两种饱食均提供40点攻强，按价格选择。",
        "options": [
            {"key": "salmon_ap", "label": "水煮阳鳞鲑鱼", "items": [13932]},
            {"key": "mightfish", "label": "大鱼片", "items": [13934]},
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

# Level-60 recommendations from each spec linked in the Forever stacking guide (2026-12-09).
# https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide
# Five-player presets are smaller local selections from the same guides. Optional items include encounter alternatives.
#   core: fixed recommendations for "★ 团本满配"
#   raidGroups: choice groups auto-resolved by live AH prices in "★ 团本满配"
#   dungeon: fixed recommendations for "日常五人本"
#   dungeonGroups: choice groups auto-resolved in "日常五人本"
#   extra: situational / boss-specific / P2+ optional items (manual check only!)
alcohol_ids = {row[0] for row in RAID_CONSUMABLES if len(row) > 5 and "rum" in row[5].get("tags", ())}


def mk_preset(core, raid_groups, dungeon, dungeon_groups, extra):
    # Keep a guide's explicit alcohol. Fill an empty slot with the stamina rum,
    # and use the raid choice for five-player runs unless they specify their own.
    drink = next((item_id for item_id in core if item_id in alcohol_ids), 21151)
    return {
        "core": core if drink in core else [*core, drink],
        "raidGroups": raid_groups,
        "dungeon": [*dungeon, drink] if alcohol_ids.isdisjoint(dungeon) else dungeon,
        "dungeonGroups": dungeon_groups,
        "extra": extra,
    }

PROTECTION_AND_UTILITY = [13458, 13457, 13459, 13456, 13461, 13460, 3387, 5634, 20008, 2459]
EXPLOSIVES = [10646, 18641, 260814, 260816, 260817, 18588]

SPEC_CONSUMABLES = {
    # === WARRIOR ===
    "WARRIOR:arms": mk_preset(
        core=[13510, 250329, 8410, 13442, 247755, 12217, 11951, 21151],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_str", "weapon_melee"],
        dungeon=[13442],
        dungeon_groups=["phys_crit_str_agi", "food_str", "weapon_melee"],
        extra=[12451, 12460, 3826, 5206, 8412, 250943, 6373, 13454, 3829, 3824, 21151, 13446, 9421, 250335] + PROTECTION_AND_UTILITY + EXPLOSIVES,
    ),
    "WARRIOR:fury": mk_preset(
        core=[13510, 250329, 8410, 13442, 247755, 12217, 11951],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_str", "weapon_melee"],
        dungeon=[13442],
        dungeon_groups=["phys_crit_str_agi", "food_str", "weapon_melee"],
        extra=[12451, 12460, 3826, 5206, 8412, 250943, 6373, 13454, 3829, 3824, 21151, 13446, 9421, 250335] + PROTECTION_AND_UTILITY + EXPLOSIVES,
    ),
    "WARRIOR:protection": mk_preset(
        core=[13510, 21151, 13455, 13446, 12217, 9088, 247755, 8411],
        raid_groups=["phys_crit_str_agi", "tank_defense", "ap_firewater", "food_sta", "weapon_melee"],
        dungeon=[13455, 13446],
        dungeon_groups=["tank_defense", "food_sta", "weapon_melee"],
        extra=[13513, 13506, 274275, 13510, 3824, 3829, 9088, 5206, 250336, 13442, 250951, 250950, 250953, 241650, 9224, 250955, 9421, 15723, 11951, 20520, 12662, 11952, 15993, 16005, 16040, 260818, 227286, 21114, 18269, 8410, 8411, 8412, 20079, 13458, 13457, 13459, 13456, 13461, 13460, 3387, 5634, 20008, 2459, 10646, 18641, 260814, 260816, 260817, 18588, 3826, 13454, 6373],
    ),
    # === PALADIN ===
    "PALADIN:holy": mk_preset(
        core=[13511, 250333, 250341, 250337, 20747, 249870, 13444, 20520],
        raid_groups=[],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[12662, 13446, 250949, 274274, 274276],
    ),
    "PALADIN:protection": mk_preset(
        core=[13510, 21546, 13454, 250341, 21151, 13455, 241650, 13444, 3829, 12217, 9088],
        raid_groups=["agi_crit", "tank_defense", "food_sta", "ap_firewater"],
        dungeon=[13455, 241650, 13444, 3829],
        dungeon_groups=["tank_defense", "food_sta"],
        extra=[13513, 13506, 274275, 13510, 3824, 3829, 9088, 5206, 250336, 250951, 250950, 250953, 241650, 9224, 250955, 9421, 15723, 11951, 20520, 12662, 11952, 15993, 16005, 16040, 260818, 227286, 21114, 18269, 8410, 8411, 8412, 20079, 13458, 13457, 13459, 13456, 13461, 13460, 3387, 5634, 20008, 2459, 10646, 18641, 260814, 260816, 260817, 18588, 13512, 20750, 247755, 250937, 13933, 13935],
    ),
    "PALADIN:retribution": mk_preset(
        core=[13512, 21546, 13454, 250351, 250329, 21151, 250937, 13444, 3824, 12217, 8410, 20520],
        raid_groups=["ap_firewater", "food_sp"],
        dungeon=[21546, 13454, 13444, 3824, 12217],
        dungeon_groups=["food_sp"],
        extra=[3829, 20749, 20750, 12404, 12643, 18262, 8423, 8412, 12662, 12460, 13446, 18269],
    ),
    # === HUNTER ===
    "HUNTER:beastmastery": mk_preset(
        core=[13511, 13452, 8412, 12460, 250341, 250335, 250943, 13444, 12662, 250072, 12217, 274387, 20747],
        raid_groups=[],
        dungeon=[13452, 13444, 250072, 274387, 20747],
        dungeon_groups=[],
        extra=[274274, 274273, 274388, 18042, 15997, 9179, 250338, 20520, 18588, 10646],
    ),
    "HUNTER:marksmanship": mk_preset(
        core=[13511, 13452, 8412, 12460, 250341, 250335, 250943, 13444, 12662, 250072, 12217, 274387, 20747],
        raid_groups=[],
        dungeon=[13452, 13444, 250072, 274387, 20747],
        dungeon_groups=[],
        extra=[274274, 274273, 274388, 18042, 15997, 9179, 250338, 20520, 18588, 10646],
    ),
    "HUNTER:survival": mk_preset(
        core=[13511, 13452, 8412, 12460, 250341, 250335, 250943, 13444, 12662, 250072, 12217, 274387, 9206],
        raid_groups=["weapon_melee"],
        dungeon=[13452, 13444, 250072, 274387],
        dungeon_groups=["weapon_melee"],
        extra=[274274, 274273, 274388, 18042, 15997, 9179, 250338, 20520, 18588, 10646, 274275, 18262, 12404],
    ),
    # === ROGUE ===
    "ROGUE:assassination": mk_preset(
        core=[13510, 250335, 250943, 7676, 8928, 8985, 12217, 8412, 9206],
        raid_groups=["agi_crit", "ap_firewater", "food_ap", "weapon_melee"],
        dungeon=[7676, 8928, 8985],
        dungeon_groups=["agi_crit", "food_agi", "weapon_melee"],
        extra=[12451, 12460, 8410, 274275, 274274, 274273, 274276, 250069, 250072, 250329, 250953, 250951, 250955, 9224, 18262, 20844, 10922, 3776] + PROTECTION_AND_UTILITY + EXPLOSIVES,
    ),
    "ROGUE:combat": mk_preset(
        core=[13510, 250335, 250943, 7676, 8928, 8985, 12217, 8412, 9206],
        raid_groups=["agi_crit", "ap_firewater", "food_ap", "weapon_melee"],
        dungeon=[7676, 8928, 8985],
        dungeon_groups=["agi_crit", "food_agi", "weapon_melee"],
        extra=[12451, 12460, 8410, 274275, 274274, 274273, 274276, 250069, 250072, 250329, 250953, 250951, 250955, 9224, 18262, 20844, 10922, 3776] + PROTECTION_AND_UTILITY + EXPLOSIVES,
    ),
    "ROGUE:subtlety": mk_preset(
        core=[13510, 250335, 250943, 7676, 8928, 8985, 12217, 8412, 9206],
        raid_groups=["agi_crit", "ap_firewater", "food_ap", "weapon_melee"],
        dungeon=[7676, 8928, 8985],
        dungeon_groups=["agi_crit", "food_agi", "weapon_melee"],
        extra=[12451, 12460, 8410, 274275, 274274, 274273, 274276, 250069, 250072, 250329, 250953, 250951, 250955, 9224, 18262, 20844, 10922, 3776] + PROTECTION_AND_UTILITY + EXPLOSIVES,
    ),
    # === PRIEST ===
    "PRIEST:discipline": mk_preset(
        core=[13511, 250333, 250341, 250348, 13444, 20520, 249870, 20747, 18284],
        raid_groups=[],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[274274, 250949, 12662, 249876, 20746, 250338, 250337],
    ),
    "PRIEST:holy": mk_preset(
        core=[13511, 250333, 250341, 250348, 13444, 20520, 249870, 20747, 18284],
        raid_groups=[],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[274274, 250949, 12662, 249876, 20746, 250338, 250337],
    ),
    "PRIEST:shadow": mk_preset(
        core=[13512, 13454, 9264, 250341, 250335, 250937, 13446, 13444, 20520, 20750],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 9264, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[12662, 13724, 8079, 19301],
    ),
    # === SHAMAN ===
    "SHAMAN:elemental": mk_preset(
        core=[13512, 13454, 250343, 6373, 250341, 250937, 13444, 12662, 20750, 8423],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 250343, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[9179, 250347, 20520, 13446, 274274],
    ),
    "SHAMAN:enhancement": mk_preset(
        core=[13512, 250351, 9187, 13454, 250329, 250341, 8410, 13444, 20520, 3824, 13928, 12217],
        raid_groups=["ap_firewater"],
        dungeon=[250351, 9187, 13444, 3824, 13928],
        dungeon_groups=[],
        extra=[12662, 12460, 250067, 9179, 13447, 3829, 6373],
    ),
    "SHAMAN:restoration": mk_preset(
        core=[13511, 250333, 250341, 250338, 13444, 20520, 249870, 20747, 8424, 18284, 250329, 3826],
        raid_groups=[],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[12662, 8423, 249876, 250348, 250337, 250347, 250335, 13445, 250949, 250336, 274274, 274276, 20750, 21151, 19301, 21537, 260817, 10646],
    ),
    # === MAGE ===
    "MAGE:arcane": mk_preset(
        core=[13512, 13454, 250341, 250335, 250937, 13444, 20520, 20750, 277502, 277493, 6373, 8008, 8423],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 13444, 20750, 277502, 8008],
        dungeon_groups=["food_sp"],
        extra=[250954, 12662, 9421, 10305, 250329, 3387, 5634, 2459, 8007, 5513, 5514, 13180, 277499, 18641, 10646, 260814],
    ),
    "MAGE:fire": mk_preset(
        core=[13512, 13454, 250341, 250335, 250937, 13444, 20520, 20750, 277500, 277493, 6373, 8008, 8423],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 13444, 20750, 277500, 8008],
        dungeon_groups=["food_sp"],
        extra=[250954, 12662, 9421, 10305, 250329, 3387, 5634, 2459, 8007, 5513, 5514, 13180, 277499, 18641, 10646, 260814],
    ),
    "MAGE:frost": mk_preset(
        core=[13512, 13454, 250341, 250335, 250937, 13444, 20520, 20750, 277502, 277493, 17708, 8008],
        raid_groups=["caster_crit", "food_sp"],
        dungeon=[13454, 13444, 20750, 277502, 8008],
        dungeon_groups=["food_sp"],
        extra=[250954, 12662, 9421, 10305, 250329, 3387, 5634, 2459, 8007, 5513, 5514, 13180, 277499, 18641, 10646, 260814, 9172],
    ),
    # === WARLOCK ===
    "WARLOCK:affliction": mk_preset(
        core=[13512, 13454, 9264, 250337, 20750, 13603, 250937, 9421],
        raid_groups=["food_sp"],
        dungeon=[13454, 9264, 20750, 13603, 9421],
        dungeon_groups=["food_sp"],
        extra=[13444, 12662, 20520, 250341, 8423, 250335, 18588, 10646, 18641, 274274, 274276, 250338, 250348],
    ),
    "WARLOCK:demonology": mk_preset(
        core=[13512, 13454, 9264, 250337, 20750, 13603, 250937, 9421, 6373],
        raid_groups=["food_sp"],
        dungeon=[13454, 9264, 20750, 13603, 9421],
        dungeon_groups=["food_sp"],
        extra=[13444, 12662, 20520, 250341, 8423, 250335, 18588, 10646, 18641, 274274, 274276, 250338, 250348, 13701],
    ),
    "WARLOCK:destruction": mk_preset(
        core=[13512, 13454, 9264, 250337, 20750, 13701, 250937, 9421, 6373],
        raid_groups=["food_sp"],
        dungeon=[13454, 9264, 20750, 13701, 9421],
        dungeon_groups=["food_sp"],
        extra=[13444, 12662, 20520, 250341, 8423, 250335, 18588, 10646, 18641, 274274, 274276, 250338, 250348],
    ),
    # === DRUID ===
    "DRUID:balance": mk_preset(
        core=[13512, 13454, 250343, 250337, 250341, 250937, 13444, 20520, 20750],
        raid_groups=["food_sp"],
        dungeon=[13454, 250343, 13444, 20750],
        dungeon_groups=["food_sp"],
        extra=[12662, 274273, 274274, 274276, 13511, 13510, 13513, 250338, 250348, 250354, 9179, 20746, 13931, 250066, 2459, 5634, 20008],
    ),
    "DRUID:feralcat": mk_preset(
        core=[13442, 13444, 250341, 250329, 18284, 7676],
        raid_groups=["phys_crit_str_agi", "ap_firewater", "food_agi", "weapon_melee"],
        dungeon=[13442],
        dungeon_groups=["phys_crit_str_agi", "food_agi", "weapon_melee"],
        extra=[13446, 250943, 9224, 250955, 12662, 9421, 20520, 11951, 12451, 12460, 20007, 250335, 3829, 250070, 250071, 20452, 21151, 18269, 8412, 8410, 9088, 12217, 7676, 10646, 18641, 260814, 260816, 260817, 18588],
    ),
    "DRUID:feralbear": mk_preset(
        core=[13510, 21151, 13455, 13446, 250341, 9088, 12217, 247755, 8411],
        raid_groups=["phys_crit_str_agi", "tank_defense", "ap_firewater", "food_sta", "weapon_melee"],
        dungeon=[13455, 13446],
        dungeon_groups=["tank_defense", "food_sta", "weapon_melee"],
        extra=[13513, 13506, 274275, 13510, 3824, 3829, 9088, 5206, 250336, 13442, 250951, 250950, 250953, 241650, 9224, 250955, 9421, 15723, 11951, 20520, 12662, 11952, 15993, 16005, 16040, 260818, 227286, 21114, 18269, 8410, 8411, 8412, 20079, 13458, 13457, 13459, 13456, 13461, 13460, 3387, 5634, 20008, 2459, 10646, 18641, 260814, 260816, 260817, 18588, 267341, 250071, 250070, 7676],
    ),
    "DRUID:restoration": mk_preset(
        core=[13511, 250333, 250341, 250338, 13444, 20520, 249870, 20747, 8424, 18284, 250329, 3826],
        raid_groups=[],
        dungeon=[250333, 250341, 13444, 249870, 20747],
        dungeon_groups=[],
        extra=[12662, 8423, 249876, 250348, 250337, 250347, 250335, 13445, 250949, 250336, 274274, 274276, 20750, 21151, 19301, 21537, 260817, 10646],
    ),
}

# All guide recommendations use item IDs (never recipe/spell IDs). A typo here would
# silently remove a recommended item from both the overview and the shopping list.
catalog_ids = {row[0] for row in RAID_CONSUMABLES}
assert len(catalog_ids) == len(RAID_CONSUMABLES)
assert SPEC_CONSUMABLES.keys() == SPEC_ENCHANTS.keys()
for spec_key, preset in SPEC_CONSUMABLES.items():
    for field in ("core", "dungeon", "extra"):
        missing = set(preset[field]) - catalog_ids
        if missing:
            raise ValueError(f"{spec_key} {field}: unknown item IDs {missing}")
    for group in preset["raidGroups"] + preset["dungeonGroups"]:
        for option in RAID_CHOICE_GROUPS[group]["options"]:
            assert set(option["items"]) <= catalog_ids, (group, option)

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
    item_id = row["item"]
    if item_id:
        zh_nm = zh_item.get(item_id) or EXTRA_ZH_ITEMS.get(item_id)
    else:
        zh_nm = zh_spell.get(sid) or EXTRA_ZH_SPELLS.get(sid)
    if not zh_nm:
        raise ValueError(f"Missing verified zhCN enchant name for spell {sid}: {row['en']}")
    stats_cn = format_stats_cn(row["stats"], row["text"], sid)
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

    # Burning Steppes librams charge 30 gold in addition to their materials.
    fee_lua = "questFee = 300000, " if sid in QUEST_MATS and 15340 <= sid <= 15406 else ""
    lines.append(
        f'    [{sid}] = {{ spell = {sid}, effect = {eff}, name = {lua_str(zh_nm)}, stats = {lua_str(stats_cn)}, '
        f'kind = "{kind}", {fee_lua}phase = {phase}, wkind = {wkind_lua}, itemID = {item_lua}, '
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

# Generate each slot's guide list separately from the manual choices.
lines.append("G.SPEC_ENCHANTS = {")
for sp_key, info in SPEC_ENCHANTS.items():
    lines.append(f'    ["{sp_key}"] = {{ source = {lua_str(info["url"])}, slots = {{')
    for slot, spells in info["slots"].items():
        assert len(spells) == len(set(spells)) and all(s in fojji_rows for s in spells), (sp_key, slot, spells)
        lines.append(f'        {slot} = {{ {", ".join(map(str, spells))} }},')
    lines.append("    }, manual = {")
    for slot, spells in MANUAL_ENCHANTS[sp_key]["slots"].items():
        if spells:
            lines.append(f'        {slot} = {{ {", ".join(map(str, spells))} }},')
    lines.append("    } },")
lines.append("}")
lines.append("G.ENCHANT_NEXT_RANK = {")
for sid, other in NEXT_ENCHANT_RANK.items():
    lines.append(f"    [{sid}] = {other},")
lines.append("}")
lines.append("")

# RAID CONSUMABLE CATEGORIES & CATALOG
lines.append("G.RAID_SUPPLY_CATS = {")
RAID_CATS = [
    (1, "flask",   "合剂",         "合剂", "2小时强力增益，死亡不消失（含经典合剂与自然合剂）"),
    (2, "elixir",  "药剂与魂能", "药剂", "按属性取最高效果；多属性药剂逐项比较，药剂暴击只计一次"),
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
    if flags.get("effects"):
        values = ", ".join(f"{key} = {value}" for key, value in flags["effects"].items())
        parts.append("effects = { " + values + " }")
    if flags.get("maxQty"):
        parts.append(f'maxQty = {flags["maxQty"]}')
    if flags.get("regional"):
        parts.append("regional = true")
    if flags.get("classes"):
        values = ", ".join(f"{cls} = true" for cls in flags["classes"])
        parts.append("classes = { " + values + " }")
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
