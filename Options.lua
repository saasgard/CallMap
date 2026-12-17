-- CallMap: settings (Esc > Options > AddOns > CallMap, or /bgqc options).
--
-- Pages: Map, Teammates, Buttons, Communication, General (subcategories under
-- "CallMap"). Built on Blizzard's Settings API as found in the Forever
-- 1.60.1 UI source: RegisterVerticalLayoutCategory/Subcategory,
-- RegisterProxySetting, CreateCheckbox/Slider/Dropdown, and
-- CreateSettingsButtonInitializer / CreateSettingsListSectionHeaderInitializer
-- added through SettingsPanel:GetLayout(category).
-- Every control reads and writes CallMapDB (SavedVariables), and every change
-- goes through Core.ApplyAll so it takes effect immediately.
-- Free text (button labels, message format) is edited in a small window of our
-- own, because the Settings list has no text box control.
local _, ns = ...
local Util, Config = ns.Util, ns.Config

local Options = {}
ns.Options = Options

local function Apply()
	if ns.Core and ns.Core.ApplyAll then ns.Core.ApplyAll() end
end

local function Choices(map, order, labelKey)
	return function()
		local c = Settings.CreateControlTextContainer()
		for _, key in ipairs(order) do
			local v = map[key]
			c:Add(key, type(v) == "table" and v[labelKey or "label"] or v)
		end
		return c:GetData()
	end
end

local counter = 0
-- Proxy setting with custom get/set.
local function Proxy(cat, varType, label, default, get, set)
	counter = counter + 1
	return Settings.RegisterProxySetting(cat, "BGQC_SETTING_" .. counter, varType, label, default, get, function(v)
		set(v)
		Apply()
	end)
end

-- Proxy setting bound to ns.db[group][key].
local function Bind(cat, group, key, varType, label)
	return Proxy(cat, varType, label, Config.DEFAULTS[group][key],
		function() return ns.db[group][key] end,
		function(v) ns.db[group][key] = v end)
end

local function Checkbox(cat, group, key, label, tip)
	Settings.CreateCheckbox(cat, Bind(cat, group, key, Settings.VarType.Boolean, label), tip)
end

local function SliderOpts(lo, hi, step)
	local opts = Settings.CreateSliderOptions(lo, hi, step)
	if MinimalSliderWithSteppersMixin and opts.SetLabelFormatter then
		opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
	end
	return opts
end

local function Slider(cat, group, key, label, lo, hi, step, tip)
	Settings.CreateSlider(cat, Bind(cat, group, key, Settings.VarType.Number, label), SliderOpts(lo, hi, step), tip)
end

local function Dropdown(cat, group, key, label, map, order, tip)
	Settings.CreateDropdown(cat, Bind(cat, group, key, Settings.VarType.String, label), Choices(map, order), tip)
end

local function Header(cat, text)
	SettingsPanel:GetLayout(cat):AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

local function Button(cat, label, buttonText, onClick, tip)
	SettingsPanel:GetLayout(cat):AddInitializer(CreateSettingsButtonInitializer(label, buttonText, onClick, tip, true))
end

-- Pages -----------------------------------------------------------------------------------

