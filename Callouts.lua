-- CallMap: callout buttons (1, 2, 3, 4, 5+, SAFE, and EFC / HELP FC where flags exist).
--
-- HOW MESSAGES ARE SENT, AND WHY THIS IS ALLOWED
-- In a battleground on Forever, chat sending is restricted for addon code: a call
-- to SendChatMessage from an addon (or from a chat box an addon filled in) is
-- blocked with ADDON_ACTION_BLOCKED. Seen in game, 0.6.1.
-- So the addon never sends chat itself. Each button is a secure macro button
-- (SecureActionButtonTemplate, type "macro") whose macro text is "/i [Farm] 2 INC".
-- When the PLAYER clicks it (or presses its key), the game runs that macro line
-- exactly like a macro on the action bar. This is the method Blizzard provides
-- for addons; nothing is sent on a timer, an event or automatically.
--
-- The cost: secure buttons can't be changed during combat. The macro text is
-- prepared out of combat for the base you are at, and is frozen while you are in
-- combat. The status line says so when the frozen base differs from where you are
-- now. The buttons live on their own frame (not inside the map window), so the
-- map can still be moved, resized and closed in combat.
--
-- Delivery is confirmed by the game echoing the message back on that channel.
local _, ns = ...
local L = ns.L
local Util = ns.Util

local Callouts = {}
ns.Callouts = Callouts

Callouts.CALLS = ns.Config.CALLS

-- Saved per-button settings for a call: { enabled, order, color, label, say }.
local function ButtonCfg(call)
	return ns.db.callouts.buttons[call.id]
end
Callouts.ButtonCfg = ButtonCfg

local function LabelOf(call)
	return ButtonCfg(call).label
end
Callouts.LabelOf = LabelOf

-- The call as written in chat ("2 INC"); the button itself may just say "2".
local function SayOf(call)
	return ButtonCfg(call).say or LabelOf(call)
end
Callouts.SayOf = SayOf

local function Sound(kind)
	local db = ns.db.callouts
	local kit = SOUNDKIT and ({
		sent = db.soundSent and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON,
		error = db.soundError and SOUNDKIT.UI_GARRISON_ARCHITECT_TABLE_BUILDING_PLACEMENT_ERROR,
		incoming = db.soundIncoming and SOUNDKIT.READY_CHECK,
	})[kind]
	if kit then pcall(PlaySound, kit) end
end

Callouts.CHANNELS = {
	auto = L["Automatic (like Blizzard's quick chat)"],
	INSTANCE_CHAT = L["Instance (/i)"],
	RAID = L["Raid (/raid)"],
	PARTY = L["Party (/p)"],
}

local ECHO_EVENTS = {
	CHAT_MSG_INSTANCE_CHAT = "INSTANCE_CHAT", CHAT_MSG_INSTANCE_CHAT_LEADER = "INSTANCE_CHAT",
	CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID",
	CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY",
}
local ECHO_TIMEOUT = 3
local ARM_INTERVAL = 0.25
local GREEN, RED, GREY, YELLOW = { 0.35, 0.85, 0.4 }, { 0.89, 0.33, 0.24 }, { 0.75, 0.75, 0.75 }, { 1, 0.82, 0 }
local SLASH = { INSTANCE_CHAT = "/i ", RAID = "/raid ", PARTY = "/p " }

-- Starts the reason of every call that is only shown, never sent (the preview).
local NOT_SENT = L["Preview, not sent"]
Callouts.NOT_SENT = NOT_SENT

-- Message --------------------------------------------------------------------------

-- "[{base}] {call}" -> "[Blacksmith] 2 INC". Tokens: {base}, {call}.
function Callouts:Format(baseName, call, carrier)
	local fmt = ns.db.callouts.format
	if type(fmt) ~= "string" or not fmt:find("{call}", 1, true) then fmt = ns.Config.DEFAULTS.callouts.format end
	-- Flag calls name the carrier when announced: "[Mid] EFC Suigetsu".
	local say = SayOf(call)
	if carrier then say = say .. " " .. carrier end
	local msg = fmt:gsub("{base}", function() return baseName end):gsub("{call}", function() return say end)
	msg = msg:gsub("[|\r\n;]", "") -- no escape codes, line breaks or macro separators
	msg = msg:gsub("^[/#%s]+", "")   -- never a slash command
	return msg:sub(1, 240)
end

