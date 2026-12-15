-- CallMap: which base is the player at?
--
-- Sources, best first. Only real client data is used; with none, the answer is
-- "unknown" and manual selection takes over.
--   1. Position: C_Map.GetPlayerMapPosition for the player, compared with the
--      objective positions the client reports (C_AreaPoiInfo). Distances are in
--      yards via C_Map.GetMapWorldSize. Used only if the position is a plain number.
--   2. Subzone: GetSubZoneText() is the client's own area name ("Stables", ...),
--      set by the game's area triggers. Matched against the objective names the
--      client reports (same language), plus aliases learned from manual picks.
--   3. Manual: right-click a base on the map or /bgqc base <name>. A manual pick
--      wins until /bgqc base auto, a right-click on the same base, leaving, or
--      until detection sees you arrive at or leave a base (you moved on).
--
-- Anti-flicker: a new base must stay the candidate for `enterDelay` seconds; the
-- current base is kept while the player is within radius x `exitFactor`, and is
-- only replaced by a closer base when that base is `switchMargin` yards closer.
-- Leaving to "no base" needs `leaveDelay` seconds.
local _, ns = ...
local Util, MapConfig = ns.Util, ns.MapConfig

local Detector = {}
ns.BaseDetector = Detector

local TICK = 0.25
local NONE = {} -- pending candidate meaning "at no base" (distinct from "nothing pending")

function Detector:Init()
	self.current, self.source = nil, nil   -- objective rec and "position"|"subzone"
	self.pending, self.pendingSince = nil, 0
	self.manual = nil
	local f = CreateFrame("Frame")
	local acc = 0
	f:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		if acc >= TICK then
			acc = 0
			local ok, err = pcall(self.Update, self)
			if not ok then self.lastError = tostring(err) end
		end
	end)
	self.frame = f
end

function Detector:Reset()
	self.current, self.source, self.pending, self.manual = nil, nil, nil, nil
	self.last = nil
	ns.Objectives:SetHighlight(nil)
end

-- Map objectives plus areas without an icon (Warsong Gulch).
local function Objectives()
	return ns.Objectives:AllRecs()
end

-- Yards per normalized map unit, or nil when the client gives no world size.
local function WorldSize(mapID)
	local ok, w, h = pcall(C_Map.GetMapWorldSize, mapID)
	w, h = ok and Util.Plain(w), ok and Util.Plain(h)
	if w and h and w > 0 and h > 0 then return w, h end
end

-- Candidate from coordinates. Returns rec, distanceYards, {all distances} or nil.
function Detector:FromPosition(cfg, mapID)
	local x, y = ns.Units:ReadPosition("player")
	if not x then
		self.distances = nil
		return nil
	end
	local w, h = WorldSize(mapID)
	local scaleX, scaleY = w or 1000, h or 1000 -- without world size, 1 unit = 1000 "yards" (marked in /bgqc bases)
	self.yardsKnown = w ~= nil
	local best, bestD
	local dist = {}
	for _, rec in ipairs(Objectives()) do
		if not rec.x then break end -- areas (no coordinates) come after all map objectives
		local dx, dy = (x - rec.x) * scaleX, (y - rec.y) * scaleY
		local d = math.sqrt(dx * dx + dy * dy)
		dist[rec] = d
		if not bestD or d < bestD then best, bestD = rec, d end
	end
	self.playerX, self.playerY, self.distances = x, y, dist
	-- Hysteresis on distance: keep the current base while inside its exit radius,
	-- unless another base is clearly closer.
	local det = ns.db.detection
	local cur = self.current
	if cur and dist[cur] then
		local r = MapConfig.Radius(cfg, cur.key) * det.exitFactor
		if dist[cur] <= r and not (best ~= cur and bestD + det.switchMargin < dist[cur]) then
			return cur, dist[cur]
		end
	end
	if best and bestD <= MapConfig.Radius(cfg, best.key) then return best, bestD end
	return false -- position known, not at any base
end

-- Candidate from the subzone name.
function Detector:FromSubzone()
	local text = Util.Plain(GetSubZoneText())
	self.subzone = text
	local list = Objectives()
	if type(text) ~= "string" then return nil end
	-- The battleground's own name (what the minimap shows on unnamed ground) is
	-- the same as no subzone: Darkspear's middle says "Darkspear Islands".
	local zoneName = Util.Plain(GetRealZoneText())
	if text ~= "" and type(zoneName) == "string" and text:lower() == zoneName:lower() then text = "" end
	if text == "" then
		-- Blank subzone: only meaningful where the config says so (Warsong Gulch middle).
		-- Elsewhere the ground between bases often has no name: not at a base. (It
		-- used to mean "no data", which kept the last base until the next one.)
		for _, rec in ipairs(list) do
			if rec.empty then return rec end
		end
		-- Learned by picking a callout area by hand on blank ground (Darkspear Mid).
		local cfg = MapConfig.Current()
		local blank = cfg and ns.db.detection.aliases["blank:" .. cfg.id]
		if blank then
			for _, rec in ipairs(list) do
				if rec.zone and rec.key == blank then return rec end
			end
		end
		return false
	end
	local lower = text:lower()
	local alias = ns.db.detection.aliases[lower]
	for _, rec in ipairs(list) do
		if (rec.name and rec.name:lower() == lower) or (alias and rec.key == alias) then return rec end
		for _, sz in ipairs(rec.subzones or {}) do
			if sz:lower() == lower then return rec end
		end
	end
	return false -- a named area, but not a base