local function BuildMap(cat)
	Slider(cat, "window", "scale", "Map scale", 0.5, 2, 0.05, "Size of the whole map window.")
	Slider(cat, "window", "zoom", "Map zoom", 1, 4, 0.25, "Also: mouse wheel or - / + on the map.")
	Slider(cat, "map", "artAlpha", "Map transparency", 0.1, 1, 0.05, "Transparency of the map picture only. Markers stay solid.")
	Checkbox(cat, "objectives", "labels", "Base names on hover", "Show a base, tower or graveyard name when the mouse is over its marker.")
	Checkbox(cat, "objectives", "ownership", "Show base ownership", "Blue ours, red theirs. Off: all bases grey (the game's own icon still shows).")
	Checkbox(cat, "objectives", "contested", "Show contested bases", "Dashed ring in the attacker's colour plus a countdown.")
	Slider(cat, "objectives", "size", "Base marker size", 16, 48, 1)
	Slider(cat, "objectives", "contestedSeconds", "Capture time (s) where it isn't known", 5, 300, 5, "Arathi Basin (60 s) and Alterac Valley (240 s) use their own. This is for other battlegrounds, such as Darkspear Islands.")
	Checkbox(cat, "objectives", "flags", "Show flags (WSG, Darkspear)", "Drawn where the game reports each flag, with the game's own flag icon.")
	Checkbox(cat, "objectives", "flagStatus", "Show flag carriers (WSG, Darkspear)", "Our flag / their flag line at the top of the map, read from the battleground announcements.")
	Checkbox(cat, "map", "showPlayer", "Show my position", "Your own marker on the map.")
	Checkbox(cat, "map", "showTeammates", "Show teammate positions")
end

local function BuildTeammates(cat)
	Dropdown(cat, "markers", "style", "Teammate markers", Config.TEAM_STYLES, { "dot", "classicon", "portrait" },
		"Dots and class icons are drawn by the game and always work. Portraits need teammate positions the game may hide in battlegrounds; then the class icon stays.")
	Dropdown(cat, "markers", "names", "Teammate names", Config.NAME_MODES, { "always", "hover", "hidden" },
		"Always-visible names need readable positions. When the game hides them, names show on mouseover instead.")
	Checkbox(cat, "markers", "classColor", "Class-coloured dots", "Off: all dots use one colour (/bgqc marker color RRGGBB).")
	Checkbox(cat, "markers", "indicator", "Class colour ring", "A class-coloured ring under class icons and portraits.")
	Dropdown(cat, "markers", "shape", "Dot shape", { circle = "Filled circle", dot = "Dot in circle" }, { "circle", "dot" })
	Slider(cat, "markers", "size", "Teammate marker size", 6, 30, 1)
	Dropdown(cat, "markers", "playerStyle", "My marker", { arrow = "Yellow arrow (shows facing)", dot = "Dot like teammates" }, { "arrow", "dot" })
	Checkbox(cat, "markers", "playerCenter", "Gold centre on my dot", "Marks your own dot with a gold centre so it stands out from teammates.")
	Slider(cat, "markers", "playerSize", "My arrow size", 8, 40, 1, "Only for the arrow. The dot uses the teammate marker size.")
	Dropdown(cat, "markers", "dead", "Dead teammates", Config.STATUS_LOOKS, { "normal", "dim", "fade", "grey", "hide" })
	Dropdown(cat, "markers", "offline", "Disconnected teammates", Config.STATUS_LOOKS, { "normal", "dim", "fade", "grey", "hide" })
end

local POSITIONS = {}
local POSITION_ORDER = {}
for i = 1, #Config.CALLS do
	POSITIONS[tostring(i)] = tostring(i)
	POSITION_ORDER[i] = tostring(i)
end

-- Moves a button to a position, swapping with whichever button held it.
local function SetOrder(id, newPos)
	local buttons = ns.db.callouts.buttons
	local old = buttons[id].order
	for otherId, e in pairs(buttons) do
		if otherId ~= id and e.order == newPos then e.order = old end
	end
	buttons[id].order = newPos
end
Options.SetOrder = SetOrder

