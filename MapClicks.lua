-- CallMap: clicking the map works in combat.
--
-- The problem: a call goes out through a secure macro button, and an addon may
-- only change such a button out of combat. So the base menu (left-click a base)
-- could not open in combat, and Warsong Gulch had no EFC calls at all.
--
-- The trick (from BattlegroundMapForever 6.1.8, MIT): a small secure snippet
-- that runs AT THE CLICK. Blizzard allows such snippets in combat; they may
-- read the mouse position and their own attributes, and write a macro text into
-- a secure button just before it runs. Everything the snippet needs (where each
-- base sits on screen, its call name, the call texts) is written out of combat,
-- several times a second.
--
--   * Bases (Arathi Basin, Alterac Valley, Darkspear Islands): a secure button
--     lies on every base marker. In combat its click fills the base menu's
--     buttons with "/i [Farm] 2 INC" etc. and opens the menu under the base.
--     Out of combat the normal menu opens (with TIMER and cooldown).
--   * Warsong Gulch: a secure layer over the map. Click where the enemy flag
--     carrier is: the map's third you clicked (Our base / Mid / Enemy base)
--     goes into "/i [Enemy base] EFC" and is sent.
--
-- Because the snippet's positions are fixed during combat, the map can't be
-- panned, zoomed, moved or resized in combat while this is on (MapClicks:Frozen).
local _, ns = ...
local L = ns.L
local Util = ns.Util

local MapClicks = {}
ns.MapClicks = MapClicks

local MARK = "\001" -- stands for the base name while a call text is prepared
local SLASH = { INSTANCE_CHAT = "/i ", RAID = "/raid ", PARTY = "/p " }

-- Restricted snippets -----------------------------------------------------------------

-- Base marker, left-click in combat: fill and open the base menu.
local PRE_BASE = [[
	if button ~= "LeftButton" or not PlayerInCombat() then return end
	local name = self:GetAttribute("bgqc-base")
	if not name or name == "" then return end
	CLICKS = (CLICKS or 0) + 1
	HEADER:SetAttribute("bgqc-clicks", CLICKS)
	if MENU:IsShown() and MENU:GetAttribute("bgqc-base") == name then
		MENU:Hide()
		return
	end
	MENU:SetAttribute("bgqc-base", name)
	for i = 1, NBUTTONS do
		local b = MB[i]
		local left = b:GetAttribute("bgqc-left")
		if left then
			b:SetAttribute("type", "macro")
			b:SetAttribute("macrotext", left .. name .. (b:GetAttribute("bgqc-right") or ""))
		else
			b:SetAttribute("type", nil)
			b:SetAttribute("macrotext", nil)
		end
	end
	if TIMER then TIMER:Hide() end
	local w, h = MENU:GetAttribute("bgqc-w"), MENU:GetAttribute("bgqc-h")
	if w and h then
		MENU:SetWidth(w)
		MENU:SetHeight(h)
	end
	MENU:ClearAllPoints()
	MENU:SetPoint("TOP", self, "BOTTOM", 0, -4)
	MENU:Show()
	MENU:RegisterAutoHide(5)
]]

-- A menu button was clicked: close the menu (in combat too).
local PRE_MENU = [[ return nil, "close" ]]
local POST_MENU = [[ if PlayerInCombat() then MENU:Hide() end ]]

-- Warsong Gulch layer: which third of the map was clicked -> that call.
local PRE_EFC = [[
	if button ~= "LeftButton" or self:GetAttribute("bgqc-dragged") then return false end
	local _, fromBottom = self:GetMousePosition()
	if not fromBottom then return false end
	local y = 1 - fromBottom
	local msg
	if y < (self:GetAttribute("bgqc-y1") or 0) then
		msg = self:GetAttribute("bgqc-msg1")
	elseif y >= (self:GetAttribute("bgqc-y2") or 1) then
		msg = self:GetAttribute("bgqc-msg3")
	else
		msg = self:GetAttribute("bgqc-msg2")
	end
	if not msg then return false end
	self:SetAttribute("type", "macro")
	self:SetAttribute("macrotext", msg)
]]

-- Setup ---------------------------------------------------------------------------------