end

function Detector:Update()
	local det = ns.db.detection
	local mapID = ns.MapFrame.mapID
	if not (det.enabled and mapID and ns.Core.inBG) then
		self.available = nil
		return
	end
	local cfg = MapConfig.Current()

	local candidate, source = self:FromPosition(cfg, mapID), "position"
	if candidate == nil then
		candidate, source = self:FromSubzone(), "subzone"
	elseif candidate == false and cfg and cfg.zones then
		-- Away from every map objective: areas (WSG) are recognised by subzone.
		local z = self:FromSubzone()
		if z then candidate, source = z, "subzone" end
	end
	if candidate == nil then
		-- No usable source this tick: keep what we have, report unknown.
		self.available = false
		self:Apply()
		return
	end
	self.available = source
	candidate = candidate or nil -- false -> nil ("no base")
	if candidate and source == "subzone" and not candidate.x and self.playerX then
		self:LearnArea(cfg, candidate, self.playerX, self.playerY)
	end

	local now = GetTime()
	local wanted = candidate or NONE
	if candidate == self.current then
		self.pending = nil
	elseif wanted ~= self.pending then
		self.pending, self.pendingSince = wanted, now
	else
		local delay = candidate and det.enterDelay or det.leaveDelay
		if now - self.pendingSince >= delay then
			self.current, self.source, self.pending = candidate, source, nil
		end
	end
	-- A hand pick lasts until detection itself moves on (arrives at or leaves a
	-- base), so walking to the next base no longer keeps the old pick.
	if self.manual and self.current ~= self.manualFrom then self.manual = nil end
	self:Apply()
end

-- Areas without an icon (Warsong Gulch) have no coordinates from the game.
-- While you stand in one (known from its subzone name), your own map position
-- is stored as a sample, so later a flag or teammate position can be placed in
-- an area. Only real positions you have been at; nothing is guessed.
local SAMPLE_GAP, SAMPLE_MAX, SAMPLE_REACH = 0.015, 80, 0.06

function Detector:LearnArea(cfg, rec, x, y)
	if not (cfg and rec.key) then return end
	local all = ns.db.zoneSamples
	all[cfg.id] = all[cfg.id] or {}
	local list = all[cfg.id][rec.key] or {}
	all[cfg.id][rec.key] = list
	for _, p in ipairs(list) do
		if math.abs(p[1] - x) < SAMPLE_GAP and math.abs(p[2] - y) < SAMPLE_GAP then return end
	end
	if #list >= SAMPLE_MAX then table.remove(list, 1) end
	list[#list + 1] = { x, y }
end

-- Which base/area a map point (0-1) is in, or nil. Map objectives by distance
-- (as for you), areas by the nearest learned sample.
function Detector:PlaceAt(x, y, cfg, mapID)
	if not (x and y) then return nil end
	local w, h = WorldSize(mapID)
	local sx, sy = w or 1000, h or 1000
	local best, bestD
	for _, rec in ipairs(Objectives()) do
		if rec.x then
			local dx, dy = (x - rec.x) * sx, (y - rec.y) * sy
			local d = math.sqrt(dx * dx + dy * dy)
			if d <= MapConfig.Radius(cfg, rec.key) * 1.5 and (not bestD or d < bestD) then best, bestD = rec, d end
		end
	end
	if best then return best, "objective" end
	local byKey = {}
	for _, rec in ipairs(Objectives()) do byKey[rec.key] = rec end
	local samples = cfg and ns.db.zoneSamples[cfg.id]
	bestD = nil
	for key, list in pairs(samples or {}) do
		for _, p in ipairs(list) do
			local d = math.sqrt((x - p[1]) ^ 2 + (y - p[2]) ^ 2)
			if byKey[key] and d <= SAMPLE_REACH and (not bestD or d < bestD) then best, bestD = byKey[key], d end
		end
	end
	if best then return best, "learned" end
	-- Not learned here yet: the config's rough map areas.
	for _, r in ipairs(cfg and cfg.regions or {}) do
		if (not r.yMin or y >= r.yMin) and (not r.yMax or y < r.yMax)
			and (not r.xMin or x >= r.xMin) and (not r.xMax or x < r.xMax) and byKey[r.key] then
			return byKey[r.key], "map area"
		end
	end
	return nil
end

-- No base detected: the game's own name for where you stand ("Icewing Pass",
-- "Field of Strife"), so a call still says where. nil when the game gives none
-- or only the battleground's name.
function Detector:AreaFallback()
	local sub = Util.Plain(GetSubZoneText())
	if type(sub) ~= "string" or sub == "" then return nil end
	local zone = Util.Plain(GetRealZoneText())
	if zone and sub == zone then return nil end
	local fb = self.fallback
	if not (fb and fb.name == sub) then
		fb = { name = sub, key = "subzone:" .. sub:lower(), subzoneOnly = true }
		self.fallback = fb
	end
	return fb