-- Channel the client will accept right now, or nil.
function Callouts:ResolveChannel()
	local want = ns.db.callouts.channel
	local inInstance = IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
	local inHome = IsInGroup(LE_PARTY_CATEGORY_HOME)
	if want == "auto" then
		-- Same rule as Blizzard's GamepadSendChat on this build.
		local nI = GetNumGroupMembers(LE_PARTY_CATEGORY_INSTANCE)
		local nH = GetNumGroupMembers(LE_PARTY_CATEGORY_HOME)
		if nI > 0 then return nI <= 5 and "INSTANCE_CHAT" or "RAID" end
		if nH > 0 then return nH <= 5 and "PARTY" or "RAID" end
		return nil
	elseif want == "INSTANCE_CHAT" then
		return inInstance and "INSTANCE_CHAT" or nil
	elseif want == "RAID" then
		return IsInRaid() and "RAID" or nil
	elseif want == "PARTY" then
		return (inHome or inInstance) and "PARTY" or nil
	end
end

-- The battleground whose calls the bar shows (Arathi Basin's set outside one).
function Callouts:MapCfg()
	return ns.MapConfig.Current() or ns.MapConfig.configs.ArathiBasin
end

-- What a click would send. Returns msg, channel, rec (sendable) or msg?, nil, rec?, reason.
function Callouts:Plan(call, rec)
	if not ButtonCfg(call).enabled then return nil, nil, nil, string.format(L["%s is turned off in settings"], SayOf(call)) end
	local cfg = self:MapCfg()
	if not ns.MapConfig.UsesCall(cfg, call.id) then
		return nil, nil, nil, string.format(L["%s is not used in %s"], SayOf(call), cfg.title)
	end
	local carrier
	if not rec and (call.id == "efc" or call.id == "fc") and ns.Flags then
		-- Flag calls go to where the carrier is, when the game shows it; else your spot.
		local place, how, name = ns.Flags:CarrierPlace(call.id, cfg)
		rec, carrier = place, name
		self.carrierHow = self.carrierHow or {}
		self.carrierHow[call.id] = how
	end
	-- No base detected: the game's area name, so the bar still works (0.7.3).
	rec = rec or ns.BaseDetector:Shown() or ns.BaseDetector:AreaFallback()
	if not rec then return nil, nil, nil, L["Where are you? Click the place name in the title bar, or right-click a base"] end
	local msg = self:Format(ns.Objectives.CallName(rec), call, carrier)
	if ns.Core.preview or not ns.MapData.InBattleground() then return msg, nil, rec, NOT_SENT .. ": " .. msg end
	local channel = self:ResolveChannel()
	if not channel then return msg, nil, rec, L["No battleground chat channel available"] end
	return msg, channel, rec
end

-- Secure buttons ---------------------------------------------------------------------

-- Puts the macro on a button, or clears it (then a click does nothing but explain why).
-- Out of combat only.
local function SetMacro(b, msg, channel, rec, reason)
	local text = (msg and channel) and (SLASH[channel] .. msg) or nil
	if b.macro ~= text then
		b:SetAttribute("type", text and "macro" or nil)
		b:SetAttribute("macrotext", text)
		b.macro = text
	end
	b.armed = text and { text = msg, channel = channel, rec = rec } or nil
	b.reason = reason
end

-- Prepares every bar button for the current base. Runs often out of combat; in
-- combat the buttons keep what they had.
-- ignoreCooldown: combat is starting. Buttons frozen in their "wait" state would
-- stay dead for the whole fight, so they are armed regardless.
function Callouts:Arm(ignoreCooldown)
	if Util.InCombat() then return end
	local left = self:CooldownLeft()
	local cooling = left > 0 and not ignoreCooldown
	for i, call in ipairs(self.CALLS) do
		local msg, channel, rec, reason = self:Plan(call)
		if cooling and channel then
			channel, reason = nil, string.format(L["Wait %.1fs (anti-spam)"], left)
		end
		SetMacro(self.buttons[i], msg, channel, rec, reason)
	end
	self.armedRec = ns.BaseDetector:Shown() or ns.BaseDetector:AreaFallback()
	if self.estButton then
		local msg, channel, reason = self:EstimatePlan()
		if cooling and channel then channel, reason = nil, string.format(L["Wait %.1fs (anti-spam)"], left) end
		SetMacro(self.estButton, msg, channel, nil, reason)
	end
end

-- "Estimate: we lose in ~10:40 (1200 vs 1350)" for battleground chat.
function Callouts:EstimatePlan()
	local S = ns.Score
	local e = S and S.estimate
	if not e then return nil, nil, L["No estimate yet"] end
	local mine = ns.MapData.PlayerFaction()
	if not mine then return nil, nil, L["Your faction is not known"] end
	local theirs = mine == "Alliance" and "Horde" or "Alliance"
	local secs = e.eta > 120 and math.floor(e.eta / 10 + 0.5) * 10 or e.eta
	local msg = string.format(e.winner == mine and L["Estimate: we win in ~%s"] or L["Estimate: we lose in ~%s"], Util.FormatSeconds(secs))
	local a, b = S.teams[mine].score, S.teams[theirs].score
	if a and b then msg = msg .. " " .. string.format(L["(%d vs %d)"], a, b) end
	if e.final then msg = msg .. ", " .. string.format(L["final ~%d-%d"], e.final[mine], e.final[theirs]) end
	if ns.Core.preview or not ns.MapData.InBattleground() then return msg, nil, NOT_SENT .. ": " .. msg end
	local channel = self:ResolveChannel()
	if not channel then return msg, nil, L["No battleground chat channel available"] end
	return msg, channel
end

-- After the secure click ran (PostClick, insecure). The macro already went out
-- if the button was armed; this only records and gives feedback.
function Callouts:AfterClick(b)
	local a = b.armed
	if not a then
		local preview = b.reason and b.reason:find(NOT_SENT, 1, true) == 1
		self:Flash(b.reason or L["Not available"], preview and YELLOW or RED)
		if not preview then Sound("error") end
		return
	end
	local now = GetTime()
	self:Record(a.text, a.channel, a.rec, "sent")
	Sound("sent")
	self.pending = { text = a.text, channel = a.channel, at = now }
	self:Flash(string.format(L["Sent: %s"], a.text), GREY)
	self:StartCooldown()
	C_Timer.After(ECHO_TIMEOUT, function()
		if self.pending and self.pending.at == now then
			self.pending = nil
			if ns.db.lastCallout then ns.db.lastCallout.state = "no echo" end
			self:Flash(string.format(L["No echo from chat for: %s"], a.text), YELLOW)
		end
	end)
end

function Callouts:CooldownLeft()
	if not self.lastSendAt then return 0 end
	return math.max(0, self.lastSendAt + (ns.db.callouts.cooldown or 0) - GetTime())
end

function Callouts:StartCooldown()
	local cd = ns.db.callouts.cooldown or 0
	self.lastSendAt = GetTime()
	self:Arm()
	if cd > 0 then C_Timer.After(cd + 0.05, function() Callouts:Arm() end) end
end

function Callouts:Record(msg, channel, rec, state)
	self.recentText = msg
	ns.db.lastCallout = { text = msg, channel = channel, base = rec and rec.key or nil, time = time and time() or 0, state = state }
	self.lastAt = GetTime()
end

function Callouts:OnEcho(event, text)
	local p = self.pending
	-- A teammate's message that mentions INC: optional sound (only when the text is readable).
	if type(text) == "string" and not Util.IsSecret(text) and text ~= self.recentText
		and (text:upper():find("INC", 1, true) or text:find(L["INC"], 1, true)) then
		Sound("incoming")
	end
	if not p or ECHO_EVENTS[event] ~= p.channel and not (p.channel == "RAID" and ECHO_EVENTS[event] == "INSTANCE_CHAT") then return end
	-- The text can be secret in a match; then any message on the channel right
	-- after our send is taken as the echo.
	if Util.IsSecret(text) or text == p.text then
		self.pending = nil
		if ns.db.lastCallout then ns.db.lastCallout.state = "delivered" end
		self:Flash(string.format(L["Delivered: %s"], p.text), GREEN)
	end
end

-- UI ------------------------------------------------------------------------------------

local function StyleButton(b, call)
	local cfg = ButtonCfg(call)
	local c = (ns.Config.BUTTON_COLORS[cfg.color] or ns.Config.BUTTON_COLORS.red).rgb
	b.rgb = c
	b.bg:SetColorTexture(c[1], c[2], c[3], 0.95)
	b.text:SetText(cfg.label)
end

-- Enabled calls for this battleground, in the user's order.
function Callouts:OrderedCalls()
	local list = {}
	local cfg = self:MapCfg()
	for i, call in ipairs(self.CALLS) do
		if ButtonCfg(call).enabled and ns.MapConfig.UsesCall(cfg, call.id) then list[#list + 1] = i end
	end
	table.sort(list, function(a, b) return ButtonCfg(self.CALLS[a]).order < ButtonCfg(self.CALLS[b]).order end)
	return list
end

local function CreateCallButton(parent, name, call)
	local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
	-- Act on release for both mouse and key (one click = one message).
	b:SetAttribute("useOnKeyDown", false)
	b:RegisterForClicks("AnyUp")
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.15)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER")
	ns.Util.Text(b.text, 0)
	b.flash = b:CreateTexture(nil, "OVERLAY")
	b.flash:SetAllPoints()
	b.flash:SetColorTexture(1, 1, 1, 0.5)
	b.flash:SetAlpha(0)
	b.call = call
	return b
end

local function Flash(b)
	b.flashUntil = GetTime() + 0.25
	b.flash:SetAlpha(0.6)
end

function Callouts:Init()
	local bar = ns.MapFrame.bar
	self.bar = bar
	-- The secure buttons sit on their own frame, placed over the map's bar area
	-- (copied position, never anchored to the map window).
	local holder = CreateFrame("Frame", "CallMapBar", UIParent)
	holder:SetFrameStrata(ns.MapFrame.frame:GetFrameStrata())
	holder:Hide()
	self.holder = holder
	if ns.Carriers then ns.Carriers:Init(holder) end
	self.buttons = {}
	for i, call in ipairs(self.CALLS) do
		local b = CreateCallButton(holder, "CallMapButton_" .. call.id, call)
		b:SetScript("PostClick", function(btn, _, down)
			if down then return end
			Flash(btn)
			Callouts:AfterClick(btn)
		end)
		b:SetScript("OnEnter", function(btn)
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:SetText(btn.armed and btn.armed.text or (btn.reason or L["Not available"]))
			local cid = btn.call and btn.call.id
			if cid == "efc" or cid == "fc" then
				local how = Callouts.carrierHow and Callouts.carrierHow[cid]
				local where = how == "flag" and L["where the flag is on the map"]
					or how == "teammate" and L["where the carrier is on the map"]
					or how == "you" and L["your location (you carry the flag)"]
					or L["your location (carrier's spot not known)"]
				GameTooltip:AddLine(string.format(L["Place: %s"], where), 0.7, 0.85, 1, true)
			end
			if btn.armed and Util.InCombat() then
				GameTooltip:AddLine(L["Fixed during combat"], 0.7, 0.7, 0.7)
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", GameTooltip_Hide)
		self.buttons[i] = b
	end

	-- The estimate in the title ("Loss ~10:40") is a secure button too: a click
	-- posts it in battleground chat. Placed over the title text like the bar.
	local est = CreateFrame("Button", "CallMapEstimateButton", UIParent, "SecureActionButtonTemplate")
	est:SetAttribute("useOnKeyDown", false)
	est:RegisterForClicks("AnyUp")
	est:SetFrameStrata(ns.MapFrame.frame:GetFrameStrata())
	local hl = est:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.12)
	est:SetScript("PostClick", function(btn, _, down)
		if down then return end
		Callouts:AfterClick(btn)
	end)
	est:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(L["Estimated result"])
		if ns.Score then ns.Score:Tooltip(GameTooltip) end
		GameTooltip:AddLine(btn.armed and string.format(L["Click to post: %s"], btn.armed.text) or (btn.reason or L["Nothing to post yet"]), 0.5, 0.8, 1, true)
		if btn.armed and Util.InCombat() then GameTooltip:AddLine(L["Fixed during combat: posts the estimate from when combat started"], 0.7, 0.7, 0.7, true) end
		GameTooltip:Show()
	end)
	est:SetScript("OnLeave", GameTooltip_Hide)
	est:Hide()
	self.estButton = est

	-- Confirmation text over the bottom of the map.
	local toast = ns.MapFrame.unitOverlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	toast:SetPoint("BOTTOM", ns.MapFrame.viewport, "BOTTOM", 0, 4)
	ns.Util.Text(toast, 0, true)
	toast:SetAlpha(0)
	self.toast = toast

	local driver = CreateFrame("Frame", nil, UIParent)
	local acc = 0
	driver:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		Callouts:OnUpdate()
		if Util.InCombat() then return end
		-- Position every frame, so the buttons move with the window while it is
		-- dragged or resized. Macros are refreshed less often.
		local arm = acc >= ARM_INTERVAL
		if arm then acc = 0 end
		local ok, err = pcall(Callouts.Sync, Callouts, not arm)
		if not ok then Callouts.lastError = tostring(err) end
		if arm then pcall(Callouts.ArmMenuTimer, Callouts) end
		if ns.MapClicks then
			local okM, errM = pcall(ns.MapClicks.Sync, ns.MapClicks)
			if not okM then ns.MapClicks.lastError = tostring(errM) end
		end
	end)
	for event in pairs(ECHO_EVENTS) do Util.SafeRegister(driver, event) end
	Util.SafeRegister(driver, "ADDON_ACTION_BLOCKED")
	Util.SafeRegister(driver, "ADDON_ACTION_FORBIDDEN")
	Util.SafeRegister(driver, "PLAYER_REGEN_ENABLED")
	-- Fires just before the combat lock: last chance to arm the buttons.
	Util.SafeRegister(driver, "PLAYER_REGEN_DISABLED")
	Util.SafeRegister(driver, "UPDATE_BINDINGS")
	driver:SetScript("OnEvent", function(_, event, a1)
		if ECHO_EVENTS[event] then
			Callouts:OnEcho(event, a1)
		elseif event == "PLAYER_REGEN_DISABLED" then
			pcall(Callouts.Arm, Callouts, true)
		elseif event == "PLAYER_REGEN_ENABLED" then
			Callouts:Sync()
			Callouts:BindKeys()
		elseif event == "UPDATE_BINDINGS" then
			Callouts:BindKeys()
		elseif a1 == ns.name then
			Callouts.blocked = (Callouts.blocked or 0) + 1
			Callouts:Flash(L["The game blocked an action from CallMap"], RED)
		end
	end)
	self.driver = driver

	self:CreateDropdown()
	if ns.MapClicks then ns.MapClicks:Init() end
	self:Apply()
	self:BindKeys()
