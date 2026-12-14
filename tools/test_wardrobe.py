"""Logic and UI wiring tests under Lua 5.1; no WoW process or saved variables are touched.

Run with Python and lupa installed. Set LUPA_PATH for a temporary installation.
"""
import os
import sys
from pathlib import Path

if os.environ.get("LUPA_PATH"):
    sys.path.insert(0, os.environ["LUPA_PATH"])
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
WARDROBE = ROOT / "AllSet_Wardrobe"
from build_wardrobe_data import similarity, build_similar


def toc_files(toc):
    for line in toc.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if line.endswith(".lua") and not line.startswith("#"):
            yield toc.parent / line.replace("\\", "/")


def database_toc(addon):
    # Support both a source checkout under AllSet-Release and sibling addons.
    for directory in (ROOT.parent, ROOT.parents[1] / "Interface" / "AddOns"):
        path = directory / addon / (addon + ".toc")
        if path.is_file():
            return path
    raise FileNotFoundError(f"Install {addon} beside the repository or under Interface/AddOns")

# Only shared positive resources are evidence; shared empty fields are not.
empty = (frozenset(), frozenset())
assert similarity(empty, empty) is None
mesh = frozenset({(0, 7)})
texture = frozenset({("model", 0, 8)})
assert similarity((mesh, texture), (mesh, texture)) == (1, 100)
assert similarity((mesh, texture), (mesh, frozenset({("model", 0, 9)})))[0] == 3
assert similarity((mesh, texture), (frozenset(), texture))[0] == 2
displays = [{"ID": str(did), "ModelResourcesID_0": "7", "ModelResourcesID_1": "0",
             "ModelMaterialResourcesID_0": "8", "ModelMaterialResourcesID_1": "0"}
            for did in (10, 11, 12)]
matches = build_similar({"ItemDisplayInfo": displays, "ItemDisplayInfoMaterialRes": []},
                       {1: (100, 200, 11, 1), 2: (101, 201, 12, 3)}, {900: {1: 10}})
assert matches[10][1] == [(11, 1, 100)], "same-resource shoulder must not become a head candidate"
print("PASS: resource evidence, empty-resource rejection and same-slot candidate isolation")

lua = LuaRuntime(unpack_returned_tuples=True)
compile_lua = lua.eval("function(s,n) local f,e=loadstring(s,n); return f~=nil,e end")
core_toc = ROOT / "AllSet.toc"
wardrobe_toc = WARDROBE / "AllSet_Wardrobe.toc"
metadata = wardrobe_toc.read_text(encoding="utf-8-sig").splitlines()
assert "## Dependencies: AllSet" in metadata and "## LoadOnDemand: 1" in metadata
assert "## Group: AllSet" in metadata
wardrobe_files = list(toc_files(wardrobe_toc))
assert [p.name for p in wardrobe_files] == ["Data_Wardrobe.lua", "Wardrobe.lua", "Tab_Wardrobe.lua"]
assert not {p.name for p in wardrobe_files}.intersection(p.name for p in toc_files(core_toc))
files = [p for toc in [core_toc, *sorted(ROOT.glob("AllSet_*/*.toc"))] for p in toc_files(toc)]
for path in files:
    name = path.relative_to(ROOT).as_posix()
    ok, error = compile_lua(path.read_text(encoding="utf-8-sig"), "@"+name)
    assert ok, (name, error)
print("PASS: all", len(files), "runtime Lua files compile under Lua 5.1")
lua.execute((ROOT/"tools"/"wardrobe_spec.lua").read_text(encoding="utf-8"))
# Run the real core loader and leave the three child chunks dormant until LoadAddOn.
lua.execute((ROOT / "Modules.lua").read_text(encoding="utf-8-sig"), "AllSet", lua.globals().TEST_G)
compile_chunk = lua.eval("function(s,n) local f=assert(loadstring(s,n)); return f end")
chunks = [compile_chunk(p.read_text(encoding="utf-8-sig"), "@"+p.name) for p in wardrobe_files]
lua.globals().RunWardrobeSpecs(lua.table_from(chunks))
lua.execute("RunWardrobeUISpecs()")

# Use the actual external database to check coordinate/relationship shapes and Chinese search.
lua.execute("ForeverDB=nil; AllSetWardrobeDB=nil; AllSetDB={wardrobeBeta=true}; C_TransmogCollection.GetSourceInfo=function()end")
for addon in ("ForeverDB", "ForeverDB_Locales"):
    for path in toc_files(database_toc(addon)):
        lua.execute(path.read_text(encoding="utf-8-sig"))
lua.execute("RunWardrobeDataSpecs()")
print("PASS: logic, UI wiring, real database shapes and model index")