end

-- The base to show: manual pick first, then the detected one.
function Detector:Shown()
	if self.manual then return self.manual, "manual" end
	return self.current, self.current and self.source or nil
end

function Detector:Apply()
	local rec, source = self:Shown()
	ns.Objectives:SetHighlight(rec)
	local text
	if rec then
		text = ns.Objectives.CallName(rec)
	elseif ns.MapFrame.mapID and ns.Core.inBG and (self.available == false or #ns.Objectives:AllRecs() > 0) then
		text = "|cff999999where? click to pick|r"
	end
	ns.MapFrame:SetBaseText(text)
	self.last = rec
end

-- Manual selection --------------------------------------------------------------------

function Detector:SetManual(rec)
	if rec and self.manual == rec then rec = nil end -- clicking the same base again clears it
	self.manual, self.manualFrom = rec, self.current
	-- Learn the subzone name as an alias when the client's area name didn't match.
	if rec and self.subzone and rec.key and self:FromSubzone() ~= rec then
		if self.subzone ~= "" then
			ns.db.detection.aliases[self.subzone:lower()] = rec.key
		elseif rec.zone then
			-- Blank ground counts only for callout areas (Darkspear Mid), and only
			-- in this battleground: between bases a blank name means "no base".
			local cfg = MapConfig.Current()
			if cfg then ns.db.detection.aliases["blank:" .. cfg.id] = rec.key end
		end
	end
	self:Apply()
end

function Detector:SetManualByName(word)
	if not word or word == "auto" then
		self.manual = nil
		self:Apply()
		return true
	end
	word = word:lower()
	for _, rec in ipairs(Objectives()) do
		if (rec.key and rec.key:find(word, 1, true)) or (rec.name and rec.name:lower():find(word, 1, true)) then
			self.manual, self.manualFrom = rec, self.current
			self:Apply()
			return true
		end
	end
	return false
end

-- Pick from a list: title-bar click. Uses the game's menu system when present.
function Detector:OpenMenu(owner)
	local list = Objectives()
	if #list == 0 then return end
	if MenuUtil and MenuUtil.CreateContextMenu then
		MenuUtil.CreateContextMenu(owner, function(_, root)
			root:CreateTitle("Where are you?")
			root:CreateButton("Automatic", function() Detector:SetManualByName("auto") end)
			for _, rec in ipairs(list) do
				local call = ns.Objectives.CallName(rec)
				local label = call .. (call ~= rec.name and (" (" .. rec.name .. ")") or "") .. ((Detector.manual == rec) and " (picked)" or "")
				root:CreateButton(label, function() Detector:SetManual(rec) end)
			end
		end)
		return
	end
	-- No menu system: each click moves to the next entry.
	local idx = 0
	for i, rec in ipairs(list) do if rec == self.manual then idx = i end end
	local nextRec = list[idx + 1]
	if nextRec then self:SetManual(nextRec) else self:SetManualByName("auto") end
end

-- /bgqc bases --------------------------------------------------------------------------

function Detector:Report()
	local P = Util.Print
	local mapID = ns.MapFrame.mapID
	local cfg = MapConfig.Current()
	P("map", tostring(mapID), "config", cfg and cfg.id or "none")
	local w, h
	if mapID then w, h = WorldSize(mapID) end
	P("map world size (yards):", w and string.format("%.0f x %.0f", w, h) or "not given by client")
	local x, yOrWhy = ns.Units:ReadPosition("player")
	P("your position:", x and string.format("%.4f, %.4f", x, yOrWhy) or ("unavailable (" .. tostring(yOrWhy) .. ")"))
	P("subzone:", tostring(Util.Plain(GetSubZoneText())))
	self:FromPosition(cfg, mapID)
	for _, rec in ipairs(Objectives()) do
		if rec.x then
			local d = self.distances and self.distances[rec]
			local name = rec.name .. (rec.flagHome and (rec.learned and " (where the flag rests)" or " (estimate: centre of the bases)") or "")
			P(string.format("  %s [%s] at %.4f, %.4f%s, radius %d", name, tostring(rec.key), rec.x, rec.y,
				d and string.format(", %.0f %s away", d, self.yardsKnown and "yd" or "units") or "", MapConfig.Radius(cfg, rec.key)))
		else
			P(string.format("  %s [%s] area, by subzone: %s", rec.name, tostring(rec.key),
				table.concat(rec.subzones or {}, ", ") .. (rec.empty and " or blank" or "")))
		end
	end
	if self.lastError then P("last detection error:", self.lastError) end
	local rec, source = self:Shown()
	P("at:", rec and (rec.name .. " via " .. source) or "none", "| source available:", tostring(self.available))
end
