-- CallMap: objective (base) markers with ownership and capture timers.
--
-- Source: C_AreaPoiInfo.GetAreaPOIForMap / GetAreaPOIInfo. On this build both
-- are plain (non-secret) APIs and are what Blizzard's own AreaPOIDataProvider
-- uses for battleground bases. Ownership is read by MapData.ClassifyPOI and
-- shown in the approved colours: ours blue, theirs red, neutral grey,
-- contested = dashed ring in the attacker's colour plus a countdown.
-- Blizzard's own POI icon is drawn in the middle of each marker, so the
-- client's view of the base is always visible even if our reading is wrong.
local _, ns = ...
local Util, Config, MapData = ns.Util, ns.Config, ns.MapData

local Objectives = {}
ns.Objectives = Objectives

local POLL_INTERVAL = 1.0   -- re-read POIs even without AREA_POIS_UPDATED
local TIMER_INTERVAL = 0.1  -- countdown text and fill ring refresh
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- white circle
local DASHES = 32 -- segments of the capture ring; they fill clockwise from the top

local function TeamColor(faction)
	local mine = MapData.PlayerFaction()
	if not faction then return Config.COLORS.neutral end
	if mine and faction == mine then return Config.COLORS.ours end
	if mine then return Config.COLORS.theirs end
	-- Faction unknown: fall back to Alliance blue / Horde red.
	return faction == "Alliance" and Config.COLORS.ours or Config.COLORS.theirs
end

local function TeamWord(faction)
	local mine = MapData.PlayerFaction()
	if not faction then return "?" end
	if mine then return faction == mine and "Ours" or "Theirs" end
	return faction
end

function Objectives:Create(overlay)
	if self.overlay then return end
	self.overlay = overlay
	self.markers = {}
	self.state = {} -- [areaPoiID] = { state, faction, since, owner }
	self.known = {} -- bases seen on the map this match (by key)
	self.order = {}

	local driver = CreateFrame("Frame", nil, overlay)
	Util.SafeRegister(driver, "AREA_POIS_UPDATED")
	driver:SetScript("OnEvent", function() Objectives:Refresh() end)
	driver:SetScript("OnUpdate", function(_, elapsed) Objectives:OnUpdate(elapsed) end)
	self.driver = driver
	self.sincePoll, self.sinceTimer = 0, 0
end

local function CreateMarker(parent)
	local m = CreateFrame("Frame", nil, parent)
	m:EnableMouse(true)

	m.shadow = m:CreateTexture(nil, "BACKGROUND")
	m.shadow:SetTexture(DISC)
	m.shadow:SetVertexColor(0, 0, 0, 0.85)
	m.shadow:SetPoint("CENTER")

	m.disc = m:CreateTexture(nil, "BORDER")
	m.disc:SetTexture(DISC)
	m.disc:SetPoint("CENTER")

	m.icon = m:CreateTexture(nil, "ARTWORK")
	m.icon:SetPoint("CENTER")

	-- Dashed ring for contested bases, pulsing.
	m.ring = CreateFrame("Frame", nil, m)
	m.ring:SetAllPoints()
	m.dashes = {}
	for i = 1, DASHES do
		m.dashes[i] = m.ring:CreateTexture(nil, "OVERLAY")
		m.dashes[i]:SetColorTexture(1, 1, 1, 1)
	end
	local ag = m.ring:CreateAnimationGroup()
	ag:SetLooping("BOUNCE")
	local a = ag:CreateAnimation("Alpha")
	a:SetFromAlpha(1)
	a:SetToAlpha(0.35)
	a:SetDuration(0.6)
	m.pulse = ag

	-- Timers sit on their own child frame raised above the teammate dots
	-- (canvas + 9..11) and their names (canvas + 14), so a player standing on
	-- a base never hides its countdown. The overlay is canvas + 2.
	m.timerFrame = CreateFrame("Frame", nil, m)
	m.timerFrame:SetAllPoints()
	m.timerLevel = parent:GetFrameLevel() + 16
	m.timerFrame:SetFrameLevel(m.timerLevel)
	m.timer = m.timerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ns.Util.Text(m.timer, -1, true)
	m.timer:SetPoint("BOTTOM", m, "TOP", 0, 1)

	m.label = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	m.label:SetPoint("TOP", m, "BOTTOM", 0, -1)
	m.label:SetTextColor(0.95, 0.95, 0.95)
	ns.Util.Text(m.label, -1, true)

	-- Selected/detected base: a white ring.
	m.highlight = m:CreateTexture(nil, "BACKGROUND", nil, -1)
	m.highlight:SetTexture(DISC)
	m.highlight:SetVertexColor(1, 1, 1, 0.9)
	m.highlight:SetPoint("CENTER")
	m.highlight:Hide()

	-- Right-click: "I'm at this base" (manual fallback for base detection).
	m:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" and self.rec and ns.BaseDetector then ns.BaseDetector:SetManual(self.rec) end
		if button == "LeftButton" and ns.Callouts then ns.Callouts:OpenDropdown(self) end
	end)
	m:SetScript("OnEnter", function(self)
		Objectives.hovered = self
		-- Above its neighbours, so its name isn't covered by other markers.
		local lvl = not self.baseLevel and self:GetFrameLevel()
		if lvl then
			self.baseLevel = lvl
			self:SetFrameLevel(lvl + 20)
		end
		Objectives:DeclutterLabels()
		Objectives:ShowTooltip(self)
	end)
	m:SetScript("OnLeave", function(self)
		Objectives.hovered = nil
		if self.baseLevel then
			self:SetFrameLevel(self.baseLevel)
			self.baseLevel = nil
		end
		self.timerFrame:SetFrameLevel(self.timerLevel) -- keep the timer above players

		Objectives:DeclutterLabels()
		GameTooltip_Hide()
	end)
	return m
