"""Build the manual resistance guide from selected, ID-matched game facts.

Run offline with --addons PATH --items PATH. The latter contains individually
verified zhCN records named <itemID>.json from the public game item API
https://wowforever.wclbox.com/api/open/v1/items/{id}. No addon Lua is run.
The optional --candidate-ids mode reads the client's zhCN ItemSparse hotfix
records to shortlist items. The checked snapshot also considered Classic
IDs from https://github.com/nexus-devs/wow-classic-items (data/json/data.json).
Only the current Forever record supplies amounts. Skip missing or removed
records and candidates without an explicit positive resistance line.
Never use client stat allocation weights as actual resistance amounts.
"""
import argparse
import json
import re
import struct
from collections import defaultdict
from pathlib import Path

from build_scenario_catalog import ROOT, SLOT_BY_INVTYPE, fields, game_name, read_local
from build_scenario_names import HEADER, ITEM_SPARSE

DEST = ROOT / "AllSet_Scenarios" / "ResistanceItems.lua"
SCHOOLS = {51: ("火焰", "resFire"), 52: ("冰霜", "resFrost"), 55: ("自然", "resNature"),
           54: ("暗影", "resShadow"), 56: ("奥术", "resArcane")}
CLASS = {"Warrior": 1, "Paladin": 2, "Hunter": 3, "Rogue": 4, "Priest": 5,
         "Shaman": 7, "Mage": 8, "Warlock": 9, "Druid": 11}
PROFESSION = {164: "锻造", 165: "制皮", 171: "炼金", 197: "裁缝", 202: "工程", 333: "附魔"}
EXTRA = {16309, 13371, 18760}
SOURCES = {
    16309: "奥妮克希亚入门任务",
    13371: "黑石塔上层 · 怪物掉落",
    12929: "黑石塔上层 · 烈焰卫士艾博希尔",
    22268: "黑石塔上层 · 达基萨斯将军",
    18403: "奥妮克希亚的头颅 · 任务 #7491 / #7496",
    18404: "奥妮克希亚的头颅 · 任务 #7491 / #7496",
    18406: "奥妮克希亚的头颅 · 任务 #7491 / #7496",
    12968: "黑石塔上层 · 比斯巨兽",
    22340: "黑石塔上层 · 瓦塔拉克公爵",
    13213: "黑石塔下层 · 烟网蛛后",
    18328: "厄运之槌东区 · 奥兹恩",
    17739: "玛拉顿 · 被诅咒的塞雷布拉斯",
    18760: "通灵学院 · 死亡骑士达克雷尔",
    18734: "斯坦索姆 · 苍白的玛勒基",
    22339: "黑石塔上层 · 瓦塔拉克公爵",
    12967: "黑石塔上层 · 比斯巨兽",
    280071: "黑喉要塞 · 不羁之魂",
}


def candidates(path):
    data = path.read_bytes()
    if data[:8] != b"XFTH\x09\x00\x00\x00":
        raise ValueError("Expected a v9 hotfix cache")
    pos, rows = 44, {}
    while pos + HEADER.size <= len(data):
        magic, _, _, _, table, item, size, state = HEADER.unpack_from(data, pos)
        if magic != b"XFTH":
            raise ValueError("Invalid hotfix record")
        pos += HEADER.size
        if pos + size > len(data):
            break
        if table == ITEM_SPARSE and state == 1:
            parts = data[pos:pos+size].split(b"\0", 5)
            if len(parts)==6 and len(parts[-1])==302:
                raw = parts[-1]
                if raw[299] in SLOT_BY_INVTYPE and re.search(r"[\u4e00-\u9fff]", parts[4].decode("utf-8")):
                    types = struct.unpack_from("<10i", raw, 116)
                    weights = struct.unpack_from("<10i", raw, 76)
                    rows[item] = any(k in SCHOOLS and w > 0 for k, w in zip(types, weights))
        pos += size
    return sorted(EXTRA | {n for n, yes in rows.items() if yes})


def references(addons):
    db = read_local(addons)
    for package in ("ForeverDB", "ForeverDB_Locales"):
        for path in sorted((addons / package).glob(package + "*.lua")):
            section = ""
            for line in path.read_text(encoding="utf-8-sig").splitlines():
                if line.startswith("D."):
                    section = line[2:].partition(" ")[0]
                if package.endswith("_Locales") and line.startswith(";"):
                    section = "zh_quest" if 'local t = D.loc["zhCN"]["quest"]' in line else ""
                if section not in {"ind","rew","vend","odrop","idrop","rmade","recipe","zh_quest","qgone","qrw"}:
                    continue
                match = re.match(r't\[(?:\"c(\d+)\"|(\d+))\]=(.*)', line)
                if match:
                    db[section][int(match[1] or match[2])] = match[3]
    return db


def ref(db,kind,key):
    return list(map(int,re.findall(r"\d+",db[kind].get(key,""))))


