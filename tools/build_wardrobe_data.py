"""Build the wardrobe's model index from Blizzard's Forever client tables.

Usage: python tools/build_wardrobe_data.py <directory containing Wago CSV exports>
The input build is pinned: 1.60.1.70959. No third-party addon code/data is embedded.
"""
import csv
import hashlib
import json
import sys
from collections import defaultdict
from pathlib import Path

BUILD = "1.60.1.70959"
ROOT = Path(__file__).resolve().parents[1]
TABLES = ("Item", "ItemAppearance", "ItemModifiedAppearance", "CreatureDisplayInfo", "NPCModelItemSlotDisplayInfo",
          "ItemDisplayInfo", "ItemDisplayInfoMaterialRes")
INV_SLOT = {1: 1, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10,
            13: 16, 14: 17, 15: 18, 16: 15, 17: 16, 19: 19, 20: 5, 21: 16, 22: 17, 23: 17, 25: 18, 26: 18}
# NPCModelItemSlotDisplayInfo uses the zero-based NPC clothing slots, NOT inventory slots.
NPC_SLOT = {0: 1, 1: 3, 2: 4, 3: 5, 4: 6, 5: 7, 6: 8, 7: 9, 8: 10, 9: 19, 10: 15}


def similarity(a, b):
    """Positive resource evidence only. Zero fields/geosets never create a match.

    kind: 1 shared render resources; 2 some shared textures; 3 shared mesh.
    Scores rank candidates internally, they are NOT perceptual similarity percentages.
    """
    models, textures = a
    other_models, other_textures = b
    common_models = models & other_models
    common_textures = textures & other_textures
    if not common_models and not common_textures:
        return None
    if models == other_models and textures == other_textures:
        return 1, 100
    if common_textures:
        overlap = len(common_textures) / max(len(textures), len(other_textures), 1)
        return 2, 60 + round(25 * overlap) + (5 if common_models else 0)
    return 3, 30 + round(20 * len(common_models) / max(len(models), len(other_models), 1))


def build_similar(data, sources, models):
    materials = defaultdict(set)
    for row in data["ItemDisplayInfoMaterialRes"]:
        value = int(row["MaterialResourcesID"])
        if value:
            materials[int(row["ItemDisplayInfoID"])].add(("body", int(row["ComponentSection"]), value))
    signatures = {}
    for row in data["ItemDisplayInfo"]:
        did = int(row["ID"])
        meshes = frozenset((i, int(row[f"ModelResourcesID_{i}"])) for i in range(2) if int(row[f"ModelResourcesID_{i}"]))
        textures = set(materials[did])
        textures.update(("model", i, int(row[f"ModelMaterialResourcesID_{i}"])) for i in range(2) if int(row[f"ModelMaterialResourcesID_{i}"]))
        signatures[did] = meshes, frozenset(textures)
    # Inverted resource index avoids a quadratic NPC x item pass.
    lookup = defaultdict(set)
    for source in sources.values():
        did, slot = source[2], source[3]
        signature = signatures.get(did)
        if signature:
            for kind, values in enumerate(signature):
                for value in values:
                    lookup[slot, kind, value].add(did)
    result = defaultdict(dict)
    references = {(did, slot) for outfit in models.values() for slot, did in outfit.items()}
    for did, slot in sorted(references):
        signature = signatures.get(did)
        if not signature:
            continue
        candidates = set()
        for kind, values in enumerate(signature):
            for value in values:
                candidates.update(lookup[slot, kind, value])
        matches = []
        for candidate in candidates - {did}:
            match = similarity(signature, signatures[candidate])
            if match:
                matches.append((candidate, *match))
        matches.sort(key=lambda r: (r[1], -r[2], r[0]))
        if matches:
            result[did][slot] = matches[:8]
    return result


def build(folder):
    data = {}
    provenance = {"build": BUILD, "tables": {}}
    for name in TABLES:
        path = folder / (name + ".csv")
        data[name] = list(csv.DictReader(path.open(encoding="utf-8-sig", newline="")))
        provenance["tables"][name] = {"sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            "url": f"https://wago.tools/db2/{name}/csv?build={BUILD}", "rows": len(data[name])}
    items = {int(r["ID"]): r for r in data["Item"]}
    appearances = {int(r["ID"]): int(r["ItemDisplayInfoID"]) for r in data["ItemAppearance"]}
    sources = {}
    for row in data["ItemModifiedAppearance"]:
        item_id, visual = int(row["ItemID"]), int(row["ItemAppearanceID"])
        item = items.get(item_id)
        if not item or visual not in appearances or appearances[visual] <= 0:
            continue
        inv = int(item["InventoryType"])
        if inv not in INV_SLOT or int(item["ClassID"]) not in (2, 4):
            continue
        sources[int(row["ID"])] = (item_id, visual, appearances[visual], INV_SLOT[inv], inv,
                                   int(item["SubclassID"]), int(row["ItemAppearanceModifierID"]),
                                   int(item.get("SheatheType") or 0))
    clothes = defaultdict(dict)
    for row in data["NPCModelItemSlotDisplayInfo"]:
        slot = NPC_SLOT.get(int(row["ItemSlot"]))
        if slot:
            clothes[int(row["NpcModelID"])][slot] = int(row["ItemDisplayInfoID"])
    # NpcModelID references CreatureDisplayInfoExtra.ID, not CreatureDisplayInfo.ID.
    models = {}
    for row in data["CreatureDisplayInfo"]:
        outfit = clothes.get(int(row["ExtendedDisplayInfoID"]))
        if outfit:
            models[int(row["ID"])] = outfit
    similar = build_similar(data, sources, models)
    out = ["-- Generated by tools/build_wardrobe_data.py; Blizzard client data via wago.tools.",
           "-- Sources/provenance: tools/wardrobe-data-manifest.json. No availability is inferred from this index.",
           "local _, G = ...", f'G.WardrobeData = {{ build = "{BUILD}", sources = {{}}, models = {{}}, similar = {{}} }}',
           "local S, M, N = G.WardrobeData.sources, G.WardrobeData.models, G.WardrobeData.similar",
           "-- sourceID -> {itemID, visualID, displayID, inventorySlot, inventoryType, subclass, modifier, sheatheType}"]
    out.extend(f"S[{sid}]={{{','.join(map(str, row))}}}" for sid, row in sorted(sources.items()))
    out.append("-- creatureDisplayID -> {[inventorySlot]=itemDisplayInfoID}; cosmetic slots only, no NPC weapons.")
    out.extend(f"M[{did}]={{{','.join(f'[{slot}]={display}' for slot, display in sorted(row.items()))}}}"
               for did, row in sorted(models.items()))
    out.append("-- NPC clothing display -> slot -> {candidate display, evidence kind, internal rank}; NOT exact identities.")
    for did, slots in sorted(similar.items()):
        entries = []
        for slot, matches in sorted(slots.items()):
            encoded = ",".join("{" + ",".join(map(str, row)) + "}" for row in matches)
            entries.append(f"[{slot}]={{{encoded}}}")
        out.append(f"N[{did}]={{{','.join(entries)}}}")
    (ROOT / "Data_Wardrobe.lua").write_text("\n".join(out) + "\n", encoding="utf-8")
    provenance.update(sourceCount=len(sources), npcModelCount=len(models), similarClothingCount=len(similar))
    (ROOT / "tools" / "wardrobe-data-manifest.json").write_text(json.dumps(provenance, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"sources": len(sources), "npcModels": len(models), "similarClothing": len(similar)}))


if __name__ == "__main__":
    build(Path(sys.argv[1]))
