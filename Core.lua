-- CallMap: startup, battleground enter/leave handling, slash commands.
local ADDON_NAME, ns = ...
local L = ns.L
local Util, Config, MapData = ns.Util, ns.Config, ns.MapData
local MapFrame, Units, Objectives, Diagnostics = ns.MapFrame, ns.Units, ns.Objectives, ns.Diagnostics

local Core = {}
ns.Core = Core

local RETRY_INTERVAL, RETRY_LIMIT = 1, 15 -- the map can lag a few seconds behind the loading screen
local STATUS_INTERVAL = 0.5

-- Battleground lifecycle --------------------------------------------------------

function Core:ApplyMap(mapID, source)
	self.mapSource = source
	MapFrame:UseView(ns.MapConfig.Current())
	local hasArt = MapFrame:SetMap(mapID)
	Units:SetMap(hasArt and mapID or nil)
	ns.BaseDetector:Reset()
	-- The battleground's own config decides markers, areas, flags and calls.
	local cfg = hasArt and ns.MapConfig.Current() or nil
	self.mapConfig = cfg
	Objectives:SetMap(hasArt and mapID or nil, cfg)
	ns.Flags:SetMap(hasArt and mapID or nil, cfg)
	if ns.Callouts.bar then ns.Callouts:Apply() end
	local info = mapID and C_Map.GetMapInfo(mapID)
	MapFrame:SetTitle((cfg and cfg.title) or (info and Util.Plain(info.name)) or "CallMap")
	ns.Score:SetMap(cfg)
	return hasArt
end

function Core:ClearMap()
	self.mapSource = nil
	MapFrame:SetMap(nil)
	Units:Clear()
	ns.BaseDetector:Reset()
	if ns.Callouts.menu then ns.Callouts:CloseMenu() end
	Objectives:Clear()
	ns.Flags:Clear()
	self.mapConfig = nil
	if ns.Callouts.bar then ns.Callouts:Apply() end
	MapFrame:SetTitle("CallMap")
	ns.Score:SetMap(nil)
end

-- The preview: a made-up match (Demo.lua) on a battleground's map. Out of
-- combat only, because the window holds secure buttons.
function Core:StartPreview(cfg)
	self.preview = true
	self.previewCfg = cfg or self.previewCfg or ns.MapConfig.configs.ArathiBasin
	ns.Demo:Start(self.previewCfg)
	self:ClearMap()
	MapFrame:SetShown(true)
	self:Evaluate()
	if not MapFrame.mapID then
		Util.Print(string.format(L["no %s map found yet; it is remembered after you play one match there"], self.previewCfg.title))
	end
end

-- Called by MapFrame:SetShown when the window closes, however it is closed.
function Core:EndPreview()
	if not self.preview then return end
	self.preview = false
	self:ClearMap()
	if ns.Options then ns.Options:PreviewEnded() end
end

-- Called on every zone change. Decides what the window shows.
function Core:Evaluate()
	local inBG = MapData.InBattleground()
	if inBG then
		-- The preview's made-up match never follows you into a real one.
		if self.preview then MapFrame:SetShown(false) end
		local beh = ns.db.behaviour
		local here = ns.MapConfig.InstanceConfig()
		local wanted = here ~= nil and not beh.skipMaps[here.id]
		if not self.inBG then
			-- Just entered: forget a "closed by hand" from the previous match.
			self.inBG, self.closedThisMatch = true, false
			Objectives:Forget()
		end
		local mapID, source = MapData.ResolveMapID(false)
		if mapID then
			self.retries = 0
			if mapID ~= MapFrame.mapID or self.mapConfig ~= ns.MapConfig.Current() then self:ApplyMap(mapID, source) end
		else
			self:ClearMap()
			self:ScheduleRetry()
		end
		if ns.db.behaviour.autoShow and wanted and not self.closedThisMatch and not MapFrame:IsShown() then
			MapFrame:SetShown(true)
		end
	else
		if self.inBG then
			-- Left the battleground: drop teammates/objectives, close if we opened it.
			self.inBG = false
			self:ClearMap()
			Objectives:Forget()
			if ns.db.behaviour.hideOutside then MapFrame:SetShown(false) end
		end
		if self.preview then
			local mapID, source = MapData.ResolveMapID(true)
			if mapID and mapID ~= MapFrame.mapID then self:ApplyMap(mapID, source) end
		end
	end
	self:UpdateStatus()
	if ns.Options then ns.Options:UpdateFooter() end
