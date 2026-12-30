-- CallMap: defaults and saved settings.
local _, ns = ...
local L = ns.L
local Util = ns.Util

local Config = {}
ns.Config = Config

-- Colours from the approved design.
Config.COLORS = {
	ours     = { Util.HexToRGB("#4C9AFF") },
	theirs   = { Util.HexToRGB("#E2553D") },
	neutral  = { 0.62, 0.62, 0.62 },
	player   = { 1.00, 0.82, 0.00 }, -- yellow arrow
	fallback = { 0.85, 0.85, 0.85 }, -- teammate colour when class is unknown/secret
}

-- Marker textures. Both atlases are the ones Blizzard's own
-- UnitPositionFrameTemplate uses on this build, so they are known to exist.
Config.MARKER_STYLES = {
	circle = "WhiteCircle-RaidBlips",
	dot    = "WhiteDotCircle-RaidBlips",
}
Config.PLAYER_ARROW = "UI-WorldMapArrow"
Config.INDICATOR_RING = "WhiteCircle-RaidBlips"
-- Gold centre drawn on top of your own dot (a gold coin atlas of the client).
Config.PLAYER_CENTER = "auctionhouse-icon-coin-gold"
Config.PLAYER_CENTER_SCALE = 0.55

Config.TEAM_STYLES = { dot = L["Class-coloured dots"], classicon = L["Class icons"], portrait = L["Portraits (needs readable positions)"] }
Config.NAME_MODES = { always = L["Always (needs readable positions)"], hover = L["On mouseover"], hidden = L["Hidden"] }
Config.STATUS_LOOKS = { normal = L["Same as alive"], dim = L["Darker"], fade = L["Faded"], grey = L["Grey"], hide = L["Hidden"] }

-- Button colour presets (Settings > Buttons > Colour).
Config.BUTTON_COLORS = {
	red    = { label = L["Red"],    rgb = { 0.30, 0.12, 0.10 } },
	orange = { label = L["Orange"], rgb = { 0.40, 0.22, 0.05 } },
	yellow = { label = L["Yellow"], rgb = { 0.38, 0.33, 0.05 } },
	green  = { label = L["Green"],  rgb = { 0.13, 0.36, 0.18 } },
	blue   = { label = L["Blue"],   rgb = { 0.12, 0.25, 0.45 } },
	purple = { label = L["Purple"], rgb = { 0.30, 0.15, 0.40 } },
	grey   = { label = L["Grey"],   rgb = { 0.25, 0.25, 0.27 } },
	amber  = { label = L["Amber"],  rgb = { 0.48, 0.32, 0.02 } },
	darkred = { label = L["Dark red"], rgb = { 0.20, 0.04, 0.04 } },
}
Config.BUTTON_COLOR_ORDER = { "red", "darkred", "orange", "amber", "yellow", "green", "blue", "purple", "grey" }

-- The callouts. `id` never changes (saved settings and key bindings use it).
-- maps: which battlegrounds show the call (nil = the ones whose config lists it).
Config.CALLS = {
	-- label: text on the button. say: the call in the chat message ("[Farm] 2 INC").
	-- en: the English call, to know an untouched text saved before translations.
	{ id = "efc",  label = L["EFC"], en = "EFC", color = "purple", note = "WSG / Darkspear: where the enemy flag carrier is (from the flag on the map, else your spot)" },
	{ id = "fc",   label = L["HELP FC"], en = "HELP FC", color = "blue",   note = "WSG / Darkspear: our flag carrier needs help (at the carrier, else your spot)" },
	{ id = "inc1", label = "1",  say = L["1 INC"], en = "1 INC" },
	{ id = "inc2", label = "2",  say = L["2 INC"], en = "2 INC" },
	{ id = "inc3", label = "3",  say = L["3 INC"], en = "3 INC" },
	{ id = "inc4", label = "4",  say = L["4 INC"], en = "4 INC" },
	{ id = "inc5", label = "5+", say = L["5+ INC"], en = "5+ INC" },
	{ id = "inc10", label = "10+", say = L["10+ INC"], en = "10+ INC", note = "Alterac Valley: a raid-sized group" },
	-- row = 2: the second row by default. Each battleground can set its own (secondRow).
	{ id = "safe", label = L["SAFE"], en = "SAFE", row = 2 },
	{ id = "help", label = L["HELP"], en = "HELP", color = "amber" },
	{ id = "lost", label = L["LOST"], en = "LOST", color = "darkred", row = 2 },
}