end

local function LayoutMarker(m, size)
	m:SetSize(size, size)
	m.shadow:SetSize(size + 2, size + 2)
	m.highlight:SetSize(size + 7, size + 7)
	m.disc:SetSize(size, size)
	m.icon:SetSize(size * 0.62, size * 0.62)
	-- Segments around a circle of radius size/2 + 3, from 12 o'clock clockwise.
	local radius = size / 2 + 3
	local dashLen = (2 * math.pi * radius) / DASHES * 0.7
	for i, d in ipairs(m.dashes) do
		local ang = math.pi / 2 - (i - 0.5) / DASHES * 2 * math.pi
		d:SetSize(dashLen, 2)
		d:ClearAllPoints()
		d:SetPoint("CENTER", m, "CENTER", math.cos(ang) * radius, math.sin(ang) * radius)
		d:SetRotation(ang + math.pi / 2)
	end
end

local function SetIcon(tex, info)
	local atlas = Util.Plain(info.atlasName)
	local idx = Util.Plain(info.textureIndex)
	if atlas then
		tex:SetAtlas(atlas)
		tex:SetTexCoord(0, 1, 0, 1)
	elseif idx and C_Minimap and C_Minimap.GetPOITextureCoords then
		tex:SetTexture("Interface\\Minimap\\POIIcons")
		local x1, x2, y1, y2 = C_Minimap.GetPOITextureCoords(idx)
		if x1 then tex:SetTexCoord(x1, x2, y1, y2) end
	else
		tex:SetTexture(nil)
	end
end

function Objectives:SetMap(mapID, cfg)
	self.mapID = mapID
	self.config = cfg
	-- Same map again in the same match (the map was briefly lost, e.g. on a
	-- zone change): keep what was seen, so running assaults keep their timers.
	local kept = self.kept
	self.kept = nil
	if kept and kept.mapID == mapID and mapID then
		self.state, self.known = kept.state, kept.known
	else
		self.state, self.known = {}, {}
	end
	self:BuildZones()
	self:Refresh()
end

-- Callout areas without a map icon (Warsong Gulch flag rooms and middle).
-- They take part in detection (by subzone) and in the area menu, not on the map.
function Objectives:BuildZones()
	self.zones = {}
	local cfg = self.mapID and self.config
	for _, z in ipairs(cfg and cfg.zones or {}) do
		self.zones[#self.zones + 1] = { key = z.key, name = z.name, zone = true, subzones = z.subzones,
			empty = z.empty, faction = z.faction, state = "zone" }
	end
	-- Darkspear: the flag's home. Placed only once the flag has been seen there
	-- (on this map, any match); until then it can still be picked by hand.
	local mid = cfg and cfg.flagMid
	if mid then
		local saved = ns.db.objectiveCoords[self.mapID]
		saved = saved and saved[mid.key]
		self.zones[#self.zones + 1] = { key = mid.key, name = mid.name, zone = true, flagHome = true, empty = mid.empty,
			state = "zone", x = saved and saved.x, y = saved and saved.y, learned = saved ~= nil }
	end
