"""Base detection from the game's area names: python tests/test_subzones.py"""
import pathlib
from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = {}
sub, areas = "", {}
GetSubZoneText = function() return sub end
GetRealZoneText = function() return "Arathi Basin" end
C_Map = { GetAreaInfo = function(id) return areas[id] end }
function Load(src, name) assert(loadstring(src, name))("CallMap", ns) end
''')
for f in ("Locales/Locale.lua", "Util.lua", "MapConfig.lua", "Maps/ArathiBasin.lua", "BaseDetector.lua"):
    lua.globals().Load((ROOT / f).read_text(encoding="utf-8"), "@" + f)
lua.execute(r'''
local recs = {}
for _, k in ipairs({ { "stables", "Stables" }, { "blacksmith", "Blacksmith" }, { "goldmine", "Gold Mine" }, { "farm", "Farm" } }) do
  recs[#recs + 1] = { key = k[1], name = k[2] }
end
ns.Objectives = { AllRecs = function() return recs end }
ns.db = { detection = { aliases = {} } }
ns.MapConfig.Current = function() return ns.MapConfig.configs.ArathiBasin end
local function At(text) sub = text; local r = ns.BaseDetector:FromSubzone(); return r and r.key end
assert(At("Gold Mine") == "goldmine")
assert(At("Riverglades") == "goldmine")
assert(At("Farholde Iron Mine") == "goldmine")
assert(At("Stables") == "stables" and At("Farm") == "farm")
assert(not At("") and not At("Somewhere else"))
assert(not At("Flussauen"))
areas[16591] = "Flussauen" -- another client language
assert(At("Flussauen") == "goldmine")
C_Map.GetAreaInfo = nil
assert(At("Riverglades") == "goldmine" and not At("Flussauen"))
print("ok")
''')