function MapClicks:Init()
	local Callouts = ns.Callouts
	local menu = Callouts.menu
	if not (menu and SecureHandlerWrapScript and SecureHandlerExecute and SecureHandlerSetFrameRef) then return end
	local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
	self.header = header
	SecureHandlerSetFrameRef(header, "menu", menu)
	local n = #menu.buttons
	for i, b in ipairs(menu.buttons) do
		SecureHandlerSetFrameRef(header, "mb" .. i, b)
		SecureHandlerWrapScript(b, "OnClick", header, PRE_MENU, POST_MENU)
	end
	if menu.timer then
		SecureHandlerSetFrameRef(header, "timer", menu.timer)
		SecureHandlerWrapScript(menu.timer, "OnClick", header, PRE_MENU, POST_MENU)
	end
	SecureHandlerExecute(header, ([[
		HEADER = self
		MENU = self:GetFrameRef("menu")
		TIMER = self:GetFrameRef("timer")
		NBUTTONS = %d
		MB = newtable()
		for i = 1, NBUTTONS do MB[i] = self:GetFrameRef("mb" .. i) end
	]]):format(n))

	-- Secure buttons over the base markers live on their own frame (never
	-- anchored to the map, which may then still close in combat).
	local holder = CreateFrame("Frame", "CallMapMapHits", UIParent)
	holder:SetAllPoints(UIParent)
	holder:Hide()
	self.holder = holder
	self.hits = {}

	-- Warsong Gulch: one layer over the map.
	local layer = CreateFrame("Button", "CallMapEFCLayer", UIParent, "SecureActionButtonTemplate")
	layer:SetAttribute("useOnKeyDown", false)
	layer:RegisterForClicks("LeftButtonUp")
	layer:Hide()
	SecureHandlerWrapScript(layer, "OnClick", header, PRE_EFC)
	-- Drag still pans the map out of combat; a drag is no click.
	layer:SetScript("OnMouseDown", function(btn, button)
		if button ~= "LeftButton" or Util.InCombat() then return end
		btn.downAt = { GetCursorPosition() }
		btn:SetAttribute("bgqc-dragged", nil)
		local vp = ns.MapFrame.viewport
		local f = vp and vp:GetScript("OnMouseDown")
		if f then f(vp, button) end
	end)
	layer:SetScript("OnMouseUp", function(btn)
		local vp = ns.MapFrame.viewport
		local f = vp and vp:GetScript("OnMouseUp")
		if f then f(vp) end
	end)
	layer:SetScript("OnUpdate", function(btn)
		local d = btn.downAt
		if not d or Util.InCombat() then return end
		if not IsMouseButtonDown("LeftButton") then return end
		local x, y = GetCursorPosition()
		if math.abs(x - d[1]) + math.abs(y - d[2]) > 6 then
			btn.downAt = nil
			btn:SetAttribute("bgqc-dragged", true)
		end
	end)
	layer:SetScript("PostClick", function(btn) MapClicks:AfterEFC(btn) end)
	layer:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(L["Click where the enemy flag carrier is"])
		for i = 1, 3 do
			local m = btn.msgs and btn.msgs[i]
			if m then GameTooltip:AddLine(m, 1, 1, 1) end
		end
		GameTooltip:AddLine(L["Works in combat. Drag to pan out of combat."], 0.7, 0.7, 0.7, true)
		if btn.reason then GameTooltip:AddLine(btn.reason, 1, 0.5, 0.4, true) end
		GameTooltip:Show()
	end)
	layer:SetScript("OnLeave", GameTooltip_Hide)
	layer:EnableMouseWheel(false)
	self.layer = layer

	-- Combat starts while the window is being dragged or resized: stop there.
	local ev = CreateFrame("Frame")
	Util.SafeRegister(ev, "PLAYER_REGEN_DISABLED")
	ev:SetScript("OnEvent", function()
		local f = ns.MapFrame.frame
		if not f then return end
		ns.MapFrame.dragging = nil
		ns.MapFrame:StopMove()
		if f:IsMovable() then
			f:StopMovingOrSizing()
			if f:GetLeft() then ns.MapFrame:SavePosition() end
		end
	end)
end