function Config.SayDefault(c)
	return c.say or c.label
end

-- Button and call texts are saved, so an untouched text would stay in the old
-- language when a translation arrives or the game's language changes. The
-- defaults they came from are saved too: a text still equal to its default
-- follows the new default, one the player wrote stays.
local function FollowLanguage(callouts)
	local was = type(callouts.defaultTexts) == "table" and callouts.defaultTexts or {}
	local now = {}
	for _, c in ipairs(Config.CALLS) do
		local e = callouts.buttons[c.id]
		local old = was[c.id] or { label = c.say and c.label or c.en, say = c.en }
		local label, say = c.label, Config.SayDefault(c)
		if e.label == old.label then e.label = label end
		if e.say == old.say then e.say = say end
		now[c.id] = { label = label, say = say }
	end
	callouts.defaultTexts = now
end

-- Labels up to 0.6.0 were the message text too ("1 INC").
local OLD_LABELS = { inc1 = "1 INC", inc2 = "2 INC", inc3 = "3 INC", inc4 = "4 INC", inc5 = "5+ INC" }

function Config.DefaultColor(c)
	return c.color or (c.id == "safe" and "green") or "red"
end

local function DefaultButtons()
	local t = {}
	for i, c in ipairs(Config.CALLS) do
		t[c.id] = { enabled = true, order = i, color = Config.DefaultColor(c), label = c.label, say = Config.SayDefault(c) }
	end
	return t
end

