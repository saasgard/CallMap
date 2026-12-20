"""The whole addon with fake frames: python tests/test_demo.py
Opens the settings window, checks the preview's made-up match and that every
look setting changes what is drawn. Real looks can only be checked in game."""
import pathlib
from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
made, named, now, combat, instance = {}, {}, 1000, false, "none"
local M = {}
local function Obj(kind, parent)
  local o = setmetatable({ kind = kind, parent = parent, scripts = {}, events = {}, shown = true, v = 0, lo = 0, hi = 0, level = parent and parent.level or 0, d = {} },
    { __index = function(_, k) return M[k] or (type(k) == "string" and k:match("^%u") and function() end) or nil end })
  made[#made + 1] = o
  return o
end
function M:CreateTexture() return Obj("Texture", self) end
function M:CreateFontString() return Obj("FontString", self) end
function M:CreateAnimationGroup() return Obj("Anim", self) end
function M:CreateAnimation() return Obj("Anim", self) end
function M:SetParent(p) self.parent = p end
function M:SetScript(n, f) self.scripts[n] = f end
function M:GetScript(n) return self.scripts[n] end
function M:HookScript(n, f) local o = self.scripts[n]; self.scripts[n] = function(...) if o then o(...) end f(...) end end
function M:Fire(n, ...) if self.scripts[n] then self.scripts[n](self, ...) end end
function M:RegisterEvent(e) self.events[e] = true end
function M:UnregisterEvent(e) self.events[e] = nil end
for _, k in ipairs({ "SetAtlas", "SetTexture", "SetColorTexture", "SetVertexColor", "SetTexCoord", "SetText", "SetTextColor", "SetFont", "SetFontObject", "SetStatusBarColor", "SetHeight", "SetWidth", "SetDesaturated" }) do
  M[k] = function(self, ...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    self.d[k] = table.concat(t, ","); if k == "SetText" then self.text = (...) elseif k == "SetHeight" then self.h = ... elseif k == "SetWidth" then self.w = ... end end
end
function M:SetSize(w, h) self.w, self.h = w, h; self.d.SetHeight, self.d.SetWidth = tostring(h), tostring(w) end
function M:SetPoint(...) local t = {} for i = 1, select("#", ...) do local a = select(i, ...); if type(a) ~= "table" then t[#t + 1] = tostring(a) end end self.d.SetPoint = table.concat(t, ",") end
function M:GetText() return self.text end
function M:SetAlpha(a) self.alpha = a; self.d.SetAlpha = tostring(a) end
function M:GetAlpha() return self.alpha or 1 end
function M:SetScale(a) self.scale = a; self.d.SetScale = tostring(a) end
function M:GetScale() return self.scale or 1 end
function M:GetEffectiveScale() return (self.scale or 1) * (self.parent and self.parent:GetEffectiveScale() or 1) end
function M:SetFrameLevel(l) self.level = l end
function M:GetFrameLevel() return self.level end
function M:SetFrameStrata(s) self.strata = s end
function M:GetFrameStrata() return self.strata or "MEDIUM" end
local function Vis(o) while o do if not o.shown then return false end o = o.parent end return true end
function M:Show() local was = self.shown; self.shown = true; if not was and Vis(self) then self:Fire("OnShow") end end
function M:Hide() local was = self.shown; self.shown = false; if was then self:Fire("OnHide") end end
function M:SetShown(s) if s then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
M.IsVisible = Vis
function M:GetWidth() return self.w or 300 end
function M:GetHeight() return self.h or 280 end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetLeft() return self.left or 1400 end
function M:GetRight() return self:GetLeft() + self:GetWidth() end
function M:GetTop() return self.top or 700 end
function M:GetBottom() return self:GetTop() - self:GetHeight() end
function M:GetRect() return self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight() end
function M:GetCenter() return self:GetLeft() + 10, self:GetTop() - 10 end
function M:GetStringWidth() return 6 * #tostring(self.text or "") end
function M:GetStringHeight() return 10 end
function M:SetMinMaxValues(a, b) self.lo, self.hi = a, b end
function M:SetValue(v) if self.kind == "Slider" then v = math.max(self.lo, math.min(self.hi, v)) end; self.d.SetValue = tostring(v); if v ~= self.v then self.v = v; self:Fire("OnValueChanged", v) end end
function M:GetValue() return self.v end
function M:SetAttribute(k, v) self.attr = self.attr or {}; self.attr[k] = v; self.d["attr" .. k] = tostring(v) end
function M:GetAttribute(k) return self.attr and self.attr[k] end
function M:IsMouseOver() return false end
function M:IsMovable() return true end
function M:GetOwner() end
function M:IsOwned() return false end
function CreateFrame(kind, name, parent) local f = Obj(kind, parent); if name then _G[name] = f; named[name] = f end
  if kind == "UnitPositionFrame" then for _, k in ipairs({ "AddUnit", "SetUiMapID", "ClearUnits", "FinalizeUnits" }) do f[k] = function(self, u) if k == "AddUnit" then self.n = (self.n or 0) + 1; assert(not tostring(u):find("demo")) end end end end
  return f end
UIParent = Obj("Frame"); UIParent.w, UIParent.h = 1920, 1080
GameTooltip = Obj("GameTooltip"); GameTooltip_Hide = function() end; DEFAULT_CHAT_FRAME = Obj("Frame")
function DEFAULT_CHAT_FRAME:AddMessage(m) said = m end
StaticPopupDialogs = {}; SlashCmdList = {}; UISpecialFrames = {}; RAID_CLASS_COLORS = {}
for i, c in ipairs({ "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "SHAMAN" }) do RAID_CLASS_COLORS[c] = { r = i / 10, g = 0.5, b = 0.5 } end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
unpack = unpack or table.unpack
GetTime = function() return now end
InCombatLockdown = function() return combat end
C_Timer = { After = function() end, NewTicker = function(_, f) ticker = f end }
GetInstanceInfo = function() if instance == "pvp" then return "Arathi Basin", "pvp", 0, "", 0, 0, false, 2107 end return "Azeroth", "none", 0, "", 0, 0, false, 0 end
IsInInstance = function() return instance == "pvp", instance end
IsInRaid = function() return false end; IsInGroup = IsInRaid
GetNumGroupMembers = function() return 0 end
UnitFactionGroup = function() return "Horde" end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitName = function() return "Bear", "Minimum" end
UnitExists = function() return false end; UnitIsConnected = function() return true end; UnitIsDeadOrGhost = function() return false end
UnitIsUnit = function() return false end
GetSubZoneText = function() return "" end; GetRealZoneText = GetSubZoneText; GetBindingKey = function() end
IsMouseButtonDown = function() return false end; IsAltKeyDown = IsMouseButtonDown
GetCursorPosition = function() return 0, 0 end
SetPortraitTexture = function() end; STANDARD_TEXT_FONT = "font"
local names = { [1461] = "Arathi Basin", [1460] = "Warsong Gulch", [1459] = "Alterac Valley", [2524] = "Darkspear Islands" }
C_Map = { GetMapInfo = function(id) return names[id] and { mapID = id, name = names[id], mapType = 3 } end, GetMapDisplayInfo = function() return false end,
  GetBestMapForUnit = function() return 1461 end, GetMapWorldSize = function() return 1000, 700 end, GetPlayerMapPosition = function() end,
  GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end,
  GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = i end return t end, GetMapArtID = function() return 1 end }
C_AreaPoiInfo = { GetAreaPOIForMap = function() return {} end, GetAreaPOIInfo = function() end, GetAreaPOISecondsLeft = function(id) assert(id) end }
C_Minimap = { GetPOITextureCoords = function(i) assert(type(i) == "number"); return i / 256, 0, 0, 1 end }
Settings = { RegisterCanvasLayoutCategory = function(f) launcher = f; return {} end, RegisterAddOnCategory = function() end }
ns = {}
function Load(src, name) assert(loadstring(src, name))("CallMap", ns) end
''')
for line in (ROOT / 'CallMap.toc').read_text().splitlines():
    if line.strip().endswith('.lua'):
        lua.globals().Load((ROOT / line.strip().replace('\\', '/')).read_text(encoding='utf-8'), '@' + line.strip())
lua.execute(r'''
for _, f in ipairs({ unpack(made) }) do if f.events.ADDON_LOADED then f:Fire("OnEvent", "ADDON_LOADED", "CallMap") end end
ns.db.objectiveCoords[2524] = {} -- Darkspear's map is found once seen
local O, Core, MF = ns.Options, ns.Core, ns.MapFrame
local function Errors() for k, v in pairs(ns) do if type(v) == "table" then
  for _, e in ipairs({ "lastError", "createError", "error" }) do if rawget(v, e) then error(k .. "." .. e .. ": " .. tostring(v[e])) end end end end end
function Tick()
  now = now + 1
  for i = 1, #made do local f = made[i]; if f:IsVisible() and f.scripts.OnUpdate then f:Fire("OnUpdate", 1) end end
  ticker(); Errors()
end
Under = function(f, root) while f do if f == root then return true end f = f.parent end end
-- Everything drawn in the map window and the bars on top of it.
local function Roots() local r = { MF.frame, ns.Callouts.holder } return r end
function Snap()
  local out = {}
  for i = 1, #made do local f = made[i]
    if f:IsVisible() and (Under(f, MF.frame) or Under(f, ns.Callouts.holder)) then
      local t = {} for k, v in pairs(f.d) do t[#t + 1] = k .. "=" .. v end table.sort(t)
      out[#out + 1] = i .. ":" .. table.concat(t, ";")
    end end
  return table.concat(out, "\n")
end
local function Settle() local keep = now; for i = 1, 2 do Tick() end now = keep; Tick(); now = keep end

-- The launcher opens the window; page 1 has no preview, a look page does.
launcher:SetParent(UIParent); launcher:Show()
for i = 1, #made do if made[i] and made[i].kind == "Button" and Under(made[i], launcher) then made[i]:Fire("OnClick") end end
local w = named.CallMapSettings
assert(w:IsShown() and O.page == "Battlegrounds" and not Core.preview, "opens without preview")
O:ShowPage("Players")
assert(Core.preview and MF:IsShown() and Core.previewCfg.id == "ArathiBasin")
assert(w.d.SetPoint:find("^RIGHT,LEFT"), w.d.SetPoint) -- map on the right: the window goes left of it

-- What the made-up match shows in each battleground.
local want = { ArathiBasin = { 14, 5, 0 }, AlteracValley = { 30, 17, 0 }, WarsongGulch = { 9, 0, 2 }, DarkspearIslands = { 14, 4, 1 } }
local learned = 0
for _, cfg in ipairs(ns.MapConfig.list) do
  O:StartPreview(cfg); Settle()
  local n = want[cfg.id]
  assert(MF.mapID, cfg.id .. " has no map")
  assert(#ns.Units.shown == n[1], cfg.id .. " teammates " .. #ns.Units.shown)
  assert(ns.Objectives.count == n[2], cfg.id .. " bases " .. ns.Objectives.count)
  assert(#ns.Flags.positions == n[3], cfg.id .. " flags " .. #ns.Flags.positions)
  local timers = 0
  for i = 1, ns.Objectives.count do local m = ns.Objectives.markers[i]; if (m.timer.text or "") ~= "" then timers = timers + 1 end end
  assert(timers == (n[2] > 0 and 2 or 0), cfg.id .. " timers " .. timers)
  local here = ns.BaseDetector:Shown(); assert(here, cfg.id .. " here")
  assert((ns.Score.estimate ~= nil) == (cfg.scoring == true), cfg.id .. " estimate")
  print(cfg.id, MF.frame.titleText.text, MF.frame.status.text, here.name, ns.Flags:Carrier("efc"), ns.Flags:Carrier("fc"))
  for _, b in ipairs(ns.Callouts.buttons) do assert(b:GetAttribute("macrotext") == nil and b:GetAttribute("type") == nil, "a preview button can send") end
end
for _, k in ipairs({ "flagTextures", "zoneSamples", "scoreRates" }) do assert(next(ns.db[k] or {}) == nil, k .. " learned from the demo") end
assert(next(ns.db.objectiveCoords[2524]) == nil and not ns.db.lastProbe and next(ns.db.assaults and ns.db.assaults.list or {}) == nil)

-- Every look setting changes the picture in at least one battleground.
local NOT_DRAWN = { ["Base names on hover"] = true, ["Remember window position"] = true, ["Move window"] = true,
  ["Detection radius (yards)"] = true, ["Seconds before a new base shows"] = true, ["Click a base on the map to call it"] = true,
  ["Map clicks work in combat"] = true, ["Show last callout under the map"] = true, ["Show it for (s)"] = true,
  ["Button labels"] = true, ["Keyboard shortcuts"] = true }
local function Copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = Copy(v) end return c end
local W = getmetatable(O.allPages[2]).__index
local function Try(page, label, get, set, other, prep)
  if NOT_DRAWN[label] or page.title == "Chat" or page.title == "Battlegrounds" then return end
  local before = Copy(ns.db)
  if prep then prep() end
  for _, cfg in ipairs(ns.MapConfig.list) do
    O:StartPreview(cfg); Core.ApplyAll(); Settle(); Settle()
    local a = Snap()
    assert(a == (function() Settle() return Snap() end)(), "picture not steady in " .. cfg.id)
    local old = get(); set(other(old)); Settle()
    local changed = Snap() ~= a
    set(old); Settle()
    if changed then if label == "Position" then moved = true end tried = (tried or 0) + 1 return end
  end
  if label == "Position" then return end -- swapping with a button in the other row may look the same
  missing = (missing or "") .. "\n  " .. page.title .. ": " .. label
end
local PREP = { -- settings that only matter together with another one
  ["My arrow size"] = function() ns.db.markers.playerStyle = "arrow" end,
  ["Gold centre on my dot"] = function() ns.db.markers.playerStyle = "dot" end,
  ["Class colour ring"] = function() ns.db.markers.style = "classicon" end,
}
local todo = {}
local oS, oC, oD = W.Slider, W.Checkbox, W.Dropdown
W.Slider = function(p, l, lo, hi, st, g, s, ...) todo[#todo + 1] = { p, l, g, s, function(v) return v == hi and lo or hi end } return oS(p, l, lo, hi, st, g, s, ...) end
W.Checkbox = function(p, l, g, s, ...) todo[#todo + 1] = { p, l, g, s, function(v) return not v end } return oC(p, l, g, s, ...) end
W.Dropdown = function(p, l, o, g, s, ...) todo[#todo + 1] = { p, l, g, s, function(v) return o[1].value ~= v and o[1].value or o[#o].value end } return oD(p, l, o, g, s, ...) end
for _, p in ipairs(O.allPages) do
  -- Build afresh, so pages already shown are collected too.
  local q = ns.OptionsWidgets.NewPage(p.title, p.build, error); q.frame:SetParent(UIParent); q.frame:Show(); q.frame:Hide()
end
W.Slider, W.Checkbox, W.Dropdown = oS, oC, oD
assert(#todo > 40, #todo)
for _, t in ipairs(todo) do Try(t[1], t[2], t[3], t[4], t[5], PREP[t[2]]) end
assert(moved)
assert(not missing, "no visible change in the preview from:" .. tostring(missing))
print(#todo .. " settings, " .. tried .. " seen in the preview")

-- Closing the window closes the preview it opened, and leaves one you opened.
O.window:Hide(); assert(not Core.preview and not MF:IsShown() and not MF.mapID)
assert(ns.Objectives.count == 0)
SlashCmdList.BGQUICKCALL("preview wsg"); assert(Core.preview)
O:Open("Players"); assert(Core.previewCfg.id == "WarsongGulch", "keeps the one you opened")
O.window:Hide(); assert(Core.preview and MF:IsShown())
SlashCmdList.BGQUICKCALL("preview wsg"); assert(not Core.preview and not MF:IsShown())
-- Closed with the x: it stays off until the window is opened again.
O:Open("Players"); assert(Core.preview); MF:SetShown(false, true); assert(not Core.preview)
O:ShowPage("Window"); assert(not Core.preview); O.window:Hide(); O:Open(); assert(Core.preview)
-- A map that was open stays open.
O.window:Hide(); MF:SetShown(true); O:Open("Window"); O.window:Hide(); assert(MF:IsShown() and not Core.preview)
MF:SetShown(false)
-- Combat: no preview; one that is open closes after the fight.
combat = true; O:Open("Window"); assert(not Core.preview); O.window:Hide(); combat = false
O:Open("Window"); assert(Core.preview); combat = true; O.window:Hide(); assert(Core.preview)
combat = false; for i = 1, #made do if made[i].events.PLAYER_REGEN_ENABLED then made[i]:Fire("OnEvent", "PLAYER_REGEN_ENABLED") end end
assert(not Core.preview and not MF:IsShown())
-- Reset needs two clicks.
ns.db.markers.size = 30; O:Open("Players"); O.resetButton:Fire("OnClick"); assert(ns.db.markers.size == 30)
O.resetButton:Fire("OnClick"); assert(ns.db.markers.size ~= 30 and Core.preview)
-- Old page names, and the slash reset.
for a, b in pairs({ map = "Window", teammates = "Players", communication = "Chat", general = "Window", bases = "Bases and flags" }) do
  SlashCmdList.BGQUICKCALL("options " .. a); assert(O.page == b) end
SlashCmdList.BGQUICKCALL("resetall"); assert(O.resetArmed)
-- The battleground pops: the made-up match is gone and the live map is there.
SlashCmdList.BGQUICKCALL("options players"); SlashCmdList.BGQUICKCALL("preview ab"); assert(Core.preview)
instance = "pvp"; Core:Evaluate(); Tick()
assert(not Core.preview and MF:IsShown() and MF.mapID == 1461)
assert(ns.Objectives.count == 0 and #ns.Units.shown == 0 and not ns.Score.estimate and not ns.BaseDetector:Shown())
O:ShowPage("Window"); assert(not Core.preview and O.footText.text:find("live map"))
Errors()
''')
print('ok')