local function BuildButtons(cat)
	Checkbox(cat, "callouts", "enabled", "Show callout buttons under the map")
	Checkbox(cat, "callouts", "dropdown", "Click a base on the map to call it")
	Checkbox(cat, "callouts", "mapClicks", "Map clicks work in combat",
		"Bases: the base menu opens in combat too. Warsong Gulch: click where the enemy flag carrier is to call \"[Enemy base] EFC\". While in combat the map can't be panned, zoomed or moved.")
	Checkbox(cat, "callouts", "carriers", "Flag carrier row (WSG, Darkspear)",
		"EFC and FC with health above the buttons. Click the EFC to target him, right-click to ping him. Right-click our FC to ping him (assist). Works in combat.")
	Slider(cat, "callouts", "height", "Button size (height)", 16, 40, 1, "Width fills the bar.")
	Slider(cat, "callouts", "spacing", "Button spacing", 0, 10, 1)
	Button(cat, "Button labels", "Edit labels", function() Options:OpenTextEditor() end,
		"Change the text on each button. The label is also the call in the message.")
	Button(cat, "Keyboard shortcuts", "Set keys", function() Options:OpenKeybindings() end,
		"Opens Keybindings > CallMap. A key press works like clicking the button.")
	for i, call in ipairs(Config.CALLS) do
		local id = call.id
		Header(cat, Config.SayDefault(call) .. (call.note and " (flag battlegrounds)" or ""))
		local function Cfg() return ns.db.callouts.buttons[id] end
		Settings.CreateCheckbox(cat, Proxy(cat, Settings.VarType.Boolean, "Show " .. Config.SayDefault(call), true,
			function() return Cfg().enabled end, function(v) Cfg().enabled = v end))
		Settings.CreateDropdown(cat, Proxy(cat, Settings.VarType.String, "Position", tostring(i),
			function() return tostring(Cfg().order) end, function(v) SetOrder(id, tonumber(v)) end),
			Choices(POSITIONS, POSITION_ORDER), "1 = leftmost. Picking a taken position swaps the two buttons.")
		Settings.CreateDropdown(cat, Proxy(cat, Settings.VarType.String, "Colour", Config.DefaultColor(call),
			function() return Cfg().color end, function(v) Cfg().color = v end),
			Choices(Config.BUTTON_COLORS, Config.BUTTON_COLOR_ORDER))
	end
end

local function BuildCommunication(cat)
	Dropdown(cat, "callouts", "channel", "Chat channel", ns.Callouts.CHANNELS, { "INSTANCE_CHAT", "auto", "RAID", "PARTY" })
	Button(cat, "Message format", "Edit format", function() Options:OpenTextEditor() end,
		"Default [{base}] {call}. {base} = base name, {call} = button label.")
	Slider(cat, "callouts", "cooldown", "Cooldown between callouts (s)", 0, 15, 0.5, "Anti-spam: clicks during the cooldown send nothing.")
	Checkbox(cat, "callouts", "soundSent", "Sound when my callout is sent")
	Checkbox(cat, "callouts", "soundError", "Sound when a callout cannot be sent")
	Checkbox(cat, "callouts", "soundIncoming", "Sound when a teammate calls INC", "Only when the game lets addons read chat text.")
	Checkbox(cat, "callouts", "showLast", "Show last callout under the map")
	Slider(cat, "callouts", "lastSeconds", "Show it for (s)", 10, 600, 10)
end

-- Where the map opens: its own page so it is easy to find (Skeide, 2026-12-17).
local function BuildBattlegrounds(cat)
	Checkbox(cat, "behaviour", "autoShow", "Open the map in battlegrounds", "Off: it never opens by itself. /bgqc show still opens it.")
	Header(cat, "Battlegrounds")
	-- One box per battleground: untick to keep the map closed there.
	for _, cfg in ipairs(ns.MapConfig.list) do
		local id = cfg.id
		Settings.CreateCheckbox(cat, Proxy(cat, Settings.VarType.Boolean, cfg.title, true,
			function() return not ns.db.behaviour.skipMaps[id] end,
			function(v) ns.db.behaviour.skipMaps[id] = (not v) or nil end),
			"Off: the map stays closed in " .. cfg.title .. ". /bgqc show still opens it.")
	end
	Checkbox(cat, "behaviour", "supportedOnly", "Only these battlegrounds", "Off: other battlegrounds get a plain map too.")
	Header(cat, "Outside")
	Checkbox(cat, "behaviour", "hideOutside", "Hide outside battlegrounds", "Closes the map when you leave. /bgqc show still opens it anywhere.")
end