-- Is the map's view fixed right now? (In combat, while click areas are set.)
function MapClicks:Frozen()
	if not Util.InCombat() then return false end
	return (self.holder and self.holder:IsShown()) or (self.layer and self.layer:IsShown()) or false
end

function MapClicks:FrozenNotice()
	if ns.Callouts and ns.Callouts.Flash then
		ns.Callouts:Flash(L["Map view is fixed in combat (so map clicks hit the right place)"], { 0.75, 0.75, 0.75 })
	end
end

-- Call texts ----------------------------------------------------------------------------

local function Clean(name)
	return (tostring(name or ""):gsub("[|\r\n;%[%]]", ""))
end

-- Splits a prepared message at the base name: "/i [" .. name .. "] 2 INC".
local function Pieces(call, channel)
	local msg = ns.Callouts:Format(MARK, call)
	local a, b = msg:find(MARK, 1, true)
	if not a then return SLASH[channel] .. msg, "" end
	return SLASH[channel] .. msg:sub(1, a - 1), msg:sub(b + 1)
end

-- The channel calls go to now, or nil + why not.
local function Channel()
	if ns.Core.preview or not ns.MapData.InBattleground() then return nil, ns.Callouts.NOT_SENT end
	local ch = ns.Callouts:ResolveChannel()
	if not ch then return nil, L["No battleground chat channel available"] end
	return ch
end

-- Base menu, prepared for combat --------------------------------------------------------

-- Out of combat, while the menu is closed: lay the menu out as it will open in
-- combat (no TIMER) and give each button its call text around the base name.
function MapClicks:PrepareMenu()
	local Callouts = ns.Callouts
	local menu = Callouts.menu
	if not menu or menu:IsShown() or Util.InCombat() then return end
	local channel, why = Channel()
	local order = Callouts:OrderedCalls()
	local key = table.concat(order, ",") .. "|" .. tostring(channel) .. "|" .. tostring(ns.db.callouts.format)
		.. "|" .. tostring(ns.db.callouts.height) .. "|" .. tostring(ns.MapData.PlayerFaction())
	for _, i in ipairs(order) do key = key .. "|" .. tostring(ns.Callouts.SayOf(ns.Callouts.CALLS[i])) end
	if key == self.menuKey then return end
	self.menuKey = key
	local w, h = Callouts:LayoutMenu(order, false)
	menu:SetAttribute("bgqc-w", w)
	menu:SetAttribute("bgqc-h", h)
	local used = {}
	for _, i in ipairs(order) do used[i] = true end
	for i, b in ipairs(menu.buttons) do
		local left, right
		if used[i] and channel then left, right = Pieces(b.call, channel) end
		b:SetAttribute("bgqc-left", left)
		b:SetAttribute("bgqc-right", right)
		b.combatReason = (used[i] and not channel) and why or nil
	end
end

-- After a base click (insecure, runs after the snippet). In combat: update the
-- menu's title and what each button will say, for feedback only.
function MapClicks:AfterBaseClick(hit, button)
	local Callouts = ns.Callouts
	local rec = hit.rec
	if button == "RightButton" then
		if rec and ns.BaseDetector then ns.BaseDetector:SetManual(rec) end
		return
	end
	if not Util.InCombat() then
		local m = self:MarkerFor(rec)
		if m then Callouts:OpenDropdown(m) end
		return
	end
	local clicks = self.header:GetAttribute("bgqc-clicks")
	if clicks == self.seenClicks then return end -- snippet didn't run (not in combat yet)
	self.seenClicks = clicks
	local menu = Callouts.menu
	if not menu:IsShown() then return end
	local name = menu:GetAttribute("bgqc-base")
	menu.rec = rec
	menu.title:SetText(rec and rec.name or name or "")
	local channel = Channel()
	for _, b in ipairs(menu.buttons) do
		local left = b:GetAttribute("bgqc-left")
		if left and name then
			local text = (left .. name .. (b:GetAttribute("bgqc-right") or "")):gsub("^/%S+%s", "")
			b.armed = { text = text, channel = channel, rec = rec }
			b.reason = nil
		else
			b.armed = nil
			b.reason = b.combatReason or L["Not available"]
		end
	end
	if menu.timer then menu.timer.armed = nil end
	-- The snippet changed the macros: make the next out-of-combat menu write them again.
	for _, b in ipairs(menu.buttons) do b.macro = false end
	self.menuKey = nil