end

function Core:ScheduleRetry()
	self.retries = (self.retries or 0) + 1
	if self.retries > RETRY_LIMIT or self.retryPending then return end
	self.retryPending = true
	C_Timer.After(RETRY_INTERVAL, function()
		self.retryPending = false
		self:Evaluate()
	end)
end

function Core:UpdateStatus()
	if not MapFrame:IsShown() then return end
	local parts = {}
	if self.preview then parts[#parts + 1] = "|cffffd100" .. L["Preview"] .. "|r" end
	if not MapFrame.mapID then
		if self.inBG then
			parts[#parts + 1] = (self.retries or 0) > RETRY_LIMIT
				and ("|cffe2553d" .. L["Map not available for this battleground"] .. "|r") or L["Waiting for map..."]
		else
			parts[#parts + 1] = L["Not in a battleground (|cffffffff/cm preview|r)"]
		end
	else
		-- Dead in a battleground: when the spirit healer's next wave comes.
		local res = self.inBG and Core:ResText()
		if res then parts[#parts + 1] = res end
		local u = Units:StatusText()
		if u then parts[#parts + 1] = u end
		local o = Objectives:StatusText()
		if o then parts[#parts + 1] = o end
		local c = ns.Callouts:StatusText()
		if c then parts[#parts + 1] = c end
	end
	MapFrame:SetStatus(table.concat(parts, "  "))
end

-- "Res in 0:17" while you are dead and the game gives the next wave's time.
-- (GetAreaSpiritHealerTime; idea from BattlegroundMapForever 6.1.8.)
function Core:ResText()
	local wave = GetAreaSpiritHealerTime
	if not wave or Util.Plain(UnitIsDeadOrGhost("player")) ~= true then return nil end
	local ok, left = pcall(wave)
	left = ok and Util.Plain(left) or nil
	if type(left) == "number" and left > 0 then
		return "|cffffd100" .. string.format(L["Res in %s"], Util.FormatSeconds(math.ceil(left))) .. "|r"
	end
end

-- Events ------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		if ... ~= ADDON_NAME then return end
		events:UnregisterEvent("ADDON_LOADED")
		Core:Init()
	elseif event == "PLAYER_LOGOUT" then
		-- Belt and braces: whatever happened during the session, the spot you
		-- dragged the window to is what gets written to disk.
		local w = ns.db and ns.db.window
		if w and w.rememberPosition and MapFrame.sessionPoint then w.point = MapFrame.sessionPoint end
	elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" then
		-- Put the window back where it was saved, after anything else moved it at login.
		if event == "PLAYER_ENTERING_WORLD" and not Core.positionRestored then
			Core.positionRestored = true
			MapFrame:RestorePosition()
		end
		Core:Evaluate()
	elseif event == "GROUP_ROSTER_UPDATE" then
		-- Someone joined or left the battleground raid: rebuild the marker list.
		Units:RequestFull()
	elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
		Units:RequestFull()
	end
end)

function Core:Init()
	Config.Init()
	MapFrame:Create()
	Units:Create(MapFrame.canvas, MapFrame.unitOverlay)
	Objectives:Create(MapFrame.overlay)
	ns.Flags:Create(MapFrame.overlay, MapFrame.unitOverlay)
	ns.BGChat:Init()
	ns.BaseDetector:Init()
	ns.Callouts:Init()
	ns.Score:Init()
	ns.QueuePop:Init()
	-- All checked against the Forever 1.60.1 API docs; SafeRegister skips any the client lacks.
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED",
		"GROUP_ROSTER_UPDATE", "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_LOGOUT" }) do
		Util.SafeRegister(events, e)
	end
	C_Timer.NewTicker(STATUS_INTERVAL, function() Core:UpdateStatus() end)
	if ns.Options then ns.Options:Register() end
end

-- Slash commands ----------------------------------------------------------------

local HELP = {
	L["/cm options [battlegrounds | window | players | bases | buttons | chat] - settings"],
	L["/cm keys - show keyboard shortcuts | /cm resetall - reset every setting"],
	L["/cm show | hide - open or close the map"],
	L["/cm lock | unlock - lock window position and size"],
	L["/cm reset - reset window position, size and zoom"],
	L["/cm preview [ab | wsg | av | di] - show a made-up match outside battlegrounds, again to close it"],
	L["/cm marker dots | icons | portraits - teammate marker style"],
	L["/cm marker circle | dot - shape of the dots"],
	L["/cm marker size <6-30> - teammate marker size"],
	L["/cm marker me dot | arrow - your own marker (dot like teammates, or facing arrow)"],
	L["/cm marker player <8-40> - your arrow size"],
	L["/cm marker class on | off - class colours for dots"],
	L["/cm marker color <RRGGBB> - dot colour when class colours are off"],
	L["/cm marker ring on | off - class-colour ring under icons/portraits"],
	L["/cm names always | hover | hidden - teammate names"],
	L["/cm dead normal | dim | fade | grey | hide - dead teammates"],
	L["/cm offline normal | dim | fade | grey | hide - disconnected teammates"],
	L["/cm labels on | off - base names"],
	L["/cm basesize <16-48> - base marker size"],
	L["/cm timer <seconds> - capture time used when the client gives none"],
	L["/cm flags on | off - Warsong Gulch flags on the map | /cm carriers on | off - flag carrier line"],
	L["/cm auto on | off - open/close automatically"],
	L["/cm alpha <0.2-1> - window opacity"],
	L["/cm base <name> | auto - say which base you are at (or right-click it on the map)"],
	L["/cm detect on | off - automatic base detection"],
	L["/cm radius <yards> | 0 - detection radius (0 = map default)"],
	L["/cm delay <seconds> - how long a new base must hold before it shows"],
	L["/cm buttons on | off - callout bar under the map"],
	L["/cm buttonheight <16-40> | spacing <0-10> - callout button size"],
	L["/cm format <text> - callout text, {base} and {call} (default: [{base}] {call})"],
	L["/cm cooldown <0-15> - seconds between callouts"],
	L["/cm channel auto | instance | raid | party - where callouts go"],
	L["/cm bases - base positions from the client, your position, distances"],
	L["/cm status | probe | poi | chat | learned | pos - diagnostics"],
}

local function OnOff(v)
	if v == "on" then return true elseif v == "off" then return false end
end

-- Applies every saved setting to the live UI. Safe to call any time.
local function Refresh()
	ns.Util.ApplyText()
	MapFrame:ApplySettings()
	Units:SettingsChanged()
	Objectives:Restyle()
	Objectives:Reposition()
	if ns.Flags.overlay then ns.Flags:Update() end
	if ns.Callouts.bar then ns.Callouts:Apply() end
	Core:UpdateStatus()
	if ns.Options then ns.Options:Refresh() end
end
Core.Refresh = Refresh
Core.ApplyAll = Refresh

-- "Reset all settings": back to defaults, keeping what was learned in matches.
function Core.ResetSettings()
	Config.ResetAll()
	MapFrame.sessionPoint, MapFrame.sessionPoints = nil, nil
	MapFrame:RestorePosition()
	MapFrame:SetLocked(ns.db.window.locked)
	Refresh()
	-- The preview goes back to the battleground's own window size too.
	if Core.preview and not Util.InCombat() then Core:StartPreview() end
	Util.Print(L["all settings reset to defaults"])
end

local STYLE_WORDS = { dots = "dot", dot_style = "dot", icons = "classicon", classicon = "classicon", portraits = "portrait", portrait = "portrait" }

local function Slash(msg)
	local args = {}
	for w in (msg or ""):lower():gmatch("%S+") do args[#args + 1] = w end
	local cmd, a, b = args[1], args[2], args[3]
	local db = ns.db

	if cmd == nil or cmd == "toggle" then
		MapFrame:SetShown(not MapFrame:IsShown(), true)
		if not MapFrame:IsShown() and Core.inBG then Core.closedThisMatch = true end
		Core:Evaluate()
	elseif cmd == "show" then
		Core.closedThisMatch = false
		MapFrame:SetShown(true, true)
		Core:Evaluate()
	elseif cmd == "hide" then
		if Core.inBG then Core.closedThisMatch = true end
		MapFrame:SetShown(false, true)
	elseif cmd == "lock" or cmd == "unlock" then
		MapFrame:SetLocked(cmd == "lock")
		Util.Print(cmd == "lock" and L["window locked"] or L["window unlocked"])
	elseif cmd == "reset" then
		Config.ResetWindow()
		MapFrame.sessionPoint, MapFrame.sessionPoints = nil, nil
		MapFrame:RestorePosition()
		MapFrame.zoom = 1
		MapFrame:Layout()
	elseif cmd == "preview" then
		if MapData.InBattleground() then Util.Print(L["already in a battleground"]) return end
		local cfg = a and ns.MapConfig.ByShort(a)
		if a and not cfg then Util.Print("preview ab | wsg | av | di") return end
		-- The window holds secure buttons, so it can't open or close in combat.
		if Util.InCombat() then Util.Print(L["the preview can't be opened or closed in combat"]) return end
		if Core.preview and MapFrame:IsShown() and (not cfg or cfg == Core.previewCfg) then
			-- The same preview again: close it (Skeide, 2026-12-20).
			MapFrame:SetShown(false, true)
			return
		end
		-- Open it, or switch to another battleground's preview.
		Core:StartPreview(cfg or ns.MapConfig.configs.ArathiBasin)
	elseif cmd == "marker" then
		local m = db.markers
		if STYLE_WORDS[a] then m.style = STYLE_WORDS[a]
		elseif a == "circle" or a == "dot" then m.shape = a
		elseif a == "size" and tonumber(b) then m.size = Util.Clamp(tonumber(b), 6, 30)
		elseif a == "player" and tonumber(b) then m.playerSize = Util.Clamp(tonumber(b), 8, 40)
		elseif a == "me" and (b == "dot" or b == "arrow") then m.playerStyle = b
		elseif a == "class" and OnOff(b) ~= nil then m.classColor = OnOff(b)
		elseif a == "ring" and OnOff(b) ~= nil then m.indicator = OnOff(b)
		elseif a == "color" and Util.HexToRGB(b) then m.color = { Util.HexToRGB(b) }
		else Util.Print("marker: dots | icons | portraits | circle | dot | size <n> | player <n> | class on|off | ring on|off | color RRGGBB") return end
		Refresh()
	elseif cmd == "names" and Config.NAME_MODES[a or ""] then
		db.markers.names = a; Refresh()
	elseif (cmd == "dead" or cmd == "offline") and Config.STATUS_LOOKS[a or ""] then
		db.markers[cmd] = a; Refresh()
	elseif cmd == "options" or cmd == "config" then
		-- The names from before 1.0.3 (map, teammates, communication, general) still work.
		local page = ({ battlegrounds = "Battlegrounds", bgs = "Battlegrounds", window = "Window", map = "Window", general = "Window",
			players = "Players", teammates = "Players", bases = "Bases and flags", flags = "Bases and flags",
			buttons = "Buttons", chat = "Chat", communication = "Chat" })[a or ""]
		if not (ns.Options and ns.Options:Open(page)) then Util.Print(L["settings window unavailable; use /cm help"]) end
	elseif cmd == "keys" then
		for _, call in ipairs(Config.CALLS) do Util.Print(ns.Callouts.SayOf(call) .. ":", ns.Options.KeysFor(call.id)) end
	elseif cmd == "resetall" then
		ns.Options:AskReset()
	elseif cmd == "base" then
		if not ns.BaseDetector:SetManualByName(a) then Util.Print(L["no base matching"], tostring(a)) end
	elseif cmd == "detect" and OnOff(a) ~= nil then
		db.detection.enabled = OnOff(a)
		if not db.detection.enabled then ns.BaseDetector.current = nil; ns.BaseDetector:Apply() end
	elseif cmd == "radius" and tonumber(a) then
		db.detection.radius = Util.Clamp(tonumber(a), 0, 200)
	elseif cmd == "delay" and tonumber(a) then
		db.detection.enterDelay = Util.Clamp(tonumber(a), 0, 10)
	elseif cmd == "buttons" and OnOff(a) ~= nil then
		db.callouts.enabled = OnOff(a); ns.Callouts:Apply()
	elseif cmd == "buttonheight" and tonumber(a) then
		db.callouts.height = Util.Clamp(tonumber(a), 16, 40); ns.Callouts:Apply()
	elseif cmd == "spacing" and tonumber(a) then
		db.callouts.spacing = Util.Clamp(tonumber(a), 0, 10); ns.Callouts:Apply()
	elseif cmd == "cooldown" and tonumber(a) then
		db.callouts.cooldown = Util.Clamp(tonumber(a), 0, 15)
	elseif cmd == "channel" and ({ auto = 1, instance = 1, raid = 1, party = 1 })[a or ""] then
		db.callouts.channel = ({ auto = "auto", instance = "INSTANCE_CHAT", raid = "RAID", party = "PARTY" })[a]
	elseif cmd == "format" then
		local text = (msg or ""):match("^%s*%S+%s+(.+)$") -- keep the user's capitals
		if text and text:find("{call}", 1, true) then
			db.callouts.format = text
			Util.Print(L["callout format:"], text, "->", ns.Callouts:Format(L["Blacksmith"], ns.Callouts.CALLS[4]))
		else
			Util.Print(L["format must contain {call}, e.g. /cm format [{base}] {call}"])
		end
	elseif cmd == "bases" then
		ns.BaseDetector:Report()
	elseif cmd == "probe" then
		Diagnostics.Probe()
	elseif cmd == "labels" and OnOff(a) ~= nil then
		db.objectives.labels = OnOff(a); Refresh()
	elseif cmd == "basesize" and tonumber(a) then
		db.objectives.size = Util.Clamp(tonumber(a), 16, 48); Refresh()
	elseif cmd == "timer" and tonumber(a) then
		db.objectives.contestedSeconds = Util.Clamp(tonumber(a), 5, 300)
	elseif cmd == "flags" and OnOff(a) ~= nil then
		db.objectives.flags = OnOff(a); Refresh()
	elseif cmd == "carriers" and OnOff(a) ~= nil then
		db.objectives.flagStatus = OnOff(a); Refresh()
	elseif cmd == "chat" then
		Diagnostics.Chat()
	elseif cmd == "learned" then
		Diagnostics.Learned()
	elseif cmd == "auto" and OnOff(a) ~= nil then
		db.behaviour.autoShow = OnOff(a)
	elseif cmd == "alpha" and tonumber(a) then
		db.window.alpha = Util.Clamp(tonumber(a), 0.2, 1)
		Core.ApplyAll()
	elseif cmd == "pos" then
		local w, f = ns.db.window, MapFrame.frame
		local function P(p) return p and table.concat({ tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p[4]) }, " ") or "none" end
		Util.Print("saved position:", P(w.point), "| remember:", tostring(w.rememberPosition))
		Util.Print("dragged this session:", P(MapFrame.sessionPoint))
		local pt, _, rel, x, y = f:GetPoint(1)
		Util.Print("window now:", tostring(pt), tostring(rel), x and math.floor(x) or "?", y and math.floor(y) or "?",
			"| left/top:", tostring(f:GetLeft() and math.floor(f:GetLeft())), tostring(f:GetTop() and math.floor(f:GetTop())),
			"| scale:", tostring(f:GetScale()), "| client-placed:", tostring(f.IsUserPlaced and f:IsUserPlaced()))
	elseif cmd == "bases" then
		Objectives:Debug()
	elseif cmd == "status" then
		Diagnostics.Status()
	elseif cmd == "poi" then
		Diagnostics.POIs()
	else
		for _, line in ipairs(HELP) do Util.Print(line) end
		return
	end
end

SLASH_BGQUICKCALL1 = "/cm"
SLASH_BGQUICKCALL2 = "/callmap"
SLASH_BGQUICKCALL3 = "/bgqc" -- the old names, from BG QuickCall
SLASH_BGQUICKCALL4 = "/bgquickcall"
SlashCmdList.BGQUICKCALL = Slash