def source(db,n):
    if n in SOURCES:
        return SOURCES[n]
    for quest in ref(db,"rew",n):
        if quest in db["qgone"]:
            continue
        name = game_name(db, "quest", quest) or ""
        label = "「"+name+"」" if re.search(r"[\u4e00-\u9fff]",name) else ""
        return f"任务 #{quest}{label}"
    for spell in ref(db,"rmade",n):
        recipe = db["recipe"].get(spell,"")
        skill = re.search(r"\bs=(\d+)",recipe)
        school = PROFESSION.get(int(skill[1]),"制造") if skill else "制造"
        return f"{school} · 制造法术 #{spell}"
    drops = ref(db,"drop",n)
    vendors = ref(db,"vend",n)
    if not vendors and len(drops)>80:
        return "世界掉落"
    if vendors or drops:
        npc = vendors[0] if vendors else max(zip(drops[::2],drops[1::2]),key=lambda e:e[1])[0]
        area = ref(db,"ind",npc)
        where = game_name(db,"area",area[0]) if area else ""
        who = game_name(db,"npc",npc) or ""
        if not re.search(r"[\u4e00-\u9fff]",who):
            who = f"单位 #{npc}"
        return ((where if where and re.search(r"[\u4e00-\u9fff]",where) else "商人" if vendors else "掉落")
                + " · " + who)
    for key,kind in (("odrop","开启物件"),("idrop","开启物品")):
        objects = ref(db,key,n)
        if objects:
            return f"{kind} #{objects[0]}"


def build(addons,items):
    db = references(addons)
    lines = ["-- Generated by tools/build_resistance_items.py. WoW Forever 1.60.1.71619.",
             "-- 新手盒子·魔兽世界无限数据库 https://wowforever.wclbox.com/wupin/{id}",
             "-- Positive, unconditional equipment stats only. Never used for equipping a missing item.",
             "local S=AllSetCore.Scenarios", "S.ResistanceItems={"]
    totals = defaultdict(int)
    for path in sorted(items.glob("*.json"),key=lambda p:int(p.stem)):
        record = json.loads(path.read_text(encoding="utf8"))
        n = int(path.stem)
        if record["id"] != n or record["status"]=="missing" or not record["slot"]:
            raise ValueError(n)
        name = record["name"]
        if not re.search(r"[\u4e00-\u9fff]",name):
            raise ValueError(name)
        info = fields(db["item"][n])
        kind,sub,inv,icon=map(int,(info[4],info[5],info[6],info[7]))
        assert kind==record["classId"] and kind in (2,4)
        out = dict(name=name,slot=SLOT_BY_INVTYPE[inv],invType=inv,classID=kind,subClassID=sub,
                   minLevel=record["requiredLevel"] or 0,quality=record["quality"],icon=icon)
        if record["classes"]:
            out["classMask"]=sum(1 << (CLASS[k]-1) for k in set(record["classes"]))
        route = source(db,n)
        # Keep alternatives in the list, but don't spend one choice twice
        # when lighting up paired rings or trinkets on the paper doll.
        for quest in ref(db,"rew",n):
            rewards=re.match(r"\{[^,]+,[^,]+,\{([\d,]+)\}",db["qrw"].get(quest,""))
            if not rewards:
                continue
            options=list(map(int,rewards[1].split(",")))
            if n in options and len(options)>1 and quest not in db["qgone"]:
                out["rewardGroup"]=min(options)
                if route:
                    route += f"（{len(options)} 选 1）"
                break
        for line in record["tooltip"]:
            required=re.fullmatch(r"需要工程学\s*\((\d+)\)",line)
            if required:
                out["engineering"]=int(required[1])
                route=(route or "来源待核")+" · 需工程学 "+required[1]
        if route:
            out["source"] = route
        for label,tag in SCHOOLS.values():
            amounts = {int(m[1]) for line in record["tooltip"]
                       if (m:=re.fullmatch(r"\+(\d+)\s*"+label+"抗性",line))}
            if amounts:
                assert len(amounts)==1 and min(amounts)>0
                out[tag] = min(amounts)
                totals[tag] += 1
        if not any(k in out for _,k in SCHOOLS.values()):
            raise ValueError(f"No confirmed resistance for {n}")
        fields_text = ",".join(f"{k}={json.dumps(v,ensure_ascii=False)}" for k,v in out.items())
        lines.append("    ["+str(n)+"]={"+fields_text+"},")
    print("Items",len(lines)-5,dict(totals))
    return "\n".join(lines+["}",""])


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--addons",type=Path)
    cli.add_argument("--items",type=Path)
    cli.add_argument("--candidate-ids",type=Path,metavar="DBCache.bin")
    cli.add_argument("--check",action="store_true")
    opt=cli.parse_args()
    if opt.candidate_ids:
        print(",".join(map(str,candidates(opt.candidate_ids))))
    elif not opt.addons or not opt.items:
        cli.error("Supply --addons and --items")
    else:
        result=build(opt.addons,opt.items)
        if opt.check:
            assert result==DEST.read_text(encoding="utf8")
        else:
            if DEST.exists():
                existing=set(re.findall(r"^    \[(\d+)\]=",DEST.read_text(encoding="utf8"),re.M))
                assert existing.issubset(re.findall(r"^    \[(\d+)\]=",result,re.M)),"Refusing to drop items"
            DEST.write_text(result,encoding="utf-8",newline="\n")
