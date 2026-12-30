"""Fake frames and game calls, and the whole addon loaded on them."""
import pathlib
from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent
FRAMES = r'''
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
'''


def load_addon(locale='enUS', extra=''):
    """The whole addon, loaded in .toc order. extra: a language file's source."""
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(FRAMES)
    lua.execute('GetLocale = function() return "%s" end' % locale)
    for line in (ROOT / 'CallMap.toc').read_text().splitlines():
        if line.strip().endswith('.lua'):
            lua.globals().Load((ROOT / line.strip().replace('\\', '/')).read_text(encoding='utf-8'), '@' + line.strip())
            if extra and line.strip().endswith('enUS.lua'):
                lua.globals().Load(extra, '@extra')
    return lua