local function BuildGeneral(cat)
	Button(cat, "Move window", "Move", function() ns.MapFrame:StartMoveHint() end, "Opens and unlocks the map; drag its title bar.")
	Checkbox(cat, "window", "locked", "Lock window", "No moving or resizing.")
	Settings.CreateCheckbox(cat, Proxy(cat, Settings.VarType.Boolean, "Remember window position", true,
		function() return ns.db.window.rememberPosition end,
		function(v)
			-- Only switching it OFF forgets the spot. The settings panel can call this
			-- with "on" by itself (opening, closing, defaults), which used to wipe the
			-- saved position whenever the window had not been dragged that session.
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
	Slider(cat, "window", "alpha", "Window transparency", 0.2, 1, 0.05)
	Checkbox(cat, "window", "queueTimer", "Join popup timer", "When a battleground queue pops: \"Enter in 0:32\" under the popup, the time the game gives you to enter.")
	Checkbox(cat, "window", "estimate", "Estimated winner", "Arathi Basin and Darkspear Islands: \"Win ~3:40\" or \"Loss ~3:40\" in the title, from the score display and how fast each team is gaining.")
	Slider(cat, "window", "textSize", "Text size", 9, 18, 1, "Size of all text in the window: flag line, buttons, names, title.")
	Checkbox(cat, "detection", "enabled", "Detect which base I'm at",
		"Map position when the game gives it, otherwise the area name. Right-click a base to set it by hand.")
	Slider(cat, "detection", "radius", "Detection radius (yards, 0 = map default)", 0, 120, 5)
	Slider(cat, "detection", "enterDelay", "Seconds before a new base is shown", 0, 5, 0.5)
	Button(cat, "Reset settings", "Reset all", function() StaticPopup_Show("BGQUICKCALL_RESET") end,
		"Every setting back to default. Learned base positions are kept.")
end

-- Registration ----------------------------------------------------------------------------

function Options:Build()
	local root = Settings.RegisterVerticalLayoutCategory("CallMap")
	Button(root, "Map window", "Show / hide", function() ns.MapFrame:SetShown(not ns.MapFrame:IsShown(), true) end)
	for _, cfg in ipairs(ns.MapConfig.list) do
		local short = cfg.short
		Button(root, "Preview outside a battleground", cfg.title, function()
			if SlashCmdList.BGQUICKCALL then SlashCmdList.BGQUICKCALL("preview " .. short) end
		end)
	end
	local pages = {
		{ "Battlegrounds", BuildBattlegrounds }, { "Map", BuildMap }, { "Teammates", BuildTeammates }, { "Buttons", BuildButtons },
		{ "Communication", BuildCommunication }, { "General", BuildGeneral },
	}
	self.pages = {}
	for _, p in ipairs(pages) do
		local sub = Settings.RegisterVerticalLayoutSubcategory(root, p[1])
		local ok, err = pcall(p[2], sub)
		if not ok then self.pageErrors = (self.pageErrors or "") .. p[1] .. ": " .. tostring(err) .. "\n" end
		self.pages[p[1]] = sub
	end
	Settings.RegisterAddOnCategory(root)
	self.category = root

	StaticPopupDialogs["BGQUICKCALL_RESET"] = {
		text = "Reset all CallMap settings to their defaults?",
		button1 = YES or "Yes",
		button2 = NO or "No",
		OnAccept = function() ns.Core.ResetSettings() end,
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
	}
end

function Options:Register()
	if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting and SettingsPanel) then
		self.error = "Settings API missing"
		return
	end
	local ok, err = pcall(self.Build, self)
	if not ok then
		self.error = tostring(err)
		self.category = self.category -- keep whatever got registered
	end
	if self.pageErrors then self.error = (self.error or "") .. self.pageErrors end
end

local function CategoryID(cat)
	return cat and (cat.GetID and cat:GetID() or cat.ID)
end

function Options:Open(page)
	local cat = page and self.pages and self.pages[page] or self.category
	if not cat then return false end
	return (pcall(Settings.OpenToCategory, CategoryID(cat)))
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
	Apply()
end
