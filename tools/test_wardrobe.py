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
from build_wardrobe_data import similarity, build_similar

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
files = [line.strip() for line in (ROOT / "AllSet.toc").read_text(encoding="utf-8-sig").splitlines()
         if line.strip().endswith(".lua")]
files += ["AllSet_Wardrobe/" + line.strip() for line in
          (ROOT / "AllSet_Wardrobe" / "AllSet_Wardrobe.toc").read_text(encoding="utf-8-sig").splitlines()
          if line.strip().endswith(".lua")]
for name in files:
    ok, error = compile_lua((ROOT/name).read_text(encoding="utf-8-sig"), "@"+name)
    assert ok, (name, error)
print("PASS: all", len(files), "runtime Lua files compile under Lua 5.1")
lua.execute((ROOT/"tools"/"wardrobe_spec.lua").read_text(encoding="utf-8"))
load = lua.eval("function(s,n) local f=assert(loadstring(s,n)); f('AllSet', TEST_G) end")
load((ROOT/"AllSet_Wardrobe"/"Data_Wardrobe.lua").read_text(encoding="utf-8"), "@Data_Wardrobe.lua")
lua.execute("assert(TEST_G.WardrobeData == nil); TEST_G.WardrobeData = FIXTURE_DATA")
load((ROOT/"Wardrobe.lua").read_text(encoding="utf-8"), "@Wardrobe.lua")
lua.execute("REAL_DATA = TEST_G.BuildWardrobeData()")
lua.execute("RunWardrobeSpecs()")
load((ROOT/"Tab_Wardrobe.lua").read_text(encoding="utf-8"), "@Tab_Wardrobe.lua")
lua.execute("RunWardrobeUISpecs()")

# Use the actual external database to check coordinate/relationship shapes and Chinese search.
for addon in ("ForeverDB", "ForeverDB_Locales"):
    path = ROOT.parent / addon
    for line in (path/(addon+".toc")).read_text(encoding="utf-8").splitlines():
        if line.strip().endswith(".lua"):
            lua.execute((path/line.strip()).read_text(encoding="utf-8-sig"))
lua.execute("TEST_G.WardrobeData = REAL_DATA; AllSetWardrobeDB=nil; AllSetDB=nil; C_TransmogCollection.GetSourceInfo=function()end")
load((ROOT/"Wardrobe.lua").read_text(encoding="utf-8"), "@Wardrobe.real.lua")
lua.execute("RunWardrobeDataSpecs()")
print("PASS: logic, UI wiring, real database shapes and model index")