end

-- Hit buttons over the markers -----------------------------------------------------------

function MapClicks:MarkerFor(rec)
	local O = ns.Objectives
	for i = 1, O.count or 0 do
		local m = O.markers[i]
		if m and m.rec == rec and m:IsShown() then return m end
	end
end

local function HitButton(self, i)
	local b = self.hits[i]
	if b then return b end
	b = CreateFrame("Button", nil, self.holder, "SecureActionButtonTemplate")
	b:SetAttribute("useOnKeyDown", false)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	SecureHandlerWrapScript(b, "OnClick", self.header, PRE_BASE)
	b:SetScript("PostClick", function(btn, button) MapClicks:AfterBaseClick(btn, button) end)
	-- Hover goes on to the marker below (its name, tooltip, raised level).
	b:SetScript("OnEnter", function(btn)
		local m = MapClicks:MarkerFor(btn.rec)
		local f = m and m:GetScript("OnEnter")
		if f then f(m) end
		if Util.InCombat() and GameTooltip:IsOwned(m) then
			GameTooltip:AddLine(L["Click: calls for this base (works in combat)"], 0.5, 0.8, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(btn)
		local m = MapClicks:MarkerFor(btn.rec)
		local f = m and m:GetScript("OnLeave")
		if f then f(m) else GameTooltip_Hide() end
	end)
	b:Hide()
	self.hits[i] = b
	return b
end

-- Out of combat, every frame: one hit button on each visible base marker.
function MapClicks:Sync()
	if not self.header or Util.InCombat() then return end
	local db = ns.db.callouts
	local MapFrame, O = ns.MapFrame, ns.Objectives
	local cfg = ns.Core.mapConfig
	local mapOK = MapFrame:IsShown() and MapFrame.mapW ~= nil and cfg ~= nil
	-- Warsong Gulch layer
	local wantLayer = mapOK and cfg.efcClicks and db.mapClicks ~= false
	self:SyncLayer(wantLayer)
	-- Base markers
	local wantHits = mapOK and not cfg.efcClicks and db.enabled and db.dropdown and db.mapClicks ~= false
	if not wantHits then
		if self.holder:IsShown() then self.holder:Hide() end
		return
	end
	self:PrepareMenu()
	local f, vp = MapFrame.frame, MapFrame.viewport
	local ui = UIParent:GetEffectiveScale()
	local vl, vb, vw, vh = vp:GetRect()
	local vs = vp:GetEffectiveScale() / ui
	local n = 0
	if vl then
		for i = 1, O.count or 0 do
			local m, rec = O.markers[i], O.order[i]
			local cx, cy = m:GetCenter()
			if m:IsShown() and rec and cx then
				local ms = m:GetEffectiveScale() / ui
				local sx, sy = cx * ms, cy * ms
				-- Only markers inside the visible part of the map.
				if sx >= vl * vs and sx <= (vl + vw) * vs and sy >= vb * vs and sy <= (vb + vh) * vs then
					n = n + 1
					local b = HitButton(self, n)
					local size = m:GetWidth() * ms
					local key = string.format("%.1f %.1f %.1f", sx, sy, size)
					if b.placed ~= key then
						b.placed = key
						b:ClearAllPoints()
						b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx, sy)
						b:SetSize(size, size)
					end
					local name = Clean(ns.Objectives.CallName(rec))
					if b:GetAttribute("bgqc-base") ~= name then b:SetAttribute("bgqc-base", name) end
					b.rec = rec
					if not b:IsShown() then b:Show() end
				end
			end
		end
	end
	for i = n + 1, #self.hits do
		if self.hits[i]:IsShown() then self.hits[i]:Hide() end
	end
	if self.holder:GetFrameStrata() ~= f:GetFrameStrata() then self.holder:SetFrameStrata(f:GetFrameStrata()) end
	local level = math.min(f:GetFrameLevel() + 40, 9000)
	if self.holder:GetFrameLevel() ~= level then self.holder:SetFrameLevel(level) end
	if not self.holder:IsShown() then self.holder:Show() end
end

-- Warsong Gulch layer --------------------------------------------------------------------

