"""The whole addon with fake frames: python tests/test_demo.py
Opens the settings window, checks the preview's made-up match and that every
look setting changes what is drawn. Real looks can only be checked in game."""
from fake_wow import load_addon

lua = load_addon()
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
