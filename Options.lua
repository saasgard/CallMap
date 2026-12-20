-- CallMap: the settings pages and what is on them.
--
-- Pages: Battlegrounds, Window, Players, Bases and flags, Buttons, Chat. They are
-- shown in our own window (OptionsWindow.lua, /cm options); the game's options
-- only get a page with a button that opens it. Never use the game's Settings
-- controls (RegisterProxySetting, CreateCheckbox, CreateDropdown ...): they taint
-- the game's own settings, see the top of OptionsWidgets.lua.
-- Every control reads and writes CallMapDB (SavedVariables), and every change
-- goes through Core.ApplyAll so it takes effect immediately, also in the preview.
-- Free text (button labels, message format) is edited in a small window.
local _, ns = ...
local Util, Config = ns.Util, ns.Config

local Options = {}
ns.Options = Options

-- Saves through set, then applies every setting to the live window.
local function Applying(set)
	return function(v)
		set(v)
		if ns.Core and ns.Core.ApplyAll then ns.Core.ApplyAll() end
	end
end

local function Choices(map, order)
	local list = {}
	for i, key in ipairs(order) do
		local v = map[key]
		list[i] = { value = key, text = type(v) == "table" and v.label or v }
	end
	return list
end

-- get and set for ns.db[group][key].
local function Bind(group, key)
	return function() return ns.db[group][key] end,
		Applying(function(v) ns.db[group][key] = v end)
end

local function Checkbox(page, group, key, label, tip)
	local get, set = Bind(group, key)
	page:Checkbox(label, get, set, tip)
end

local function Slider(page, group, key, label, lo, hi, step, tip)
	local get, set = Bind(group, key)
	page:Slider(label, lo, hi, step, get, set, tip)
end

local function Dropdown(page, group, key, label, map, order, tip)
	local get, set = Bind(group, key)
	page:Dropdown(label, Choices(map, order), get, set, tip)
end

local function Header(page, text) page:Header(text) end

local function Button(page, label, buttonText, onClick, tip)
	page:Button(label, buttonText, onClick, tip)
end

-- Pages -----------------------------------------------------------------------------------

local function BuildWindow(cat)
	Header(cat, "Size and look")
	Slider(cat, "window", "scale", "Window size", 0.5, 2, 0.05, "Makes the whole map window bigger or smaller. The corner grip changes its shape.")
	Slider(cat, "window", "zoom", "Map zoom", 1, 4, 0.25, "Kept for each battleground. Also: mouse wheel or - / + on the map.")
	Slider(cat, "window", "textSize", "Text size", 9, 18, 1, "All text in the window: flag line, buttons, names, title.")
	Slider(cat, "window", "alpha", "Window opacity", 0.2, 1, 0.05, "The whole window, markers and buttons too.")
	Slider(cat, "map", "artAlpha", "Map picture opacity", 0.1, 1, 0.05, "The map picture only. Markers stay solid.")
	Header(cat, "Position")
	Button(cat, "Move window", "Move", function() ns.MapFrame:StartMoveHint() end, "Opens and unlocks the map; drag its title bar.")
	Checkbox(cat, "window", "locked", "Lock window", "No moving or resizing.")
	cat:Checkbox("Remember window position",
		function() return ns.db.window.rememberPosition end,
		Applying(function(v)
			-- Only switching it OFF forgets the spot.
			ns.db.window.rememberPosition = v
			local w = ns.db.window
			if not v then
				w.point, w.positions = nil, nil
			else
				if not w.point then w.point = ns.MapFrame.sessionPoint end
				for key, p in pairs(ns.MapFrame.sessionPoints or {}) do
					w.positions = w.positions or {}
					if not w.positions[key] then w.positions[key] = p end
				end
			end
		end), "Off: the window starts in the default place each session.")
end