Config.DEFAULTS = {
	version = 1,
	window = {
		shown = false,       -- remembered visibility while in a battleground
		locked = false,
		width = 300,
		height = 240,
		point = nil,         -- { point, relPoint, x, y }
		zoom = 1,
		alpha = 1,           -- whole window transparency (General)
		scale = 1,           -- whole window scale (Map)
		rememberPosition = true,
		estimate = true,     -- estimated winner and time in the title (resource BGs)
		queueTimer = true,   -- countdown under the "enter battleground" popup
		textSize = 11,       -- base text size for the window (General)
	},
	map = {
		artAlpha = 1,        -- map picture transparency (Map)
		showPlayer = true,   -- your arrow
		showTeammates = true,
	},
	markers = {
		style = "dot",       -- "dot" | "classicon" | "portrait" (see Config.TEAM_STYLES)
		shape = "circle",    -- dot shape: key of Config.MARKER_STYLES
		size = 12,           -- teammate marker size in screen pixels
		playerStyle = "arrow", -- your own marker: "arrow" (small, shows facing) or "dot" (like teammates)
		playerCenter = true, -- gold centre on your own dot
		playerSize = 16,     -- player arrow size in screen pixels (arrow style)
		classColor = true,   -- colour dots by class (Skeide's choice)
		color = { 0.85, 0.85, 0.85 }, -- dot colour when classColor is off
		indicator = false,   -- class-coloured ring behind class icons / portraits
		names = "hover",     -- "always" | "hover" | "hidden"
		dead = "dim",        -- "dim" | "fade" | "grey" | "hide" | "normal"
		offline = "fade",    -- same choices, for disconnected teammates
		statusInterval = 0.25, -- seconds between dead/offline checks
		overlayInterval = 0.1, -- seconds between name/portrait position reads (only when positions are readable)
	},
	objectives = {
		labels = true,       -- show base names
		ownership = true,    -- colour bases by owner (off: all grey, game icon still shown)
		contested = true,    -- dashed ring + countdown on contested bases
		size = 26,           -- base marker size in screen pixels
		contestedSeconds = 60, -- capture timer when the client gives no time
		flags = true,        -- Warsong Gulch: draw flags where the game reports them
		flagStatus = true,   -- Warsong Gulch: "Our flag / Their flag" line from BG announcements
	},
	detection = {
		enabled = true,      -- detect which base you are at
		radius = 0,          -- yards; 0 = use the map config's value (Maps\*.lua)
		exitFactor = 1.3,    -- stay "at" a base until radius x this
		switchMargin = 10,   -- yards another base must be closer before switching
		enterDelay = 1.5,    -- seconds a new base must hold before it is shown
		leaveDelay = 2.5,    -- seconds before "no base" is shown
		aliases = {},        -- subzone name -> base key, learned from manual picks
	},
	callouts = {
		enabled = true,      -- show the button bar under the map
		height = 22,         -- button height in pixels (width fills the bar)
		spacing = 3,         -- pixels between buttons
		format = "[{base}] {call}", -- {base} = base name, {call} = button text
		cooldown = 3,        -- seconds between callouts (anti-spam)
		channel = "INSTANCE_CHAT", -- "auto" | "INSTANCE_CHAT" | "RAID" | "PARTY"
		dropdown = true,     -- left-click a base on the map for its own six buttons
		mapClicks = true,    -- base menu in combat, WSG "click where the EFC is" (MapClicks.lua)
		carriers = true,     -- EFC / FC row with health in WSG and Darkspear (Carriers.lua)
		buttons = DefaultButtons(), -- [id] = { enabled, order, color, label }
		soundSent = true,    -- soft click when a callout is sent
		soundError = true,   -- error sound when a callout could not be sent
		soundIncoming = false, -- sound when a teammate's message contains "INC"
		showLast = true,     -- show the last callout in the status line
		lastSeconds = 120,   -- for this long
	},
	lastCallout = nil,       -- { text, channel, base, time, state }
	objectiveCoords = {},    -- [mapID][key] = { x, y, name } as last reported by the client
	mapIDs = {},             -- [configID] = uiMapID the client used in a real match
	scoreRates = {},         -- [configID][bases] = points per second, measured in matches
	zoneSamples = {},        -- [configID][areaKey] = { {x, y}, ... } your own positions per area (learned)
	flagTextures = {},       -- [texture] = "Alliance"|"Horde", learned from flag announcements
	poiStates = {},          -- [configID][textureIndex] = { state, faction, seen, confirmed } learned from BG chat
	behaviour = {
		autoShow = true,     -- open when entering a battleground
		hideOutside = true,  -- close when leaving, and stay closed outside battlegrounds
		skipMaps = {},       -- [configID] = true: don't open the map in that battleground (Skeide, 2026-12-17)
	},
}

function Config.Init()
	-- Renamed from BG QuickCall in 0.8.0: settings saved under the old name
	-- (BGQuickCallDB, from the old SavedVariables file copied as CallMap.lua)
	-- are copied over once (copy, not move: the old data stays as a backup).
	if type(CallMapDB) ~= "table" and type(BGQuickCallDB) == "table" then CallMapDB = BGQuickCallDB end
	-- BGQuickCallDB is left as it is (a backup; never cleared, so the old
	-- BG QuickCall saved file is never emptied even if both addons load).
	CallMapDB = CallMapDB or {}
	-- Buttons saved by an older version keep their order; calls added since go after them.
	local saved = {}
	local old = CallMapDB.callouts and CallMapDB.callouts.buttons
	if type(old) == "table" then for id in pairs(old) do saved[id] = true end end
	local fresh = next(saved) == nil
	-- Split old labels into button label + message text. An unchanged old default
	-- becomes the new short label; a custom label stays and is also the message.
	if type(old) == "table" then
		for _, c in ipairs(Config.CALLS) do
			local e = old[c.id]
			if type(e) == "table" and e.say == nil and type(e.label) == "string" then
				if e.label == OLD_LABELS[c.id] then
					e.label, e.say = c.label, Config.SayDefault(c)
				else
					e.say = e.label
				end
			end
		end
	end
	-- The map opens by itself only in battlegrounds CallMap has a config for; the
	-- old switches for that are gone (Skeide, 2026-12-17: new battlegrounds come
	-- with an update).
	local beh = CallMapDB.behaviour
	if type(beh) == "table" then beh.arathiOnly, beh.supportedOnly = nil, nil end
	-- 0.6.15: your marker is a small arrow again (Skeide: the dot was hard to spot,
	-- the old 22 px arrow covered teammates).
	local mk = CallMapDB.markers
	if type(mk) == "table" and not mk.smallArrow then
		mk.smallArrow = true
		mk.playerStyle = "arrow"
		if mk.playerSize == nil or mk.playerSize >= 20 then mk.playerSize = 16 end
	end
	-- 0.6.9 defaulted to 12, which crowded the window.
	local w = CallMapDB.window
	if type(w) == "table" and w.textSize == 12 and not w.textSize11 then w.textSize = 11 end
	if type(w) == "table" then w.textSize11 = true end
	Util.MergeDefaults(CallMapDB, Config.DEFAULTS)
	ns.db = CallMapDB
	ns.db.markers.smallArrow = true -- the 0.6.15 switch runs once only
	local m = ns.db.markers
	-- 0.1.x stored the dot shape in "style".
	if Config.MARKER_STYLES[m.style] then m.shape, m.style = m.style, "dot" end
	if not Config.TEAM_STYLES[m.style] then m.style = "dot" end
	if not Config.MARKER_STYLES[m.shape] then m.shape = "circle" end
	if not Config.NAME_MODES[m.names] then m.names = "hover" end
	if not Config.STATUS_LOOKS[m.dead] then m.dead = "dim" end
	if not Config.STATUS_LOOKS[m.offline] then m.offline = "fade" end
	m.dimDead = nil
	FollowLanguage(ns.db.callouts)
	-- Button settings: keep valid ids, unique orders 1..6, known colours, non-empty labels.
	local b = ns.db.callouts.buttons
	local used = {}
	local calls = {}
	for _, c in ipairs(Config.CALLS) do if fresh or saved[c.id] then calls[#calls + 1] = c end end
	for _, c in ipairs(Config.CALLS) do if not (fresh or saved[c.id]) then calls[#calls + 1] = c; b[c.id].order = nil end end
	for _, c in ipairs(calls) do
		local e = b[c.id]
		if type(e.order) ~= "number" or used[e.order] or e.order < 1 or e.order > #Config.CALLS then e.order = nil end
		if e.order then used[e.order] = true end
		if not Config.BUTTON_COLORS[e.color] then e.color = Config.DefaultColor(c) end
		if type(e.label) ~= "string" or e.label:gsub("%s", "") == "" then e.label = c.label end
		if type(e.say) ~= "string" or e.say:gsub("%s", "") == "" then e.say = Config.SayDefault(c) end
	end
	for _, c in ipairs(calls) do
		local e = b[c.id]
		if not e.order then
			for n = 1, #Config.CALLS do if not used[n] then e.order, used[n] = n, true break end end
		end
	end
	-- A call added since the saved version goes right after the call before it
	-- in the default list (10+ after 5+), not at the end.
	if not fresh then
		for idx, c in ipairs(Config.CALLS) do
			local prev = Config.CALLS[idx - 1]
			if not saved[c.id] and prev then
				local seq = {}
				for _, d in ipairs(Config.CALLS) do if d ~= c then seq[#seq + 1] = d end end
				table.sort(seq, function(x, y) return b[x.id].order < b[y.id].order end)
				local at = #seq + 1
				for p, d in ipairs(seq) do if d == prev then at = p + 1 break end end
				table.insert(seq, at, c)
				for p, d in ipairs(seq) do b[d.id].order = p end
			end
		end
	end
end

-- Resets everything except data the addon learned in matches.
function Config.ResetAll()
	local keep = { lastProbe = CallMapDB.lastProbe, objectiveCoords = CallMapDB.objectiveCoords,
		aliases = CallMapDB.detection and CallMapDB.detection.aliases, poiStates = CallMapDB.poiStates,
		mapIDs = CallMapDB.mapIDs, zoneSamples = CallMapDB.zoneSamples, scoreRates = CallMapDB.scoreRates, flagTextures = CallMapDB.flagTextures }
	wipe(CallMapDB)
	Util.MergeDefaults(CallMapDB, Config.DEFAULTS)
	CallMapDB.lastProbe = keep.lastProbe
	CallMapDB.objectiveCoords = keep.objectiveCoords or {}
	CallMapDB.detection.aliases = keep.aliases or {}
	CallMapDB.poiStates = keep.poiStates or {}
	CallMapDB.mapIDs = keep.mapIDs or {}
	CallMapDB.zoneSamples = keep.zoneSamples or {}
	CallMapDB.scoreRates = keep.scoreRates or {}
	CallMapDB.flagTextures = keep.flagTextures or {}
	Config.Init()
end

function Config.ResetWindow()
	local w = ns.db.window
	w.width, w.height = Config.DEFAULTS.window.width, Config.DEFAULTS.window.height
	w.point, w.zoom, w.centers, w.views, w.positions = nil, 1, nil, nil, nil
end