end

-- Until the flag has been seen at home, the mid spot is the centre of the four
-- bases: on Darkspear the flag sits between them (Skeide's match, 2026-12-15:
-- standing at the flag was not counted as Mid before anything was learned).
function Objectives:EstimateMid()
	for _, rec in ipairs(self.zones or {}) do
		if rec.flagHome and not rec.learned then
			local sx, sy, n = 0, 0, 0
			for i = 1, self.count or 0 do
				local o = self.order[i]
				if o and o.x then sx, sy, n = sx + o.x, sy + o.y, n + 1 end
			end
			if n >= 4 then rec.x, rec.y = sx / n, sy / n end
		end
	end
end

-- The neutral flag was seen resting at home (Flags:WatchHome): place and save the mid spot.
function Objectives:SetFlagHome(x, y)
	for _, rec in ipairs(self.zones or {}) do
		if rec.flagHome then
			if rec.learned and math.abs(rec.x - x) < 0.002 and math.abs(rec.y - y) < 0.002 then return end
			rec.x, rec.y, rec.learned = x, y, true
			if self.mapID then self:RememberCoords(self.mapID, rec) end
			return
		end
	end
end

-- Name used in calls and the title. Warsong Gulch bases are said from your side:
-- "Our base" / "Enemy base" (the area keeps its real name for detection).
function Objectives.CallName(rec)
	if not rec then return nil end
	if rec.zone and rec.faction then
		local mine = ns.MapData.PlayerFaction()
		if mine then return rec.faction == mine and "Our base" or "Enemy base" end
	end
	return rec.name
end

