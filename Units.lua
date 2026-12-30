-- CallMap: player and teammate markers.
--
-- WHERE POSITIONS COME FROM (nothing here ever invents a position):
--
-- 1) Engine layer (always used when available). A UnitPositionFrame, the same
--    frame type Blizzard's own battleground map uses on this build. The client
--    places and moves each marker itself; addon code only says which unit, which
--    texture, size and colour. Coordinates never pass through Lua, so this works
--    even when the client hides them from addons. Confirmed in game on Forever
--    1.60.1: the addon creates this frame ("engine" mode).
--    Two such frames are used: the main markers, and an optional class-coloured
--    ring drawn under class icons / portraits.
--
-- 2) Lua overlay (names always shown, portraits). These need a real screen
--    position in Lua, which only C_Map.GetPlayerMapPosition can give. Each unit
--    is probed; only units whose position comes back as a plain number get a
--    label or portrait. Units whose position is nil or secret simply get none
--    (their engine marker still shows). The probe result is shown in the status
--    line, in /cm probe, and saved for later checking.
--
-- 3) Lua fallback (only if the engine frame cannot be created): our own
--    textures from the same probed positions. Units without readable positions
--    are not drawn.
local _, ns = ...
local L = ns.L
local Util, Config = ns.Util, ns.Config

local Units = {}
ns.Units = Units

local PROBE_INTERVAL = 10   -- seconds between re-checks of position readability
local TOOLTIP_INTERVAL = 0.1
local RING_SCALE = 1.45     -- indicator ring size relative to the marker

-- Unit lists ----------------------------------------------------------------------

-- Unit tokens for the current group, player excluded where we can tell.
-- The preview's made-up teammates (Demo.lua), or nil.
local function DemoUnit(unit)
	local D = ns.Demo
	return D and D.On() and D.units[unit] or nil
end
local function DemoOn() return ns.Demo ~= nil and ns.Demo.On() end

