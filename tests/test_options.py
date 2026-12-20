"""Loads the real settings files with fake frames: python tests/test_options.py
Builds every page, works every control and checks CallMapDB. Looks, taint and
the game's settings window can only be checked in game."""
import pathlib
from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
made = {}
local M = {}
local function Obj(kind, parent)
  return setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true, v = 0, lo = 0, hi = 0 }, { __index = function(_, k)
    return M[k] or (k:match("^%u") and function() end) or nil end })
end
function M:CreateTexture() return Obj("Texture", self) end
function M:CreateFontString() return Obj("FontString", self) end
function M:SetScript(n, f) self.scripts[n] = f end
function M:HookScript(n, f) local o = self.scripts[n]; self.scripts[n] = function(...) if o then o(...) end f(...) end end
function M:Fire(n, ...) if self.scripts[n] then self.scripts[n](self, ...) end end
function M:SetText(t) self.text_ = t end
function M:GetText() return self.text_ end
function M:Show() local was = self.shown; self.shown = true; if not was then self:Fire("OnShow") end end
function M:Hide() local was = self.shown; self.shown = false; if was then self:Fire("OnHide") end end
function M:SetShown(s) if s then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
M.IsVisible = M.IsShown
function M:GetWidth() return 600 end
function M:GetHeight() return 400 end
function M:SetMinMaxValues(a, b) self.lo, self.hi = a, b end
function M:SetValue(v) v = math.max(self.lo, math.min(self.hi, v)); if v ~= self.v then self.v = v; self:Fire("OnValueChanged", v) end end
function M:GetValue() return self.v end
function CreateFrame(kind, _, parent) local f = Obj(kind, parent); made[#made + 1] = f; return f end
UIParent = Obj("Frame"); GameTooltip = Obj("GameTooltip"); DEFAULT_CHAT_FRAME = Obj("Frame")
StaticPopupDialogs = {}; SlashCmdList = {}; StaticPopup_Show = function() popup = true end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
-- Only the canvas calls exist: any use of the game's own controls is an error.
local id = 0
Settings = setmetatable({
  RegisterCanvasLayoutCategory = function(f, n) id = id + 1; return { ID = id, frame = f, name = n } end,
  RegisterAddOnCategory = function(c) registered = c end,
  OpenToCategory = function(i) opened = i end,
}, { __index = function(_, k) if k ~= "KEYBINDINGS_CATEGORY_ID" and k ~= "RegisterCanvasLayoutSubcategory" then error("Settings." .. k) end end })
rawset(Settings, "RegisterCanvasLayoutSubcategory", function(p, f, n) id = id + 1; return { ID = id, frame = f, name = n } end)
ns = {}
function Load(src, name) assert(loadstring(src, name))("CallMap", ns) end
''')
def load(name):
    lua.globals().Load((ROOT / name).read_text(encoding='utf-8'), '@' + name)

for f in ROOT.rglob('*.lua'):  # every file at least compiles
    lua.eval('function(s, n) assert(loadstring(s, n)) end')(f.read_text(encoding='utf-8'), '@' + f.name)
for line in (ROOT / 'CallMap.toc').read_text().splitlines():
    if line and not line.startswith('#'):
        assert (ROOT / line.strip().replace('\\', '/')).exists(), line

load('Util.lua'); load('Config.lua')
lua.execute(r'''
ns.MapConfig = { list = { { id = "ArathiBasin", title = "Arathi Basin", short = "ab" }, { id = "AlteracValley", title = "Alterac Valley", short = "av" } } }
ns.Callouts = { CHANNELS = { INSTANCE_CHAT = "Instance", auto = "Auto", RAID = "Raid", PARTY = "Party" } }
ns.MapFrame = { frame = UIParent, IsShown = function() end, SetShown = function() end, StartMoveHint = function() end }
applied = 0
ns.Core = { ApplyAll = function() applied = applied + 1; ns.Options:Refresh() end, ResetSettings = function() end }
ns.Config.Init()
''')
load('OptionsWidgets.lua'); load('Options.lua')
lua.execute(r'''
local O = ns.Options
O:Register()
assert(O.error == nil, O.error)
assert(registered and #O.allPages == 7)
local function Under(f, root) while f do if f == root then return true end f = f.parent end end
local clicks, slides, picks = 0, 0, 0
for _, page in ipairs(O.allPages) do
  page.frame:Show()
  assert(O.error == nil, O.error)
  assert(page.y > 0)
  local n = #made
  for i = 1, n do
    local f = made[i]
    if Under(f, page.frame) and f.parent and f ~= page.bar then
      if f.kind == "Slider" then
        f:SetValue(f.hi); f:SetValue(f.lo); slides = slides + 1
      elseif f.kind == "Button" and f ~= page.catcher then
        f:Fire("OnEnter"); f:Fire("OnLeave")
        local before = page.listOwner
        f:Fire("OnClick")
        if page.listOwner and page.listOwner ~= before then
          for _, item in ipairs(page.items) do if item.shown then last = item end end
          last:Fire("OnClick"); picks = picks + 1
          assert(page.listOwner == nil and not page.catcher.shown)
        end
        clicks = clicks + 1
      end
    end
  end
  page.frame:Hide()
end
assert(O.error == nil, O.error)
print(clicks .. " clicks, " .. slides .. " sliders, " .. picks .. " dropdowns")
local db = ns.db
assert(db.behaviour.skipMaps.ArathiBasin == true)      -- one click unticks
assert(db.behaviour.autoShow == false)
assert(db.markers.offline == "hide")                    -- last in its list
assert(db.callouts.channel == "PARTY")
local used = {}
for _, e in pairs(db.callouts.buttons) do assert(not used[e.order]); used[e.order] = true; assert(e.color == "grey") end
assert(applied > 50)
local S = ns.OptionsWidgets.Snap
assert(S(0.5 + 0.05 * 3 + 0.001, 0.5, 2, 0.05) == 0.65 and S(9, 1, 4, 0.25) == 4 and S(-1, 0, 5, 0.5) == 0)
assert(O:Open("Map") and opened == O.pages.Map.ID and O:Open() and opened == O.category.ID)
''')
# Map detail: AV is whole whether the client lists nothing, some or all of it.
load('MapConfig.lua'); load('Maps/AlteracValley.lua'); load('MapFrame.lua')
lua.execute(r'''
local MF = ns.MapFrame
MF.canvas = UIParent
local function Drawn(list)
  C_MapExplorationInfo = { GetExploredMapTextures = function() return list end }
  MF.explored = nil
  MF:DrawExplored(1459)
  return #MF.explored
end
local av = ns.MapConfig.configs.AlteracValley.mapDetail[1459]
assert(Drawn(nil) == 8 and Drawn({}) == 8 and Drawn({ av[2] }) == 8 and Drawn(av) == 8)
MF.explored = nil; MF:DrawExplored(1461); assert(#MF.explored == 8) -- client's own list still drawn
C_MapExplorationInfo = nil; MF.explored = nil; MF:DrawExplored(1461); assert(#MF.explored == 0)
''')
# Preview: open, switch, close; closed with the x, the next press opens it again.
lua.execute(r'''
C_Timer = { After = function() end, NewTicker = function() end }
GetInstanceInfo = function() return "Azeroth", "none", 0, "", 0, 0, false, 0 end
local shown, drawn = false, nil
local function Stub() return setmetatable({}, { __index = function() return function() end end }) end
ns.MapConfig.Register({ id = "ArathiBasin", short = "ab", title = "Arathi Basin", instanceIDs = {} })
ns.MapData = { InBattleground = function() return false end, GetInstance = function() return "none" end,
  ResolveMapID = function() return ns.MapConfig.Current().id, "preview" end }
for _, k in ipairs({ "Units", "Objectives", "Diagnostics", "BaseDetector", "Flags", "Score" }) do ns[k] = Stub() end
ns.Callouts = { StatusText = function() end }
C_Map = { GetMapInfo = function() end }
ns.MapFrame = setmetatable({ SetShown = function(_, s) shown = s end, IsShown = function() return shown end,
  SetMap = function(self, id) self.mapID = id or false; return id ~= nil end }, { __index = function() return function() end end })
function Check(cmd, wantShown, wantMap)
  SlashCmdList.BGQUICKCALL(cmd)
  assert(shown == wantShown and ns.MapFrame.mapID == (wantMap or false), cmd .. ": " .. tostring(shown) .. " " .. tostring(ns.MapFrame.mapID))
end
function Hide() shown = false end
''')
load('Core.lua')
lua.execute(r'''
Check("preview av", true, "AlteracValley")
Check("preview ab", true, "ArathiBasin")
Check("preview ab", false, nil)
Check("preview av", true, "AlteracValley")
Hide()
Check("preview av", true, "AlteracValley")
Check("preview", false, nil)
Check("preview", true, "ArathiBasin")
InCombatLockdown = function() return true end
Check("preview", true, "ArathiBasin")
''')
print('ok')