local function BuildPlayers(cat)
	Header(cat, "You")
	Checkbox(cat, "map", "showPlayer", "Show me on the map")
	Dropdown(cat, "markers", "playerStyle", "My marker", { arrow = "Yellow arrow (shows facing)", dot = "Dot like teammates" }, { "arrow", "dot" })
	Slider(cat, "markers", "playerSize", "My arrow size", 8, 40, 1, "Only for the arrow. The dot uses the teammate marker size.")
	Checkbox(cat, "markers", "playerCenter", "Gold centre on my dot", "Only for the dot: a gold centre, so it stands out from teammates.")
	Header(cat, "Teammates")
	Checkbox(cat, "map", "showTeammates", "Show teammates on the map")
	Dropdown(cat, "markers", "style", "Teammate markers", Config.TEAM_STYLES, { "dot", "classicon", "portrait" },
		"Dots and class icons are drawn by the game and always work. Portraits need teammate positions the game may hide in battlegrounds; then the class icon stays.")
	Slider(cat, "markers", "size", "Teammate marker size", 6, 30, 1, "In Alterac Valley they are drawn at 70% of this.")
	Dropdown(cat, "markers", "shape", "Dot shape", { circle = "Filled circle", dot = "Dot in circle" }, { "circle", "dot" }, "Only for dots.")
	Checkbox(cat, "markers", "classColor", "Class-coloured dots", "Off: all dots use one colour (/cm marker color RRGGBB).")
	Checkbox(cat, "markers", "indicator", "Class colour ring", "Only for class icons and portraits: a class-coloured ring around them.")
	Dropdown(cat, "markers", "names", "Teammate names", Config.NAME_MODES, { "always", "hover", "hidden" },
		"Always-visible names need readable positions. When the game hides them, names show on mouseover instead.")
	Dropdown(cat, "markers", "dead", "Dead teammates", Config.STATUS_LOOKS, { "normal", "dim", "fade", "grey", "hide" })
	Dropdown(cat, "markers", "offline", "Disconnected teammates", Config.STATUS_LOOKS, { "normal", "dim", "fade", "grey", "hide" })
end

local function BuildBases(cat)
	Header(cat, "Bases")
	Slider(cat, "objectives", "size", "Base marker size", 16, 48, 1, "In Alterac Valley they are drawn at 65% of this.")
	Checkbox(cat, "objectives", "labels", "Base names on hover", "Show a base, tower or graveyard name when the mouse is over its marker.")
	Checkbox(cat, "objectives", "ownership", "Show base ownership", "Blue ours, red theirs. Off: all bases grey (the game's own icon still shows).")
	Checkbox(cat, "objectives", "contested", "Show contested bases", "Ring in the attacker's colour plus a countdown. Needs base ownership on.")
	Header(cat, "Flags (Warsong Gulch, Darkspear Islands)")
	Checkbox(cat, "objectives", "flags", "Show flags on the map", "Drawn where the game reports each flag, with the game's own flag icon.")
	Checkbox(cat, "objectives", "flagStatus", "Show flag carriers at the top", "The EFC / FC line at the top of the map, read from the battleground announcements.")
	Header(cat, "Where you are")
	Checkbox(cat, "detection", "enabled", "Detect which base I'm at",
		"Map position when the game gives it, otherwise the area name. Right-click a base to set it by hand.")
	Slider(cat, "detection", "radius", "Detection radius (yards)", 0, 120, 5, "0 = the battleground's own.")
	Slider(cat, "detection", "enterDelay", "Seconds before a new base shows", 0, 5, 0.5)
end

-- EFC and HELP FC are in no battleground's bar now: nothing to set for them.
local function UsedAnywhere(id)
	for _, cfg in ipairs(ns.MapConfig.list) do
		if ns.MapConfig.UsesCall(cfg, id) then return true end
	end
	return false
end