function Units:IterateTeam()
	if DemoOn() then return ns.Demo.team end
	local list = {}
	local prefix, count
	if IsInRaid() then
		prefix, count = "raid", MAX_RAID_MEMBERS or 40
	elseif IsInGroup() then
		prefix, count = "party", MAX_PARTY_MEMBERS or 4
	else
		return list
	end
	for i = 1, count do
		local unit = prefix .. i
		local exists = UnitExists(unit)
		if not Util.IsSecret(exists) and exists then
			local isPlayer = UnitIsUnit(unit, "player")
			-- If the comparison is secret we keep the unit; worst case a
			-- teammate marker sits under our own arrow.
			if Util.IsSecret(isPlayer) or not isPlayer then
				list[#list + 1] = unit
			end
		end
	end
	return list
end

-- Readable class file name ("WARRIOR") or nil when unknown/secret.
local function ClassOf(unit)
	local d = DemoUnit(unit)
	if d then return d.class end
	local _, class = UnitClass(unit)
	return Util.Plain(class)
end

local function ClassRGB(class)
	local c = class and ((C_ClassColor and C_ClassColor.GetClassColor(class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
	if c and not Util.IsSecret(c.r) then return c.r, c.g, c.b end
end

-- "alive" | "dead" | "offline" (offline wins). Unknown/secret counts as alive.
local function StatusOf(unit)
	local d = DemoUnit(unit)
	if d then return d.status end
	local online = UnitIsConnected(unit)
	if not Util.IsSecret(online) and online == false then return "offline" end
	local dead = UnitIsDeadOrGhost(unit)
	if not Util.IsSecret(dead) and dead then return "dead" end
	return "alive"
end
Units.StatusOf = StatusOf

-- May be secret: only for a font string or tooltip.
local function NameOf(unit)
	local d = DemoUnit(unit)
	if d then return d.name end
	return UnitName(unit)
end

-- The client draws the markers, except the preview's: it doesn't know those units.
function Units:UsesEngine()
	return self.mode == "engine" and not DemoOn()
end

-- Applies the dead/offline look. Returns r, g, b, a or nil when hidden.
local function ApplyStatusLook(look, r, g, b)
	if look == "hide" then return nil end
	if look == "dim" then return r * 0.4, g * 0.4, b * 0.4, 1 end
	if look == "fade" then return r, g, b, 0.35 end
	if look == "grey" then return 0.5, 0.5, 0.5, 0.9 end
	return r, g, b, 1
end

local function StatusLook(status)
	local m = ns.db.markers
	return status == "dead" and m.dead or status == "offline" and m.offline or "normal"
end

-- Full appearance for one teammate, or nil when the unit should not be drawn.
function Units:Look(unit)
	local m = ns.db.markers
	local class = ClassOf(unit)
	if not class then self.classHidden = true end
	local cr, cg, cb = ClassRGB(class)
	local status = StatusOf(unit)
	local style = self.safeLook and "dot" or m.style
	local classColor = m.classColor and not self.safeLook

	local asset, r, g, b
	if (style == "classicon" or style == "portrait") and class then
		asset = "classicon-" .. class:lower()
		r, g, b = 1, 1, 1 -- keep the icon's own colours
	else
		asset = Config.MARKER_STYLES[m.shape] or Config.MARKER_STYLES.circle
		if classColor and cr then
			r, g, b = cr, cg, cb
		elseif m.classColor then
			r, g, b = unpack(Config.COLORS.fallback)
		else
			r, g, b = unpack(m.color)
		end
	end

	local a
	r, g, b, a = ApplyStatusLook(StatusLook(status), r, g, b)
	if not r then return nil end
	return { asset = asset, r = r, g = g, b = b, a = a, ringR = cr, ringG = cg, ringB = cb, class = class, status = status }
end

-- Your own marker: a class-colour dot like your teammates' (default), or the
-- yellow facing arrow. Returns look, size in pixels, showFacing.
function Units:PlayerLook()
	local m = ns.db.markers
	if m.playerStyle == "arrow" then
		local p = Config.COLORS.player
		return { asset = Config.PLAYER_ARROW, r = p[1], g = p[2], b = p[3], a = 1 }, m.playerSize, true
	end
	return self:Look("player"), m.size, false
end

-- Setup -------------------------------------------------------------------------

local function CreateUPF(parent, levelOffset)
	local ok, frame = pcall(CreateFrame, "UnitPositionFrame", nil, parent)
	if ok and frame and frame.AddUnit and frame.SetUiMapID then
		frame:SetAllPoints(parent)
		frame:SetFrameLevel(parent:GetFrameLevel() + levelOffset)
		return frame
	end
	return nil, ok and "UnitPositionFrame missing methods" or tostring(frame)
end

function Units:Create(canvas, overlay)
	if self.created then return end
	self.created = true
	self.canvas, self.overlay = canvas, overlay
	self.units, self.shown, self.signature, self.readable = {}, {}, {}, {}
	self.labels, self.portraits, self.pool, self.ringPool = {}, {}, {}, {}
	-- Markers we draw ourselves sit where the client's would: above the bases.
	self.luaLayer = CreateFrame("Frame", nil, canvas)
	self.luaLayer:SetAllPoints(canvas)
	self.luaLayer:SetFrameLevel(canvas:GetFrameLevel() + 10)

	local main, err = CreateUPF(canvas, 10)
	if main then
		self.mode = "engine"
		self.upf = main
		self.ring = CreateUPF(canvas, 9) -- optional; nil only means no indicator rings
		self.center = CreateUPF(canvas, 11) -- optional; your dot's gold centre, above every marker
	else
		self.mode = "lua"
		self.createError = err
	end

	local driver = CreateFrame("Frame", nil, canvas)
	driver:SetScript("OnUpdate", function(_, elapsed) Units:OnUpdate(elapsed) end)
	self.driver = driver
	self.sinceStatus, self.sinceTooltip, self.sinceOverlay, self.sinceProbe = 0, 0, 0, 0
end

function Units:EngineFrames()
	local list = {}
	if self.upf then list[#list + 1] = self.upf end
	if self.ring then list[#list + 1] = self.ring end
	if self.center then list[#list + 1] = self.center end
	return list
end

function Units:SetMap(mapID)
	self.mapID = mapID
	self.hiddenByMap = false
	wipe(self.readable)
	self.probe = nil
	if mapID then
		local okHide, hide = pcall(C_Map.GetMapDisplayInfo, mapID)
		self.hiddenByMap = okHide and Util.Plain(hide) == true
	end
	if self.mode == "engine" then
		for _, upf in ipairs(self:EngineFrames()) do
			if mapID then pcall(upf.SetUiMapID, upf, mapID) end
			upf:SetShown(mapID ~= nil and not self.hiddenByMap and not DemoOn())
		end
	end
	self.sinceProbe = PROBE_INTERVAL -- probe on the next frame
	self:RequestFull()
end

function Units:RequestFull()
	self.needsFull = true
end

function Units:OnCanvasScaleChanged(scale)
	self.scale = scale
	self:RequestFull() -- marker sizes are given in canvas units
end

-- Position probe ------------------------------------------------------------------

-- Reads one unit's map position. Returns x, y (plain numbers) or nil plus a reason.
function Units:ReadPosition(unit)
	if not self.mapID then return nil, "nomap" end
	if DemoOn() then
		if unit == "player" then return ns.Demo:PlayerPosition() end
		local d = DemoUnit(unit)
		if d then return d.x, d.y end
		return nil, "nil"
	end
	local ok, pos = pcall(C_Map.GetPlayerMapPosition, self.mapID, unit)
	if not ok then return nil, "error" end
	if pos == nil then return nil, "nil" end
	if Util.IsSecret(pos) then return nil, "secret" end
	local okXY, x, y = pcall(pos.GetXY, pos)
	if not okXY or Util.IsSecret(x) or Util.IsSecret(y) then return nil, "secret" end
	if type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) then return nil, "nil" end
	return x, y
end

-- Checks which units have readable positions. Runs every PROBE_INTERVAL seconds,
-- one call per unit, so at most 41 calls every 10 s.
function Units:Probe()
	local result = { readable = 0, secret = 0, missing = 0, total = 0, time = time and time() or 0 }
	wipe(self.readable)
	local function check(unit)
		local x, why = self:ReadPosition(unit)
		if x then self.readable[unit] = true end
		if unit == "player" then
			result.player = x and "readable" or why
		else
			result.total = result.total + 1
			if x then
				result.readable = result.readable + 1
			elseif why == "secret" then
				result.secret = result.secret + 1
			else
				result.missing = result.missing + 1
			end
		end
	end
	check("player")
	for _, unit in ipairs(self:IterateTeam()) do check(unit) end
	result.engine = self.mode == "engine"
	result.classReadable = not self.classHidden
	self.probe = result
	-- Kept in saved variables so a real match result can be read back afterwards.
	if ns.MapData.InBattleground() then
		local _, _, name = ns.MapData.GetInstance()
		result.zone = name
		ns.db.lastProbe = result
	end
end

-- Engine layer ----------------------------------------------------------------------

function Units:RebuildEngine()
	local upf, ring, m = self.upf, self.ring, ns.db.markers
	local s = self.scale or 1
	-- Crowded maps shrink teammates (Alterac Valley: cfg.teammateScale).
	local cfg = ns.MapConfig.Current()
	local mate, me = m.size * (cfg and cfg.teammateScale or 1) / s, m.playerSize / s
	local useRing = ring and m.indicator and m.style ~= "dot" and not self.safeLook
	self.classHidden = false

	upf:ClearUnits()
	if ring then ring:ClearUnits() end
	local team = self:IterateTeam()
	local shown = {}
	wipe(self.signature)
	local mapCfg = ns.db.map
	for _, unit in ipairs(mapCfg.showTeammates and team or {}) do
		local look = self:Look(unit)
		self.signature[unit] = look and (look.status .. (look.class or "?")) or "hidden"
		if look then
			upf:AddUnit(unit, look.asset, mate, mate, look.r, look.g, look.b, look.a, 7, false)
			if useRing and look.ringR then
				ring:AddUnit(unit, Config.INDICATOR_RING, mate * RING_SCALE, mate * RING_SCALE,
					look.ringR, look.ringG, look.ringB, look.a, 6, false)
			end
			shown[#shown + 1] = unit
		end
	end
	-- Player last and on a higher sublevel so it sits on top.
	if mapCfg.showPlayer then
		local look, size, facing = self:PlayerLook()
		if look then
			upf:AddUnit("player", look.asset, size / s, size / s, look.r, look.g, look.b, look.a, 8, facing)
		end
	end
	upf:FinalizeUnits()
	-- Gold centre on your own dot. Separate and protected: if the client refuses
	-- the texture, only the centre is missing.
	local center = self.center
	if center then
		pcall(center.ClearUnits, center)
		local look, size, facing = self:PlayerLook()
		if mapCfg.showPlayer and look and not facing and ns.db.markers.playerCenter then
			local c = size * Config.PLAYER_CENTER_SCALE / s
			pcall(center.AddUnit, center, "player", Config.PLAYER_CENTER, c, c, 1, 1, 1, look.a or 1, 8, false)
		end
		pcall(center.FinalizeUnits, center)
	end
	if ring then ring:FinalizeUnits() end
	self.units, self.shown = team, shown
end

-- Cheap periodic check (2-3 calls per teammate): rebuild only when someone's
-- dead/offline/class state changed. Positions are not touched here.
function Units:CheckStatusChanges()
	for _, unit in ipairs(self.units) do
		local status = StatusOf(unit)
		local sig = StatusLook(status) == "hide" and "hidden" or (status .. (ClassOf(unit) or "?"))
		if self.signature[unit] ~= sig then
			self:RequestFull()
			return
		end
	end
end

-- Lua overlay: names always shown, portraits ------------------------------------------

local function GetLabel(self, i)
	local fs = self.labels[i]
	if not fs then
		fs = self.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		ns.Util.Text(fs, -1, true)
		self.labels[i] = fs
	end
	return fs
end

local function GetPortrait(self, i)
	local t = self.portraits[i]
	if not t then
		t = self.overlay:CreateTexture(nil, "ARTWORK")
		self.portraits[i] = t
	end
	return t
end

function Units:OverlayWanted()
	local m = ns.db.markers
	return m.names == "always" or m.style == "portrait"
end

function Units:UpdateOverlay()
	local m = ns.db.markers
	local wantNames = m.names == "always"
	local wantPortraits = m.style == "portrait" and not self.safeLook
	local nl, np = 0, 0
	local MapFrame = ns.MapFrame
	if self.mapID and MapFrame.mapW and (wantNames or wantPortraits) then
		for _, unit in ipairs(self.shown or {}) do
			if self.readable[unit] then
				local x, y = self:ReadPosition(unit)
				if x then
					local vx, vy = MapFrame:NormToViewport(x, y)
					local alive = StatusOf(unit) == "alive"
					if wantPortraits then
						np = np + 1
						local t = GetPortrait(self, np)
						if t.unit ~= unit then
							pcall(SetPortraitTexture, t, DemoUnit(unit) and "player" or unit) -- round portrait
							t.unit = unit
						end
						t:SetSize(m.size + 6, m.size + 6)
						t:ClearAllPoints()
						t:SetPoint("CENTER", self.overlay, "TOPLEFT", vx, -vy)
						t:SetDesaturated(not alive)
						t:SetAlpha(alive and 1 or 0.6)
						t:Show()
					end
					if wantNames then
						nl = nl + 1
						local fs = GetLabel(self, nl)
						pcall(fs.SetText, fs, (NameOf(unit))) -- may be secret; a font string can still show it
						local r, g, b = ClassRGB(ClassOf(unit))
						fs:SetTextColor(r or 1, g or 1, b or 1)
						fs:SetAlpha(alive and 1 or 0.6)
						fs:ClearAllPoints()
						fs:SetPoint("BOTTOM", self.overlay, "TOPLEFT", vx, -vy + m.size / 2 + 2)
						fs:Show()
					end
				else
					self.readable[unit] = nil -- stopped being readable; the next probe re-checks
				end
			end
		end
	end
	for i = nl + 1, #self.labels do self.labels[i]:Hide() end
	for i = np + 1, #self.portraits do
		self.portraits[i]:Hide()
		self.portraits[i].unit = nil
	end
end

-- Lua fallback (no engine frame, and the preview) ----------------------------------------------------------

function Units:UpdateFallback()
	local s, m = self.scale or 1, ns.db.markers
	local W, H = self.canvas:GetSize()
	local n, rings = 0, 0
	local useRing = m.indicator and m.style ~= "dot" and not self.safeLook
	local team = self:IterateTeam()
	local shown = {}
	local centerShown = false
	local function place(unit, isPlayer)
		local x, y = self:ReadPosition(unit)
		if not x then return end
		local look, playerSize, facing
		if isPlayer then look, playerSize, facing = self:PlayerLook() else look = self:Look(unit) end
		if not look then return end
		if not isPlayer then
			shown[#shown + 1] = unit
			self.readable[unit] = true
		end
		n = n + 1
		local t = self.pool[n]
		if not t then
			t = self.luaLayer:CreateTexture(nil, "OVERLAY")
			self.pool[n] = t
		end
		t:SetDrawLayer("OVERLAY", isPlayer and 6 or 1) -- you on top
		local cfg = ns.MapConfig.Current()
		local size = (isPlayer and playerSize or m.size * (cfg and cfg.teammateScale or 1)) / s
		t:SetAtlas(look.asset)
		t:SetSize(size, size)
		t:SetVertexColor(look.r, look.g, look.b, look.a)
		t:SetRotation(facing and (Util.Plain(GetPlayerFacing and GetPlayerFacing()) or 0) or 0)
		t:ClearAllPoints()
		t:SetPoint("CENTER", self.canvas, "TOPLEFT", x * W, -y * H)
		t:Show()
		if useRing and not isPlayer and look.ringR then
			rings = rings + 1
			local r = self.ringPool[rings]
			if not r then
				r = self.luaLayer:CreateTexture(nil, "ARTWORK")
				self.ringPool[rings] = r
			end
			r:SetAtlas(Config.INDICATOR_RING)
			r:SetSize(size * RING_SCALE, size * RING_SCALE)
			r:SetVertexColor(look.ringR, look.ringG, look.ringB, look.a)
			r:ClearAllPoints()
			r:SetPoint("CENTER", t, "CENTER")
			r:Show()
		end
		if isPlayer and not facing and m.playerCenter then
			local c = self.centerTex
			if not c then
				c = self.luaLayer:CreateTexture(nil, "OVERLAY", nil, 7)
				self.centerTex = c
			end
			local cs = size * Config.PLAYER_CENTER_SCALE
			c:SetAtlas(Config.PLAYER_CENTER)
			c:SetSize(cs, cs)
			c:SetVertexColor(1, 1, 1, look.a or 1)
			c:ClearAllPoints()
			c:SetPoint("CENTER", t, "CENTER")
			c:Show()
			centerShown = true
		end
	end
	if ns.db.map.showTeammates then
		for _, unit in ipairs(team) do place(unit, false) end
	end
	if ns.db.map.showPlayer then place("player", true) end
	for i = n + 1, #self.pool do self.pool[i]:Hide() end
	for i = rings + 1, #self.ringPool do self.ringPool[i]:Hide() end
	if self.centerTex and not centerShown then self.centerTex:Hide() end
	self.units, self.shown = team, shown
end

-- Driver -----------------------------------------------------------------------------

function Units:OnUpdate(elapsed)
	if not self.mapID then return end
	local m = ns.db.markers
	self.sinceStatus = self.sinceStatus + elapsed
	self.sinceTooltip = self.sinceTooltip + elapsed
	self.sinceOverlay = self.sinceOverlay + elapsed
	self.sinceProbe = self.sinceProbe + elapsed

	if self.sinceProbe >= PROBE_INTERVAL then
		self.sinceProbe = 0
		local ok, err = pcall(self.Probe, self)
		if not ok then self.lastError = tostring(err) end
	end

	if self:UsesEngine() then
		if self.needsFull then
			self.needsFull = false
			local ok, err = pcall(self.RebuildEngine, self)
			if not ok then self:OnEngineError(err) end
			self.sinceStatus = 0
		elseif self.sinceStatus >= m.statusInterval then
			self.sinceStatus = 0
			pcall(self.CheckStatusChanges, self)
		end
	elseif self.sinceOverlay >= m.overlayInterval or self.needsFull then
		-- Fallback: reads positions itself at the overlay rate.
		self.needsFull = false
		local ok, err = pcall(self.UpdateFallback, self)
		if not ok then self.lastError = tostring(err) end
	end

	if self.sinceTooltip >= TOOLTIP_INTERVAL and (self.upf or DemoOn()) then
		self.sinceTooltip = 0
		self:UpdateTooltip()
	end

	-- Names/portraits only cost anything when switched on and some position is readable.
	if self:OverlayWanted() and next(self.readable) then
		if self.sinceOverlay >= m.overlayInterval then
			self.sinceOverlay = 0
			local ok, err = pcall(self.UpdateOverlay, self)
			if not ok then self.lastError = tostring(err) end
		end
		self.overlayVisible = true
	elseif self.overlayVisible ~= false then
		self.sinceOverlay = 0
		self:UpdateOverlay() -- hides everything
		self.overlayVisible = false
	end
end

-- Re-anchors the overlay right away after a pan or zoom.
function Units:Reposition()
	if self:OverlayWanted() and next(self.readable) then pcall(self.UpdateOverlay, self) end
end

-- First failure: assume class colours/icons were refused and retry with plain dots
-- (settings are not changed). Second failure: switch to the Lua fallback.
function Units:OnEngineError(err)
	self.lastError = tostring(err)
	if not self.safeLook then
		self.safeLook = true
		self:RequestFull()
	else
		self.engineFailed = true
		for _, upf in ipairs(self:EngineFrames()) do upf:Hide() end
		self.mode = "lua"
		self:RequestFull()
	end
end

-- Settings changed: try the user's look again.
function Units:SettingsChanged()
	if self.mode == "engine" then self.safeLook = nil end
	self.overlayVisible = nil
	self:RequestFull()
end

-- The preview's teammates under the mouse (the client does this for real ones).
function Units:DemoMouseOver()
	local list = {}
	local MapFrame = ns.MapFrame
	local cx, cy = MapFrame:CursorInViewport()
	local reach = ns.db.markers.size / 2 + 1
	for _, unit in ipairs(self.shown or {}) do
		local vx, vy = MapFrame:NormToViewport(self:ReadPosition(unit))
		if math.abs(vx - cx) <= reach and math.abs(vy - cy) <= reach then list[#list + 1] = unit end
	end
	return list
end

function Units:UpdateTooltip()
	local upf, vp = self.upf, ns.MapFrame.viewport
	local demo = DemoOn()
	local function release()
		if self.tooltipOwned and GameTooltip:GetOwner() == vp then GameTooltip:Hide() end
		self.tooltipOwned = false
	end
	if ns.db.markers.names == "hidden" or not ((demo or (upf and upf:IsVisible())) and vp:IsMouseOver()) then
		release()
		return
	end
	local ok = pcall(function()
		local units = demo and self:DemoMouseOver() or { upf:GetMouseOverUnits() }
		local shown = 0
		for _, unit in ipairs(units) do
			if unit ~= "player" then
				if shown == 0 then GameTooltip:SetOwner(vp, "ANCHOR_CURSOR_RIGHT") end
				local r, g, b = ClassRGB(ClassOf(unit))
				local status = StatusOf(unit)
				GameTooltip:AddLine(NameOf(unit), r or 1, g or 1, b or 1) -- name may be secret; the tooltip can display it
				if status ~= "alive" then
					GameTooltip:AddLine(status == "dead" and (DEAD or "Dead") or L["Offline"], 0.6, 0.6, 0.6)
				end
				shown = shown + 1
			end
		end
		if shown > 0 then
			GameTooltip:Show()
			self.tooltipOwned = true
		else
			release()
		end
	end)
	if not ok then release() end
end

-- One line for the status bar.
function Units:StatusText()
	if not self.mapID then return nil end
	local count = #(self.units or {})
	local m = ns.db.markers
	local parts = {}
	if DemoOn() then
		-- The demo can show names and portraits a real match may not: say so when
		-- the last match's check found every position hidden.
		local last = ns.db.lastProbe
		if self:OverlayWanted() and last and (last.total or 0) > 0 and last.readable == 0 then
			return "|cffffd100" .. (m.style == "portrait" and L["Portraits were hidden by the game last match"]
				or L["Names were hidden by the game last match"]) .. "|r"
		end
		return string.format(L["%d demo teammates"], count)
	end
	if self.mode == "engine" then
		if self.hiddenByMap then
			return "|cffe2553d" .. L["The client hides group markers on this map"] .. "|r"
		end
		parts[1] = count == 1 and L["1 teammate"] or string.format(L["%d teammates"], count)
		if self.classHidden and (m.classColor or m.style ~= "dot" or m.indicator) then
			parts[#parts + 1] = "|cff999999" .. L["class hidden by client"] .. "|r"
		end
		if self.safeLook then parts[#parts + 1] = "|cffe2553d" .. L["plain dots (client refused styled markers)"] .. "|r" end
	else
		local located = #(self.shown or {})
		if located == 0 and not self.readable.player then
			return "|cffe2553d" .. L["Positions unavailable in this battleground"] .. "|r"
		end
		parts[1] = string.format(L["%d of %d teammates located"], located, count)
	end
	if self:OverlayWanted() and self.probe and self.probe.total > 0 then
		local portraits = m.style == "portrait"
		if self.probe.readable == 0 then
			parts[#parts + 1] = "|cff999999" .. (portraits and L["portraits off: client hides positions"]
				or L["names off: client hides positions"]) .. "|r"
		elseif self.probe.readable < self.probe.total then
			parts[#parts + 1] = "|cff999999" .. string.format(portraits and L["portraits for %d/%d"] or L["names for %d/%d"],
				self.probe.readable, self.probe.total) .. "|r"
		end
	end
	return table.concat(parts, "  ")
end

function Units:Clear()
	self.units, self.shown = {}, {}
	wipe(self.readable)
	for _, upf in ipairs(self:EngineFrames()) do
		pcall(upf.ClearUnits, upf)
		pcall(upf.FinalizeUnits, upf)
	end
	for _, t in ipairs(self.pool) do t:Hide() end
	for _, t in ipairs(self.ringPool) do t:Hide() end
	if self.centerTex then self.centerTex:Hide() end
	self.mapID = nil
	self:UpdateOverlay()
end