function MapClicks:SyncLayer(want)
	local layer = self.layer
	if not layer then return end
	if not want then
		if layer:IsShown() then layer:Hide() end
		return
	end
	local MapFrame, vp, f = ns.MapFrame, ns.MapFrame.viewport, ns.MapFrame.frame
	local cfg = ns.Core.mapConfig
	-- Over the viewport, by screen position.
	local ui = UIParent:GetEffectiveScale()
	local l, b, w, h = vp:GetRect()
	if not l then return end
	local s = vp:GetEffectiveScale() / ui
	local key = string.format("%.1f %.1f %.1f %.1f", l * s, b * s, w * s, h * s)
	if layer.placed ~= key then
		layer.placed = key
		layer:ClearAllPoints()
		layer:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, b * s)
		layer:SetSize(w * s, h * s)
	end
	-- Map y of the band edges -> layer y (0 top .. 1 bottom), through zoom/pan.
	local top, bottom = 0.27, 0.73
	for _, r in ipairs(cfg.regions or {}) do
		if r.yMax and not r.yMin then top = r.yMax elseif r.yMin and not r.yMax then bottom = r.yMin end
	end
	local _, y1 = MapFrame:NormToViewport(0, top)
	local _, y2 = MapFrame:NormToViewport(0, bottom)
	y1, y2 = y1 / h, y2 / h
	-- Names from your side: the top/bottom zone that is yours is "Our base".
	local zones = {}
	for _, z in ipairs(ns.Objectives.zones or {}) do zones[z.key] = z end
	local topZone, bottomZone, midZone
	for _, r in ipairs(cfg.regions or {}) do
		local z = zones[r.key]
		if r.yMax and not r.yMin then topZone = z elseif r.yMin and not r.yMax then bottomZone = z else midZone = z end
	end
	local efc
	for _, c in ipairs(ns.Config.CALLS) do if c.id == "efc" then efc = c end end
	local channel, why = Channel()
	local cooling = ns.Callouts:CooldownLeft() > 0 and not Util.InCombat()
	local msgs = {}
	for i, z in ipairs({ topZone, midZone, bottomZone }) do
		local name = z and Clean(ns.Objectives.CallName(z)) or nil
		msgs[i] = name and efc and ns.Callouts:Format(name, efc) or nil
	end
	layer.msgs = msgs
	layer.reason = (not channel and why) or (cooling and L["Wait (anti-spam)"]) or nil
	local send = channel and not cooling
	local function Set(k, v) if layer:GetAttribute(k) ~= v then layer:SetAttribute(k, v) end end
	Set("bgqc-y1", y1)
	Set("bgqc-y2", y2)
	for i = 1, 3 do Set("bgqc-msg" .. i, (send and msgs[i]) and (SLASH[channel] .. msgs[i]) or nil) end
	if layer:GetFrameStrata() ~= f:GetFrameStrata() then layer:SetFrameStrata(f:GetFrameStrata()) end
	local level = math.min(f:GetFrameLevel() + 40, 9000)
	if layer:GetFrameLevel() ~= level then layer:SetFrameLevel(level) end
	if not layer:IsShown() then layer:Show() end
end

-- After a click on the Warsong layer (insecure): feedback, cooldown, history.
function MapClicks:AfterEFC(layer)
	if layer:GetAttribute("bgqc-dragged") then return end
	local l, b, w, h = layer:GetRect()
	if not l then return end
	local _, cy = GetCursorPosition()
	cy = cy / layer:GetEffectiveScale()
	local y = 1 - (cy - b) / h
	local i = (y < (layer:GetAttribute("bgqc-y1") or 0)) and 1 or (y >= (layer:GetAttribute("bgqc-y2") or 1)) and 3 or 2
	local msg = layer:GetAttribute("bgqc-msg" .. i)
	if msg then
		layer.armed = { text = msg:gsub("^/%S+%s", ""), channel = ns.Callouts:ResolveChannel() }
		layer.reason = nil
	else
		layer.armed = nil
		layer.reason = layer.reason or (layer.msgs and layer.msgs[i] and (ns.Callouts.NOT_SENT .. ": " .. layer.msgs[i])) or L["Not available"]
	end
	ns.Callouts:AfterClick(layer)
end