-- The buttons that exist somewhere, in their order. A position is a place in this list.
local function InOrder()
	local list, buttons = {}, ns.db.callouts.buttons
	for _, call in ipairs(Config.CALLS) do
		if UsedAnywhere(call.id) then list[#list + 1] = call.id end
	end
	table.sort(list, function(a, b) return buttons[a].order < buttons[b].order end)
	return list
end

local function Position(id)
	for i, other in ipairs(InOrder()) do if other == id then return i end end
end

-- Moves a button to a position, swapping with whichever button held it.
local function SetPosition(id, pos)
	local buttons, other = ns.db.callouts.buttons, InOrder()[pos]
	if not other then return end
	buttons[id].order, buttons[other].order = buttons[other].order, buttons[id].order
end

local function BuildButtons(cat)
	Header(cat, "The bar")
	Checkbox(cat, "callouts", "enabled", "Show callout buttons under the map")
	Checkbox(cat, "callouts", "dropdown", "Click a base on the map to call it")
	Checkbox(cat, "callouts", "mapClicks", "Map clicks work in combat",
		"Bases: the base menu opens in combat too. Warsong Gulch: click where the enemy flag carrier is to call \"[Enemy base] EFC\". While in combat the map can't be panned, zoomed or moved.")
	Checkbox(cat, "callouts", "carriers", "Flag carrier row (WSG, Darkspear)",
		"EFC and FC with health above the buttons. Click the EFC to target him, right-click to ping him. Right-click our FC to ping him (assist). Works in combat.")
	Checkbox(cat, "callouts", "showLast", "Show last callout under the map")
	Slider(cat, "callouts", "lastSeconds", "Show it for (s)", 10, 600, 10)
	Slider(cat, "callouts", "height", "Button size (height)", 16, 40, 1, "Width fills the bar.")
	Slider(cat, "callouts", "spacing", "Button spacing", 0, 10, 1)
	Button(cat, "Button labels", "Edit labels", function() Options:OpenTextEditor() end,
		"Change the text on each button. The label is also the call in the message.")
	Button(cat, "Keyboard shortcuts", "Set keys", function() Options:OpenKeybindings() end,
		"Opens Keybindings > CallMap. A key press works like clicking the button.")
	local positions = {}
	for i = 1, #InOrder() do positions[i] = { value = i, text = tostring(i) } end
	for _, call in ipairs(Config.CALLS) do if UsedAnywhere(call.id) then
		local id = call.id
		local where = id == "inc10" and " (Alterac Valley)" or ""
		Header(cat, Config.SayDefault(call) .. where)
		local function Cfg() return ns.db.callouts.buttons[id] end
		cat:Checkbox("Show " .. Config.SayDefault(call),
			function() return Cfg().enabled end, Applying(function(v) Cfg().enabled = v end))
		cat:Dropdown("Position", positions,
			function() return Position(id) end, Applying(function(v) SetPosition(id, v) end),
			"1 is the leftmost; each row keeps this order. Picking a position swaps the two buttons.")
		cat:Dropdown("Colour", Choices(Config.BUTTON_COLORS, Config.BUTTON_COLOR_ORDER),
			function() return Cfg().color end, Applying(function(v) Cfg().color = v end))
	end end
end

local function BuildChat(cat)
	Header(cat, "Message")
	Dropdown(cat, "callouts", "channel", "Chat channel", ns.Callouts.CHANNELS, { "INSTANCE_CHAT", "auto", "RAID", "PARTY" })
	Button(cat, "Message format", "Edit format", function() Options:OpenTextEditor() end,
		"Default [{base}] {call}. {base} = base name, {call} = button label.")
	Slider(cat, "callouts", "cooldown", "Cooldown between callouts (s)", 0, 15, 0.5, "Anti-spam: clicks during the cooldown send nothing.")
	Header(cat, "Sounds")
	Checkbox(cat, "callouts", "soundSent", "Sound when my callout is sent")
	Checkbox(cat, "callouts", "soundError", "Sound when a callout cannot be sent")
	Checkbox(cat, "callouts", "soundIncoming", "Sound when a teammate calls INC", "Only when the game lets addons read chat text.")
end

-- Where the map opens: its own page so it is easy to find (Skeide, 2026-12-17).
local function BuildBattlegrounds(cat)
	Checkbox(cat, "behaviour", "autoShow", "Open the map in battlegrounds", "Off: it never opens by itself. /cm show still opens it.")
	Header(cat, "Open it in")
	-- One box per battleground: untick to keep the map closed there.
	for _, cfg in ipairs(ns.MapConfig.list) do
		local id = cfg.id
		cat:Checkbox(cfg.title,
			function() return not ns.db.behaviour.skipMaps[id] end,
			Applying(function(v) ns.db.behaviour.skipMaps[id] = (not v) or nil end),
			"Off: the map stays closed in " .. cfg.title .. ". /cm show still opens it.")
	end
	Header(cat, "Outside")
	Checkbox(cat, "behaviour", "hideOutside", "Hide outside battlegrounds", "Closes the map when you leave. /cm show still opens it anywhere.")
	Header(cat, "Extras")
	Checkbox(cat, "window", "queueTimer", "Join popup timer", "When a battleground queue pops: \"Enter in 0:32\" under the popup, the time the game gives you to enter.")
	Checkbox(cat, "window", "estimate", "Estimated winner", "Arathi Basin and Darkspear Islands: \"Win ~3:40\" or \"Loss ~3:40\" in the title, from the score display and how fast each team is gaining.")
end

-- Registration ----------------------------------------------------------------------------

local function PageError(title, err)
	Options.error = (Options.error or "") .. title .. ": " .. tostring(err) .. "\n"
	Util.Print("settings page error:", title, tostring(err))
end

-- look: the page changes how the map looks, so it comes with the preview.
function Options:Build()
	local New = ns.OptionsWidgets.NewPage
	self.allPages = {}
	for i, p in ipairs({
		{ "Battlegrounds", BuildBattlegrounds }, { "Window", BuildWindow, look = true }, { "Players", BuildPlayers, look = true },
		{ "Bases and flags", BuildBases, look = true }, { "Buttons", BuildButtons, look = true }, { "Chat", BuildChat },
	}) do
		local page = New(p[1], p[2], PageError)
		page.look = p.look
		self.allPages[i] = page
	end
	if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
		self.launcher = New("CallMap", self.BuildLauncher, PageError)
		self.category = Settings.RegisterCanvasLayoutCategory(self.launcher.frame, "CallMap")
		Settings.RegisterAddOnCategory(self.category)
	end
end

function Options:Register()
	local ok, err = pcall(self.Build, self)
	if not ok then self.error = tostring(err) end
end

-- After any change, a slash command or a reset: the open page shows the new values.
function Options:Refresh()
	for _, page in ipairs(self.allPages or {}) do
		if page.frame:IsVisible() then page:Refresh() end
	end
end

function Options:OpenKeybindings()
	if Settings.KEYBINDINGS_CATEGORY_ID then
		pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID, BINDING_HEADER_BGQUICKCALL)
	else
		Util.Print("open Options > Keybindings > CallMap")
	end