-- Every callable place: map objectives first, then areas.
function Objectives:AllRecs()
	local list = {}
	for i = 1, self.count or 0 do list[#list + 1] = self.order[i] end
	for _, z in ipairs(self.zones or {}) do list[#list + 1] = z end
	return list
end

-- Re-reads every POI for the map and updates markers.
function Objectives:Refresh()
	if not self.overlay then return end
	local mapID = self.mapID
	local ids = mapID and C_AreaPoiInfo.GetAreaPOIForMap(mapID) or {}
	local now = GetTime()
	local seen, n = {}, 0
	wipe(self.order)
	for _, id in ipairs(ids) do
		local info = C_AreaPoiInfo.GetAreaPOIInfo(mapID, id)
		local pos = info and info.position
		local x, y
		if pos then x, y = pos:GetXY() end
		x, y = Util.Plain(x), Util.Plain(y)
		if info and x and y then
			n = n + 1
			-- State is kept per base (its config key, e.g. from the game's POI ID),
			-- so a base keeps its history even if the game swaps the POI with its state.
			local skey = ns.MapConfig.KeyFor(self.config, info, id) or id
			seen[skey] = true
			local st, faction, how = MapData.ClassifyPOI(info, self.config)
			local rec = self.state[skey]
			local firstSight = false
			if not rec then
				-- The game may swap a base's POI for another one when it changes
				-- state. A base that just vanished at the same spot is this one.
				for k, old in pairs(self.state) do
					if old.missingSince and old.x and math.abs(old.x - x) < 0.02 and math.abs(old.y - y) < 0.02 then
						rec = old
						self.state[k] = nil
						break
					end
				end
				if rec then
					self.state[skey] = rec
				else
					rec = {}
					self.state[skey] = rec
					-- Only truly first when this base was never on the map before
					-- during this match.
					firstSight = not self.known[skey]
				end
			end
			rec.missingSince = nil
			self.known[skey] = true
			local rawFaction = faction -- as the icon says, before the correction below
			-- A base owned by X can only be assaulted by the other team.
			if st == "contested" and rec.state == "owned" and rec.faction and rec.faction == faction then
				faction = (faction == "Alliance") and "Horde" or "Alliance"
			elseif st == "contested" and rec.state == "contested" and rec.rawFaction == rawFaction then
				-- Same assault, same icon: keep the attacker worked out when it began
				-- (otherwise the correction above was undone on the next read and the
				-- countdown restarted).
				faction = rec.faction
			end
			-- A burnt tower's icon doesn't say who burnt it: the attacker before.
			if st == "destroyed" and not faction and (rec.state == "contested" or rec.state == "destroyed") then
				faction = rec.faction
			end
			if rec.state ~= st or rec.faction ~= faction then
				rec.since = now
				rec.captureTotal = nil
				rec.unknownStart = nil
				local saved = firstSight and st == "contested" and Objectives.SavedAssault(skey, rawFaction)
				if saved then
					-- Seen start before a /reload in this same match: carry on from it.
					rec.since = now - (Objectives.ServerNow() - saved.start)
					rec.prevOwner = saved.prevOwner
					faction = saved.faction
				elseif firstSight and st == "contested" then
					-- Already under attack when we first saw it (late join): when the
					-- assault began is unknown, so no countdown is made up.
					rec.unknownStart = true
				end
				-- Who held the base before an assault (inner colour of a contested marker).
				if saved then
					-- prevOwner restored above
				elseif st == "contested" then
					if rec.state == "owned" then
						rec.prevOwner = rec.faction
					elseif rec.state ~= "contested" then
						rec.prevOwner = nil
					end
				else
					rec.prevOwner = nil
				end
				Objectives.StoreAssault(skey, st, faction, rec, rawFaction)
			end
			rec.state, rec.faction, rec.how, rec.rawFaction = st, faction, how, rawFaction
			rec.textureIndex = Util.Plain(info.textureIndex)
			rec.name = Util.Plain(info.name) or "?"
			rec.description = Util.Plain(info.description)
			rec.x, rec.y = x, y
			rec.id = id
			rec.key = ns.MapConfig.KeyFor(self.config, info, id)
			self:RememberCoords(mapID, rec)

			local m = self.markers[n]
			if not m then
				m = CreateMarker(self.overlay)
				self.markers[n] = m
			end
			m.rec = rec
			SetIcon(m.icon, info)
			self.order[n] = rec
		end
	end
	-- A base missing from one read is kept a while: the game sometimes drops a
	-- POI for a moment while it swaps it for the next state.
	for k, rec in pairs(self.state) do
		if not seen[k] then
			rec.missingSince = rec.missingSince or now
			if now - rec.missingSince > 20 then self.state[k] = nil end
		end
	end
	for i = n + 1, #self.markers do self.markers[i]:Hide() end
	self.count = n
	self:EstimateMid()
	self:Restyle()
	self:Reposition()
	self:UpdateTimers()
	self:SetHighlight(self.highlighted)
end

function Objectives:Restyle()
	local size = math.floor(ns.db.objectives.size * (self.config and self.config.markerScale or 1) + 0.5)
	for i = 1, self.count or 0 do
		local m, rec = self.markers[i], self.order[i]
		LayoutMarker(m, size)
		local c
		local showOwner = ns.db.objectives.ownership
		local showContest = ns.db.objectives.contested and showOwner
		if not showOwner then
			c = Config.COLORS.neutral
			m.disc:SetVertexColor(c[1], c[2], c[3], 0.6)
		elseif rec.state == "owned" then
			c = TeamColor(rec.faction)
			m.disc:SetVertexColor(c[1], c[2], c[3], 0.9)
		elseif rec.state == "destroyed" then
			c = Config.COLORS.neutral
			m.disc:SetVertexColor(c[1] * 0.4, c[2] * 0.4, c[3] * 0.4, 0.8)
		elseif rec.state == "contested" then
			-- Inside: whoever held it before (grey if nobody). Ring: attacker.
			c = rec.prevOwner and TeamColor(rec.prevOwner) or Config.COLORS.neutral
			m.disc:SetVertexColor(c[1], c[2], c[3], 0.45)
		else
			c = Config.COLORS.neutral
			m.disc:SetVertexColor(c[1], c[2], c[3], 0.6)
		end
		if rec.state == "contested" and showContest then
			-- The ring fills in the attacker's colour as the capture runs (FillRing).
			m.ringColor = TeamColor(rec.faction)
			m.ring:Show()
			m.pulse:Stop()
			Objectives:FillRing(m, rec)
		else
			m.pulse:Stop()
			m.ring:Hide()
			m.timer:SetText("")
		end
		m.label:SetText(Objectives:LabelText(rec))
	end
	self:DeclutterLabels()
end

-- Shorter names where the map is crowded (Alterac Valley: cfg.shortLabels).
local SHORT = {
	{ "Graveyard", "GY" }, { "Dun Baldar ", "" }, { "Frostwolf Relief Hut", "Relief Hut" },
	{ "Stormpike Aid Station", "Aid Station" },
	{ "North ", "N. " }, { "South ", "S. " }, { "East ", "E. " }, { "West ", "W. " },
}
function Objectives:LabelText(rec)
	local name = rec.name or ""
	if self.config and self.config.shortLabels then
		for _, r in ipairs(SHORT) do name = name:gsub(r[1], r[2]) end
	end
	return name
end

-- Which labels to show. cfg.labels = "contested" (Alterac Valley): only bases
-- under attack and the one under the mouse; the rest are in the tooltip.
-- Then a label that would overlap one already shown is hidden (contested
-- bases first), so names never print on top of each other.
function Objectives:DeclutterLabels()
	local on = ns.db.objectives.labels
	local list = {}
	for i = 1, self.count or 0 do
		local m, rec = self.markers[i], self.order[i]
		-- Names only on the marker under the mouse (Skeide, 2026-12-04): the map
		-- stays clean, the colours and timers say the rest.
		local want = on and m:IsShown() and m == self.hovered
		m.label:SetShown(false)
		if want then list[#list + 1] = m end
	end
	table.sort(list, function(a, b)
		local ca, cb = a.rec.state == "contested" or a == self.hovered, b.rec.state == "contested" or b == self.hovered
		if ca ~= cb then return ca end
		return (a.order or 0) < (b.order or 0)
	end)
	local placed = {}
	for _, m in ipairs(list) do
		local cx, cy = m.vx, m.vy
		local w = (m.label.GetStringWidth and m.label:GetStringWidth()) or 60
		local h = (m.label.GetStringHeight and m.label:GetStringHeight()) or 10
		if type(w) ~= "number" or w <= 0 then w = 60 end
		if type(h) ~= "number" or h <= 0 then h = 10 end
		local top = (cy or 0) + (m:GetHeight() or 0) / 2 + 1
		local r = { (cx or 0) - w / 2, top, (cx or 0) + w / 2, top + h }
		local clash = false
		if cx then
			for _, p in ipairs(placed) do
				if r[1] < p[3] and p[1] < r[3] and r[2] < p[4] and p[2] < r[4] then clash = true break end
			end
		end
		if not clash or m == self.hovered then
			m.label:SetShown(true)
			placed[#placed + 1] = r
		end
	end
end

function Objectives:Reposition()
	if not self.overlay then return end
	local MapFrame = ns.MapFrame
	local hasMap = MapFrame.mapW ~= nil
	for i = 1, self.count or 0 do
		local m, rec = self.markers[i], self.order[i]
		if hasMap then
			local vx, vy = MapFrame:NormToViewport(rec.x, rec.y)
			m:ClearAllPoints()
			m:SetPoint("CENTER", self.overlay, "TOPLEFT", vx, -vy)
			m.vx, m.vy, m.order = vx, vy, i
			m:Show()
		else
			m:Hide()
		end
	end
	self:DeclutterLabels()
	self:DeclutterTimers()
	if ns.Flags then ns.Flags:Reposition() end
end

-- Assault starts survive a /reload ----------------------------------------------
-- Each assault you saw begin is written to saved variables with its start in
-- server time and a stamp of the match (server time when the match began,
-- from the battleground's run time). After a reload in the same match the
-- countdown continues from the real start; nothing is kept across matches.

function Objectives.ServerNow()
	local t = GetServerTime and Util.Plain(GetServerTime())
	return type(t) == "number" and t or (time and time()) or 0
end

-- How long this match has run, in seconds (C_PvP.GetActiveMatchDuration; the
-- older GetBattlefieldInstanceRunTime does not exist on Forever).
local function MatchSeconds()
	local get = C_PvP and C_PvP.GetActiveMatchDuration
	if not get then return nil end
	local ok, secs = pcall(get)
	secs = ok and Util.Plain(secs) or nil
	return (type(secs) == "number" and secs > 0) and secs or nil
end
Objectives.MatchSeconds = MatchSeconds

local function MatchStamp()
	local _, _, _, _, _, _, _, instanceID = GetInstanceInfo()
	instanceID = Util.Plain(instanceID)
	local run = MatchSeconds()
	if run then return { instance = instanceID, start = Objectives.ServerNow() - run } end
	-- No match clock: same battleground, and the saved assault is checked for age.
	return { instance = instanceID }
end

local function SameMatch(a, b)
	if not (a and b and a.instance == b.instance) then return false end
	if a.start and b.start then return math.abs(a.start - b.start) <= 5 end
	return true
end

function Objectives.StoreAssault(id, st, faction, rec, rawFaction)
	local stamp = MatchStamp()
	if not stamp then return end
	local db = ns.db.assaults
	if not (db and SameMatch(db.match, stamp)) then
		db = { match = stamp, list = {} }
		ns.db.assaults = db
	end
	if st == "contested" and not rec.unknownStart then
		db.list[id] = { start = Objectives.ServerNow() - (GetTime() - rec.since), faction = faction,
			raw = rawFaction, prevOwner = rec.prevOwner }
	else
		db.list[id] = nil
	end
end

-- rawFaction: the icon's own reading now, compared with the icon's reading then.
function Objectives.SavedAssault(id, rawFaction)
	local db = ns.db.assaults
	local a = db and db.list and db.list[id]
	if not (a and SameMatch(db.match, MatchStamp())) then return nil end
	-- Same attacker as then (an older save may not have the icon's reading).
	if rawFaction and a.raw and a.raw ~= rawFaction and a.faction ~= rawFaction then return nil end
	-- Older than a whole capture: that assault is over, this is a new one.
	local cap = Objectives:CaptureSeconds()
	if Objectives.ServerNow() - a.start > cap + 5 then return nil end
	return a
end

-- New match or left the battleground: nothing seen before carries over.
function Objectives:Forget()
	self.kept = nil
	self.state, self.known = {}, {}
end

-- /bgqc bases: what the addon knows about each base and its timer.
function Objectives:Debug()
	local now = GetTime()
	local stamp = MatchStamp()
	Util.Print(string.format("bases on map %s, match running %s", tostring(self.mapID),
		stamp and Util.FormatSeconds(Objectives.ServerNow() - stamp.start) or "?"))
	for k, rec in pairs(self.state or {}) do
		local left, src = self:SecondsLeft(rec)
		Util.Print(string.format("%s (poi %s): %s %s, for %s%s%s%s", tostring(k), tostring(rec.id), tostring(rec.state),
			tostring(rec.faction), rec.since and Util.FormatSeconds(now - rec.since) or "?",
			rec.unknownStart and ", start unknown (first seen contested)" or "",
			left and (", " .. Util.FormatSeconds(left) .. " left (" .. tostring(src) .. ")") or "",
			rec.missingSince and ", not on map now" or ""))
	end
end

-- Seconds left on a contested base, or nil.
function Objectives:SecondsLeft(rec)
	if rec.state ~= "contested" then return nil end
	if C_AreaPoiInfo.GetAreaPOISecondsLeft then
		local ok, left = pcall(C_AreaPoiInfo.GetAreaPOISecondsLeft, rec.id)
		left = ok and Util.Plain(left) or nil
		if left and left > 0 then return left, "client" end
	end
	if rec.unknownStart or not rec.since then return nil end
	return math.max(0, rec.since + self:CaptureSeconds() - GetTime()), "estimate"
end

-- Full capture time when the client gives none: the battleground's own value
-- (Arathi Basin 60 s, Alterac Valley 240 s), else the setting.
function Objectives:CaptureSeconds()
	local cfg = self.config
	return cfg and cfg.captureSeconds or ns.db.objectives.contestedSeconds or 60
end

-- Share of the capture done (0-1). The full time is the configured capture
-- time, or the longest time the client has reported for this assault.
function Objectives:CaptureProgress(rec)
	local left = self:SecondsLeft(rec)
	if not left then return nil end
	local total = math.max(self:CaptureSeconds(), rec.captureTotal or 0, left)
	rec.captureTotal = total
	return 1 - left / total, left
end

-- Lights the ring's segments up to the capture progress, the next one partly.
function Objectives:FillRing(m, rec)
	local p = self:CaptureProgress(rec)
	local c = m.ringColor or Config.COLORS.neutral
	if not p then
		-- Start unknown: the whole ring in the attacker's colour, dimmed, no fill.
		for _, d in ipairs(m.dashes) do d:SetVertexColor(c[1], c[2], c[3], 0.5) end
		return
	end
	local lit = p * DASHES
	for i, d in ipairs(m.dashes) do
		local f = Util.Clamp(lit - (i - 1), 0, 1)
		if f > 0 then
			d:SetVertexColor(c[1], c[2], c[3], 0.35 + 0.65 * f)
		else
			d:SetVertexColor(0.1, 0.1, 0.1, 0.55)
		end
	end
end

function Objectives:UpdateTimers()
	for i = 1, self.count or 0 do
		local m, rec = self.markers[i], self.order[i]
		local left = self:SecondsLeft(rec)
		if rec.state == "contested" and ns.db.objectives.contested and ns.db.objectives.ownership then
			m.timer:SetText(left and Util.FormatSeconds(left) or "")
			self:FillRing(m, rec)
		end
	end
	self:DeclutterTimers()
end

-- Timer texts never sit on another timer or another base: each tries above its
-- base, then below, right, left, and takes the first free spot (the least
-- crowded one if none is free). Soonest captures choose first.
local SPOTS = { "top", "bottom", "right", "left" }
function Objectives:DeclutterTimers()
	local list, obstacles = {}, {}
	for i = 1, self.count or 0 do
		local m = self.markers[i]
		if m:IsShown() and m.vx then
			local half = (m:GetHeight() or 0) / 2
			obstacles[#obstacles + 1] = { m.vx - half, m.vy - half, m.vx + half, m.vy + half, m = m }
			local t = m.timer:GetText()
			if t and t ~= "" then list[#list + 1] = m end
		end
	end
	table.sort(list, function(a, b)
		local la, lb = self:SecondsLeft(a.rec) or 1e9, self:SecondsLeft(b.rec) or 1e9
		if la ~= lb then return la < lb end
		return (a.order or 0) < (b.order or 0)
	end)
	local placed = {}
	local function Overlap(r, q)
		local w = math.min(r[3], q[3]) - math.max(r[1], q[1])
		local h = math.min(r[4], q[4]) - math.max(r[2], q[2])
		return (w > 0 and h > 0) and w * h or 0
	end
	for _, m in ipairs(list) do
		local w = m.timer:GetStringWidth() or 24
		local h = m.timer:GetStringHeight() or 10
		if type(w) ~= "number" or w <= 0 then w = 24 end
		if type(h) ~= "number" or h <= 0 then h = 10 end
		local half = (m:GetHeight() or 0) / 2
		local best, bestCost
		-- The spot it had first, so a timer doesn't hop as its digits change.
		local order = { m.timerSpot }
		for _, s in ipairs(SPOTS) do if s ~= m.timerSpot then order[#order + 1] = s end end
		for _, spot in ipairs(order) do
			local cx, cy -- centre of the text, viewport pixels, y down
			if spot == "top" then cx, cy = m.vx, m.vy - half - 1 - h / 2
			elseif spot == "bottom" then cx, cy = m.vx, m.vy + half + 1 + h / 2
			elseif spot == "right" then cx, cy = m.vx + half + 2 + w / 2, m.vy
			else cx, cy = m.vx - half - 2 - w / 2, m.vy end
			local r = { cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2 }
			local cost = 0
			for _, q in ipairs(placed) do cost = cost + Overlap(r, q) * 2 end
			for _, q in ipairs(obstacles) do if q.m ~= m then cost = cost + Overlap(r, q) end end
			if not bestCost or cost < bestCost then best, bestCost = { spot, r }, cost end
			if cost == 0 then break end
		end
		local spot = best[1]
		m.timerSpot = spot
		m.timer:ClearAllPoints()
		if spot == "top" then m.timer:SetPoint("BOTTOM", m, "TOP", 0, 1)
		elseif spot == "bottom" then m.timer:SetPoint("TOP", m, "BOTTOM", 0, -1)
		elseif spot == "right" then m.timer:SetPoint("LEFT", m, "RIGHT", 2, 0)
		else m.timer:SetPoint("RIGHT", m, "LEFT", -2, 0) end
		placed[#placed + 1] = best[2]
	end
end

function Objectives:OnUpdate(elapsed)
	if not self.mapID or not ns.MapFrame:IsShown() then return end
	self.sincePoll = self.sincePoll + elapsed
	self.sinceTimer = self.sinceTimer + elapsed
	if self.sincePoll >= POLL_INTERVAL then
		self.sincePoll = 0
		local ok, err = pcall(self.Refresh, self)
		if not ok then self.lastError = tostring(err) end
	end
	if self.sinceTimer >= TIMER_INTERVAL then
		self.sinceTimer = 0
		self:UpdateTimers()
	end
end

function Objectives:ShowTooltip(m)
	local rec = m.rec
	if not rec then return end
	GameTooltip:SetOwner(m, "ANCHOR_RIGHT")
	GameTooltip:SetText(rec.name)
	local line
	if rec.state == "owned" then
		line = "Held by " .. TeamWord(rec.faction)
	elseif rec.state == "contested" then
		local left, source = self:SecondsLeft(rec)
		line = "Contested by " .. TeamWord(rec.faction)
		if left then
			line = line .. " - " .. Util.FormatSeconds(left)
			if source == "estimate" then line = line .. " (estimated)" end
		else
			line = line .. " - started before you arrived, time unknown"
		end
	elseif rec.state == "neutral" then
		line = "Neutral"
	elseif rec.state == "destroyed" then
		line = "Destroyed" .. (rec.faction and (" by " .. TeamWord(rec.faction)) or "")
	else
		line = "Ownership not reported"
	end
	GameTooltip:AddLine(line, 1, 1, 1)
	if rec.description then GameTooltip:AddLine(rec.description, 0.7, 0.7, 0.7, true) end
	GameTooltip:AddLine("Left-click: call this base", 0.5, 0.8, 1)
	GameTooltip:AddLine("Right-click: I'm at this base", 0.5, 0.8, 1)
	GameTooltip:Show()
end

function Objectives:StatusText()
	if not self.mapID then return nil end
	if (self.count or 0) == 0 then
		if self.config and self.config.kind == "flags" then return nil end
		return MapData.InBattleground() and "|cff999999Objectives not reported yet|r" or nil
	end
	local unknown = 0
	for i = 1, self.count do
		if self.order[i].state == "unknown" then unknown = unknown + 1 end
	end
	if unknown > 0 then
		-- Short, so it fits under a narrow map; the tooltip of each grey marker says more.
		return "|cff999999" .. unknown .. " unknown|r"
	end
end

-- Saves the client-reported position per map, so it can be checked later (/bgqc bases).
function Objectives:RememberCoords(mapID, rec)
	local key = rec.key or rec.name
	if not key then return end
	local store = ns.db.objectiveCoords
	store[mapID] = store[mapID] or {}
	local e = store[mapID][key]
	if not e or e.x ~= rec.x or e.y ~= rec.y then
		store[mapID][key] = { x = rec.x, y = rec.y, name = rec.name }
	end
end

function Objectives:SetHighlight(rec)
	self.highlighted = rec
	for i = 1, self.count or 0 do
		local m = self.markers[i]
		m.highlight:SetShown(rec ~= nil and m.rec == rec)
	end
end

function Objectives:Clear()
	-- Kept for this match in case the same map comes back (Forget drops it).
	if self.mapID and self.state then
		self.kept = { mapID = self.mapID, state = self.state, known = self.known or {} }
	end
	self.state, self.known = {}, {}
	self.mapID = nil
	self.zones = {}
	for _, m in ipairs(self.markers or {}) do m:Hide() end
	self.count = 0
end