end

-- Shows/hides the bar area and sizes it from settings.
-- Calls on the bar, split into rows: main row, then the second row.
-- Each battleground decides which calls go on the second row.
function Callouts:Rows()
	local main, second = {}, {}
	local cfg = self:MapCfg()
	for _, i in ipairs(self:OrderedCalls()) do
		local list = ns.MapConfig.OnSecondRow(cfg, self.CALLS[i]) and second or main
		list[#list + 1] = i
	end
	return main, second
end

function Callouts:Apply()
	local db = ns.db.callouts
	local main, second = self:Rows()
	local rows = (#main > 0 and 1 or 0) + (#second > 0 and 1 or 0)
	-- Flag battlegrounds: the carrier row (Carriers.lua) on top of the calls.
	self.carrierRow = ns.Carriers and ns.Carriers:Wanted(ns.Core.mapConfig) or false
	if self.carrierRow then rows = rows + 1 end
	local h = rows > 0 and (rows * db.height + (rows - 1) * db.spacing) or 0
	ns.MapFrame:SetBarHeight(db.enabled and h or 0)
	self:Layout()
end

function Callouts:Layout()
	self.layoutDirty = true
	Util.AfterCombat("layout", function() Callouts:Sync() end)
end

-- Out of combat: places the secure bar over the map's bar area, lays out the
-- buttons and prepares their macros.
-- placeOnly: just follow the map's position (cheap, every frame).
function Callouts:Sync(placeOnly)
	if Util.InCombat() or not self.holder then return end
	local db = ns.db.callouts
	local bar, holder = self.bar, self.holder
	local want = db.enabled and ns.MapFrame:IsShown() and bar:IsShown() and bar:GetLeft() ~= nil
	if not want then
		self:PlaceEstimate()
		if holder:IsShown() then holder:Hide() end
		if not placeOnly then self:Arm() end
		return
	end
	local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local l, b, w, h = bar:GetLeft(), bar:GetBottom(), bar:GetWidth(), bar:GetHeight()
	local key = string.format("%.2f %.1f %.1f %.1f %.1f", scale, l, b, w, h)
	if key ~= self.placed or self.layoutDirty then
		self.placed, self.layoutDirty = key, false
		holder:SetScale(scale)
		holder:ClearAllPoints()
		holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
		holder:SetSize(w, h)
		self:LayoutButtons(w)
	end
	self:PlaceEstimate()
	if placeOnly and holder:IsShown() then return end
	-- Always above the map window and everything drawn inside it.
	local f = ns.MapFrame.frame
	if holder:GetFrameStrata() ~= f:GetFrameStrata() then holder:SetFrameStrata(f:GetFrameStrata()) end
	local level = math.min(f:GetFrameLevel() + 60, 9000)
	if holder:GetFrameLevel() < level then holder:SetFrameLevel(level) end
	holder:SetAlpha(f:GetAlpha())
	if not holder:IsShown() then holder:Show() end
	if not placeOnly then self:Arm() end
end

-- Out of combat: the estimate button follows the title text while an estimate shows.
function Callouts:PlaceEstimate()
	local b = self.estButton
	if not b or Util.InCombat() then return end
	local label = ns.MapFrame.frame and ns.MapFrame.frame.titleText
	local show = ns.Score and ns.Score.estimate and ns.MapFrame:IsShown() and label and label:GetLeft() ~= nil
	if not show then
		if b:IsShown() then b:Hide() end
		return
	end
	local f = ns.MapFrame.frame
	local scale = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	b:SetScale(scale)
	b:ClearAllPoints()
	b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", label:GetLeft() - 2, label:GetBottom() - 2)
	b:SetSize((label:GetStringWidth() or label:GetWidth() or 60) + 4, (label:GetHeight() or 12) + 4)
	local level = math.min(f:GetFrameLevel() + 60, 9000)
	if b:GetFrameLevel() < level then b:SetFrameLevel(level) end
	if not b:IsShown() then b:Show() end
end

function Callouts:LayoutButtons(w)
	local db = ns.db.callouts
	for _, b in ipairs(self.buttons) do b:Hide() end
	local y = 0
	if ns.Carriers then
		if self.carrierRow then
			ns.Carriers:Layout(w, db.height, 0, db.spacing)
			y = db.height + db.spacing
		else
			ns.Carriers:Hide()
		end
	end
	-- Each row shares the full bar width between its buttons.
	for _, row in ipairs({ self:Rows() }) do
		local n = #row
		if n > 0 then
			local bw = (w - (n - 1) * db.spacing) / n
			if bw <= 0 then return end
			for pos, i in ipairs(row) do
				local b = self.buttons[i]
				StyleButton(b, b.call)
				b:SetSize(bw, db.height)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", self.holder, "TOPLEFT", (pos - 1) * (bw + db.spacing), -y)
				b:Show()
			end
			y = y + db.height + db.spacing
		end
	end
end

function Callouts:Flash(text, color)
	color = color or GREY
	self.toast:SetText(text)
	self.toast:SetTextColor(color[1], color[2], color[3])
	self.toast:SetAlpha(1)
	self.toastUntil = GetTime() + 2.5
end

function Callouts:OnUpdate()
	local now = GetTime()
	local cooling = self:CooldownLeft() > 0
	for _, b in ipairs(self.buttons) do
		if b.flashUntil and now >= b.flashUntil then
			b.flashUntil = nil
			b.flash:SetAlpha(0)
		end
		-- Dim while cooling down (texture colour only; the secure frame is untouched).
		local c = b.rgb
		if c then b.bg:SetColorTexture(c[1], c[2], c[3], cooling and 0.45 or 0.95) end
	end
	if self.toastUntil then
		local left = self.toastUntil - now
		if left <= 0 then
			self.toastUntil = nil
			self.toast:SetAlpha(0)
		elseif left < 0.5 then
			self.toast:SetAlpha(left / 0.5)
		end
	end
	local menu = self.menu
	if menu and menu:IsShown() and not Util.InCombat() and self.menuUntil and now > self.menuUntil and not menu:IsMouseOver() then
		menu:Hide()
	end
end

-- Key bindings -------------------------------------------------------------------------
-- Bindings.xml lists the actions so they appear in Options > Keybindings. The
-- keys chosen there are turned into "click this secure button" bindings, so a
-- key press sends exactly like a click. Out of combat only (game rule).

function Callouts:BindKeys()
	if not (self.driver and SetOverrideBindingClick and ClearOverrideBindings) then return end
	Util.AfterCombat("bindings", function()
		ClearOverrideBindings(Callouts.driver)
		for _, call in ipairs(Callouts.CALLS) do
			local keys = { GetBindingKey("BGQUICKCALL_" .. call.id:upper()) }
			for _, key in ipairs(keys) do
				SetOverrideBindingClick(Callouts.driver, false, key, "CallMapButton_" .. call.id, "LeftButton")
			end
		end
	end)
end

-- Per-base drop-down (left-click a base on the map) -------------------------------------
-- Same secure buttons, prepared for the clicked base. It opens out of combat
-- only and is placed by screen position (not anchored to the map).

function Callouts:CreateDropdown()
	-- Explicitly protected, so the click snippets (MapClicks.lua) may open it in combat.
	local menu = CreateFrame("Frame", "CallMapBaseMenu", UIParent, "SecureHandlerBaseTemplate")
	menu:SetFrameStrata("DIALOG")
	menu:EnableMouse(true)
	menu:Hide()
	local bg = menu:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.06, 0.08, 0.95)
	menu.title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	menu.title:SetPoint("TOP", 0, -3)
	menu.buttons = {}
	for i, call in ipairs(self.CALLS) do
		local b = CreateCallButton(menu, "CallMapMenuButton_" .. call.id, call)
		b:SetScript("PostClick", function(btn, _, down)
			if down then return end
			Flash(btn)
			Callouts:AfterClick(btn)
			if not Util.InCombat() then menu:Hide() end
		end)
		menu.buttons[i] = b
	end
	-- TIMER: posts this base's capture countdown ("[Farm] Horde caps in 0:42").
	-- Only in the base menu, only while that base is under attack with a known timer.
	local t = CreateCallButton(menu, "CallMapMenuButton_timer", { id = "timer" })
	t.bg:SetColorTexture(0.25, 0.25, 0.27, 0.95)
	t.rgb = { 0.25, 0.25, 0.27 }
	t.text:SetText(L["TIMER"])
	t:SetScript("PostClick", function(btn, _, down)
		if down then return end
		Flash(btn)
		Callouts:AfterClick(btn)
		if not Util.InCombat() then menu:Hide() end
	end)
	t:Hide()
	menu.timer = t
	self.menu = menu
end

-- "[Farm] Horde caps in 0:42" for the base's capture countdown, or nil + why.
function Callouts:TimerPlan(rec)
	if not rec or rec.state ~= "contested" then return nil, nil, L["Not under attack"] end
	local left = ns.Objectives:SecondsLeft(rec)
	if not left then return nil, nil, L["Timer unknown (attack started before you arrived)"] end
	-- The attacker: from the icon, else the team that didn't hold it before. When
	-- neither is known (Alterac Valley icons often don't say), no team is named.
	local who = rec.faction
	if who ~= "Alliance" and who ~= "Horde" then
		who = rec.prevOwner == "Alliance" and "Horde" or rec.prevOwner == "Horde" and "Alliance" or nil
	end
	local name, time = ns.Objectives.CallName(rec), Util.FormatSeconds(math.ceil(left))
	local msg
	if ns.Core.mapConfig and ns.Core.mapConfig.shortTimer then
		-- Alterac Valley: towers burn, everyone knows what the time means.
		msg = string.format(L["[%s] in %s"], name, time)
	elseif who then
		msg = string.format(L["[%s] %s caps in %s"], name, ns.MapData.FactionName(who), time)
	else
		msg = string.format(L["[%s] capped in %s"], name, time)
	end
	if ns.Core.preview or not ns.MapData.InBattleground() then return msg, nil, NOT_SENT .. ": " .. msg end
	local channel = self:ResolveChannel()
	if not channel then return msg, nil, L["No battleground chat channel available"] end
	if self:CooldownLeft() > 0 then return msg, nil, string.format(L["Wait %.1fs (anti-spam)"], self:CooldownLeft()) end
	return msg, channel
end

-- Keeps the menu's TIMER button on the current second while the menu is open.
function Callouts:ArmMenuTimer()
	local menu = self.menu
	if not (menu and menu.timer and menu:IsShown() and menu.rec) or Util.InCombat() then return end
	local msg, channel, reason = self:TimerPlan(menu.rec)
	SetMacro(menu.timer, msg, channel, menu.rec, reason)
	-- The button shows what it will post: "POST TIMER 3:58".
	local left = ns.Objectives:SecondsLeft(menu.rec)
	menu.timer.text:SetText(left and string.format(L["POST TIMER %s"], Util.FormatSeconds(math.ceil(left))) or L["TIMER"])
end

function Callouts:CloseMenu()
	Util.AfterCombat("menu", function() if Callouts.menu then Callouts.menu:Hide() end end)
end

-- Lays out the menu's buttons for these calls (+ TIMER last). Returns its size.
-- Out of combat only. MapClicks uses the same layout without TIMER for combat.
function Callouts:LayoutMenu(order, withTimer)
	local db = ns.db.callouts
	local menu = self.menu
	local bh, gap, unit = math.max(16, db.height - 2), 2, 40
	for _, b in ipairs(menu.buttons) do b:Hide() end
	menu.timer:Hide()
	-- Same rows as the bar under the map (each battleground's own split), TIMER
	-- on a third row of its own. Every row's buttons share the full width.
	local cfg = self:MapCfg()
	local top, low = {}, {}
	for _, i in ipairs(order) do
		local b = menu.buttons[i]
		local list = ns.MapConfig.OnSecondRow(cfg, b.call) and low or top
		list[#list + 1] = b
	end
	if #top == 0 then top, low = low, {} end
	local third = withTimer and { menu.timer } or {}
	local widest = math.max(#top, #low, 3)
	local inner = widest * unit + (widest - 1) * gap
	local y = -16
	for _, row in ipairs({ top, low, third }) do
		local n = #row
		if n > 0 then
			local bw = (inner - (n - 1) * gap) / n
			for pos, b in ipairs(row) do
				if b ~= menu.timer then StyleButton(b, b.call) end
				b:SetSize(bw, bh)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", menu, "TOPLEFT", 3 + (pos - 1) * (bw + gap), y)
				b:Show()
			end
			y = y - bh - gap
		end
	end
	return 6 + inner, -y + 3 - gap
end

-- marker: the base marker frame (has .rec)
function Callouts:OpenDropdown(marker)
	local db = ns.db.callouts
	if not (db.enabled and db.dropdown and marker.rec) then return end
	if Util.InCombat() then
		-- With map clicks on, the secure snippet already opened it (MapClicks.lua).
		if ns.db.callouts.mapClicks == false then self:Flash(L["In combat: use the buttons under the map"], GREY) end
		return
	end
	local menu = self.menu
	if menu:IsShown() and menu.rec == marker.rec then menu:Hide() return end
	menu.rec = marker.rec
	menu.title:SetText(marker.rec.name)
	local order = self:OrderedCalls()
	if #order == 0 then return end
	local withTimer = marker.rec.state == "contested"
	local w, h = self:LayoutMenu(order, withTimer)
	for _, i in ipairs(order) do
		local b = menu.buttons[i]
		local msg, channel, rec, reason = self:Plan(b.call, marker.rec)
		SetMacro(b, msg, channel, rec, reason)
	end
	if withTimer then
		local msg, channel, reason = self:TimerPlan(marker.rec)
		SetMacro(menu.timer, msg, channel, marker.rec, reason)
	end
	menu:SetSize(w, h)
	-- This layout may have TIMER in it: lay out the combat version again later.
	if ns.MapClicks then ns.MapClicks.menuKey = nil end
	-- Under the marker, by screen position.
	local s = marker:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local x, y = marker:GetCenter()
	menu:SetScale(1)
	menu:ClearAllPoints()
	if x and y then
		menu:SetPoint("TOP", UIParent, "BOTTOMLEFT", x * s, (y - marker:GetHeight() / 2) * s - 4)
	else
		menu:SetPoint("CENTER")
	end
	menu:SetClampedToScreen(true)
	menu:Show()
	self.menuUntil = GetTime() + 4 -- closes itself if the mouse never goes to it
	self:ArmMenuTimer()
end

-- Status line --------------------------------------------------------------------------

local STATES = { sent = L["sent"], delivered = L["delivered"], ["no echo"] = L["no echo"] }

function Callouts:StatusText()
	local parts = {}
	-- In combat the buttons keep the base they had when combat started.
	if Util.InCombat() and ns.db.callouts.enabled then
		local armed, now = self.armedRec, ns.BaseDetector:Shown() or ns.BaseDetector:AreaFallback()
		if armed ~= now then
			parts[#parts + 1] = "|cffffd100" .. string.format(L["buttons call %s until combat ends"], armed and armed.name or L["nothing"]) .. "|r"
		end
	end
	local last = ns.db.lastCallout
	if ns.db.callouts.showLast and last and self.lastAt then
		local ago = math.floor(GetTime() - self.lastAt)
		if ago <= ns.db.callouts.lastSeconds then
			parts[#parts + 1] = "|cff999999" .. string.format(L["last: %s, %ds ago (%s)"], last.text, ago, STATES[last.state] or "?") .. "|r"
		end
	end
	if #parts > 0 then return table.concat(parts, "  ") end
end

-- Key bindings (Bindings.xml): Options > Keybindings > CallMap.
BINDING_HEADER_BGQUICKCALL = "CallMap"
for _, call in ipairs(ns.Config.CALLS) do
	_G["BINDING_NAME_BGQUICKCALL_" .. call.id:upper()] = string.format(L["Callout: %s"], ns.Config.SayDefault(call))
end
-- Only reached when the key was bound during combat, before BindKeys could
-- turn it into a secure click. Nothing is sent from here.
function CallMap_Callout(id)
	Callouts:Flash(L["New key binding: works once you are out of combat"], YELLOW)
	Callouts:BindKeys()
end