end

-- Current keys for a callout, for display ("none" when unbound).
function Options.KeysFor(id)
	local k1, k2 = GetBindingKey("BGQUICKCALL_" .. id:upper())
	if k1 and k2 then return k1 .. ", " .. k2 end
	return k1 or "none"
end

-- Text editor: button labels + message format --------------------------------------------

function Options:OpenTextEditor()
	local f = self.editor
	if not f then
		f = CreateFrame("Frame", "CallMapTextEditor", UIParent)
		f:SetFrameStrata("FULLSCREEN_DIALOG")
		f:SetSize(400, 84 + (#Config.CALLS + 1) * 26 + 34)
		f:SetPoint("CENTER")
		f:EnableMouse(true)
		f:SetMovable(true)
		f:RegisterForDrag("LeftButton")
		f:SetScript("OnDragStart", f.StartMoving)
		f:SetScript("OnDragStop", f.StopMovingOrSizing)
		local bg = f:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.05, 0.06, 0.08, 0.97)
		local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		title:SetPoint("TOP", 0, -10)
		title:SetText("CallMap: labels and message")
		local function Head(text, x)
			local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			h:SetPoint("TOPLEFT", x, -32)
			h:SetText(text)
		end
		Head("On the button", 110)
		Head("In the chat message", 230)
		local TOP = -52
		f.edits, f.says = {}, {}
		local function Box(i, x, w)
			local e = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
			e:SetSize(w, 20)
			e:SetPoint("TOPLEFT", x, TOP + 4 - (i - 1) * 26)
			e:SetAutoFocus(false)
			e:SetMaxLetters(40)
			e:SetScript("OnEscapePressed", e.ClearFocus)
			e:SetScript("OnEnterPressed", e.ClearFocus)
			return e
		end
		local function Label(i, text)
			local l = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			l:SetPoint("TOPLEFT", 14, TOP - (i - 1) * 26)
			l:SetText(text)
		end
		for i, call in ipairs(Config.CALLS) do
			Label(i, Config.SayDefault(call))
			f.edits[call.id] = Box(i, 112, 100)
			f.says[call.id] = Box(i, 232, 150)
			f.says[call.id]:SetScript("OnTextChanged", function() Options:UpdateEditorPreview() end)
		end
		Label(#Config.CALLS + 1, "Message format")
		f.format = Box(#Config.CALLS + 1, 112, 270)
		f.format:SetMaxLetters(120)
		f.preview = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		f.preview:SetPoint("TOPLEFT", 14, TOP - (#Config.CALLS + 1) * 26)
		f.format:SetScript("OnTextChanged", function() Options:UpdateEditorPreview() end)

		local function Btn(text, x, onClick)
			local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
			b:SetSize(90, 22)
			b:SetPoint("BOTTOM", x, 10)
			b:SetText(text)
			b:SetScript("OnClick", onClick)
		end
		Btn("Save", -100, function() Options:SaveTexts() f:Hide() end)
		Btn("Defaults", 0, function() Options:FillEditor(true) end)
		Btn("Cancel", 100, function() f:Hide() end)
		self.editor = f
	end
	self:FillEditor(false)
	f:Show()
end

function Options:FillEditor(defaults)
	local f = self.editor
	for _, call in ipairs(Config.CALLS) do
		local e = ns.db.callouts.buttons[call.id]
		f.edits[call.id]:SetText(defaults and call.label or e.label)
		f.says[call.id]:SetText(defaults and Config.SayDefault(call) or e.say or e.label)
	end
	f.format:SetText(defaults and Config.DEFAULTS.callouts.format or ns.db.callouts.format)
	self:UpdateEditorPreview()
end

function Options:UpdateEditorPreview()
	local f = self.editor
	local fmt = f.format:GetText() or ""
	if not fmt:find("{call}", 1, true) then
		f.preview:SetText("|cffe2553dThe format must contain {call}|r")
	else
		local label = f.says.inc2:GetText() or ""
		f.preview:SetText("Example: " .. fmt:gsub("{base}", "Blacksmith"):gsub("{call}", function() return label end))
	end
end

function Options:SaveTexts()
	local f = self.editor
	for _, call in ipairs(Config.CALLS) do
		local text = (f.edits[call.id]:GetText() or ""):gsub("[|\r\n]", "")
		ns.db.callouts.buttons[call.id].label = text:match("%S") and text or call.label
		local say = (f.says[call.id]:GetText() or ""):gsub("[|\r\n]", "")
		ns.db.callouts.buttons[call.id].say = say:match("%S") and say or Config.SayDefault(call)
	end
	local fmt = (f.format:GetText() or ""):gsub("[|\r\n]", "")
	if fmt:find("{call}", 1, true) then ns.db.callouts.format = fmt end
	ns.Core.ApplyAll()
end
