-- CallMap: Warsong Gulch flags.
--
-- Positions: GetNumBattlefieldFlagPositions() and
-- C_PvP.GetBattlefieldFlagPosition(index, uiMapID) -> x, y, textureFileID.
-- Blizzard's own battlefield map draws flags from these same calls on this build
-- (Blizzard_SharedMapDataProviders\BattlefieldFlagDataProvider.lua). We draw the
-- client's own flag texture at the client's own position, nothing else. When the
-- client returns no position (flag at base and not shown, or restricted), no
-- marker is drawn.
--
-- Carriers: from the battleground announcements (BGChat.lua). Shown in a line at
-- the top of the map: "Our flag: EFC Name 0:42 | Their flag: FC Name".
local _, ns = ...
local Util, Config, MapData = ns.Util, ns.Config, ns.MapData

local Flags = {}
ns.Flags = Flags

local TICK = 0.2

function Flags:Create(overlay, stripParent)
	self.overlay = overlay
	self.markers = {}
	self:ResetState()
	local strip = stripParent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	strip:SetPoint("TOPLEFT", ns.MapFrame.viewport, "TOPLEFT", 5, -3)
	strip:SetPoint("TOPRIGHT", ns.MapFrame.viewport, "TOPRIGHT", -5, -3)
	strip:SetJustifyH("LEFT")
	strip:SetWordWrap(true)
	ns.Util.Text(strip, 0, true)
	self.strip = strip
	self.stripParent = stripParent
	-- Dark band behind the flag lines so they read over the map picture. It sits
	-- just above the map art and below every marker, so flags and teammates in
	-- the flag room at the top stay visible.
	local vp = ns.MapFrame.viewport
	local bandFrame = CreateFrame("Frame", nil, vp)
	bandFrame:SetAllPoints()
	bandFrame:SetFrameLevel(overlay:GetFrameLevel() - 1)
	local band = bandFrame:CreateTexture(nil, "BACKGROUND")
	band:SetColorTexture(0, 0, 0, 0.55)
	band:SetPoint("TOPLEFT", ns.MapFrame.viewport, "TOPLEFT", 0, 0)
	band:SetPoint("TOPRIGHT", ns.MapFrame.viewport, "TOPRIGHT", 0, 0)
	band:SetHeight(1)
	band:Hide()
	self.band = band
	local driver = CreateFrame("Frame", nil, overlay)
	local acc = 0
	driver:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		if acc < TICK then return end
		acc = 0
		local ok, err = pcall(Flags.Update, Flags)
		if not ok then Flags.lastError = tostring(err) end
	end)
	self.driver = driver
end

function Flags:ResetState()
	self.state = {
		Alliance = { status = "unknown" },
		Horde = { status = "unknown" },
	}
	self.captures = { Alliance = 0, Horde = 0 }
	self.neutral = { status = "unknown" } -- Darkspear Islands: one flag in the middle
	self.home = { carried = false } -- WatchHome
end

function Flags:SetMap(mapID, cfg)
	self.mapID = mapID
	self.active = cfg ~= nil and cfg.flags == true
	self.neutralMode = cfg ~= nil and cfg.neutralFlag == true
	self.respawnSeconds = cfg and cfg.flagRespawn or nil
	self.respawnWindow = cfg and cfg.flagRespawnWindow or 0
	self:ResetState()
	self:Update()
end

function Flags:Clear()
	self.mapID, self.active = nil, false
	self:ResetState()
	for _, m in ipairs(self.markers or {}) do m:Hide() end
	if self.strip then self.strip:SetText("") end
	if self.cols then self:ShowColumns(nil) end
	if self.band then self.band:Hide() end
end

-- Chat ---------------------------------------------------------------------------------

local function Cap(word)
	word = word and word:lower()
	if word == "alliance" then return "Alliance" end
	if word == "horde" then return "Horde" end
end

-- One neutral flag (Darkspear Islands). The wording is not published, so this
-- accepts the usual phrasings and the team comes from the announcement's colour
-- (Alliance/Horde system message). Unrecognised lines change nothing.
function Flags:OnNeutralMessage(text, faction)
	local l = text:lower()
	if not l:find("flag", 1, true) then return false end
	local now = GetTime()
	local who = text:match("picked up by ([^!%.]+)") or text:match("taken by ([^!%.]+)")
	if who then
		self.neutral = { status = "carried", carrier = who, team = faction, since = now }
		return true
	end
	if l:find("dropped", 1, true) then
		self.neutral = { status = "dropped", team = nil, since = now }
		return true
	end
	if l:find("captured", 1, true) or l:find("delivered", 1, true) then
		-- Scored: a new flag appears in the middle after the respawn time.
		self.neutral = { status = "respawn", since = now }
		return true
	end
	if l:find("returned", 1, true) or l:find("reset", 1, true) or l:find("respawn", 1, true) then
		self.neutral = { status = "middle", since = now }
		return true
	end
	return false
end

-- Returns true when the line was a flag announcement.
function Flags:OnMessage(text, faction, cfg)
	if cfg and cfg.neutralFlag then return self:OnNeutralMessage(text, faction) end
	local now = GetTime()
	local flag, who = text:match("[Tt]he (%a+) [Ff]lag was picked up by ([^!]+)")
	if Cap(flag) then
		self.state[Cap(flag)] = { status = "carried", carrier = who, since = now }
		return true
	end
	flag, who = text:match("[Tt]he (%a+) [Ff]lag was dropped by ([^!]+)")
	if Cap(flag) then
		self.state[Cap(flag)] = { status = "dropped", carrier = nil, by = who, since = now }
		return true
	end
	flag, who = text:match("[Tt]he (%a+) [Ff]lag was returned to its base by ([^!]+)")
	if Cap(flag) then
		self.state[Cap(flag)] = { status = "base", since = now }
		return true
	end
	who, flag = text:match("([^!]-) captured the (%a+) [Ff]lag")
	if Cap(flag) then
		local f = Cap(flag)
		local scorer = f == "Alliance" and "Horde" or "Alliance"
		self.captures[scorer] = self.captures[scorer] + 1
		self.state.Alliance = { status = "respawn", since = now }
		self.state.Horde = { status = "respawn", since = now }
		return true
	end
	if text:lower():find("flags are now placed", 1, true) then
		self.state.Alliance = { status = "base", since = now }
		self.state.Horde = { status = "base", since = now }
		return true
	end
	return false
end

-- Drawing ------------------------------------------------------------------------------

local function Marker(self, i)
	local m = self.markers[i]
	if m then return m end
	m = CreateFrame("Frame", nil, self.overlay)
	m:SetFrameLevel(self.overlay:GetFrameLevel() + 5)
	m.tex = m:CreateTexture(nil, "OVERLAY")
	m.tex:SetAllPoints()
	m:EnableMouse(true)
	m:SetScript("OnEnter", function(frame)
		GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
		GameTooltip:SetText("Flag")
		GameTooltip:AddLine("Position and icon as reported by the game", 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	m:SetScript("OnLeave", GameTooltip_Hide)
	self.markers[i] = m
	return m
end

function Flags:ReadPositions()
	local list = {}
	if not (self.mapID and GetNumBattlefieldFlagPositions and C_PvP and C_PvP.GetBattlefieldFlagPosition) then
		return list
	end
	local ok, n = pcall(GetNumBattlefieldFlagPositions)
	n = ok and Util.Plain(n) or 0
	for i = 1, n do
		local ok2, x, y, tex = pcall(C_PvP.GetBattlefieldFlagPosition, i, self.mapID)
		x, y, tex = Util.Plain(x), Util.Plain(y), Util.Plain(tex)
		if ok2 and x and y and (x ~= 0 or y ~= 0) then
			list[#list + 1] = { x = x, y = y, tex = tex }
		end
	end
	self.lastCount = n
	return list
end

function Flags:Update()
	if not self.overlay then return end
	local show = self.active and ns.db.objectives.flags and ns.MapFrame:IsShown() and ns.MapFrame.mapW ~= nil
	local list = show and self:ReadPositions() or {}
	self.positions = list
	if show then self:LearnTextures() end
	self:FillFromTokens()
	if show and self.neutralMode then self:WatchHome(list) end
	self:Reposition()
	self:UpdateStrip()
end

-- Darkspear: the carrier holds an arena token (arena1/arena2), which the
-- carrier row already reads. When chat and the flag marks have said nothing,
-- the flag line takes the carrier from there. The token going away says the
-- flag left him, not whether it was dropped or scored, so the line just ends.
function Flags:FillFromTokens()
	if not (self.active and self.neutralMode and ns.Carriers and ns.Core and ns.Core.inBG) then return end
	local s = self.neutral
	if s.status == "carried" and not s.fromToken then return end -- chat or a mark knows better
	local enemyUnit, friendUnit = ns.Carriers:ArenaUnits()
	local unit = enemyUnit or friendUnit
	if not unit then
		if s.fromToken then self.neutral = { status = "unknown" } end
		return
	end
	local mine = MapData.PlayerFaction()
	if not mine then return end
	local okN, name = pcall(UnitName, unit)
	name = okN and Util.Plain(name)
	if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then return end
	if s.fromToken and s.carrier == name then return end
	local team = enemyUnit and (mine == "Alliance" and "Horde" or "Alliance") or mine
	self.neutral = { status = "carried", carrier = name, team = team, since = GetTime(), fromToken = true }
end

-- Darkspear: where the flag rests at home becomes the "Mid" callout spot.
-- The flag counts as at home when it shows with no carrier and either
--   * nobody has carried it yet this match, early in the match (the start), or
--   * it was gone with no carrier for 10 s first (back after a capture; a
--     dropped flag shows at once where it fell), or
--   * the announcements said it was returned or respawned.
-- It stays "at home" until someone carries it or it moves.
local HOME_GAP, HOME_EARLY, HOME_MOVE = 10, 90, 0.01

function Flags:WatchHome(list)
	local h = self.home
	local now = GetTime()
	local enemyUnit, friendUnit
	if ns.Carriers then enemyUnit, friendUnit = ns.Carriers:ArenaUnits() end
	local carried = enemyUnit ~= nil or friendUnit ~= nil or self.neutral.status == "carried"
	if carried then
		h.carried, h.goneSince, h.at = true, nil, nil
		return
	end
	if #list == 0 then
		h.goneSince = h.goneSince or now
		h.at = nil
		return
	end
	if #list ~= 1 then return end
	local f = list[1]
	if h.at and (math.abs(h.at.x - f.x) > HOME_MOVE or math.abs(h.at.y - f.y) > HOME_MOVE) then h.at = nil end
	if not h.at then
		local run = ns.Objectives.MatchSeconds()
		local st = self.neutral.status
		if (not h.carried and (not run or run < HOME_EARLY))
			or (h.goneSince and now - h.goneSince >= HOME_GAP)
			or st == "middle" or st == "respawn" then
			h.at = { x = f.x, y = f.y }
		end
	end
	h.goneSince = nil
	if h.at then ns.Objectives:SetFlagHome(f.x, f.y) end
end

function Flags:Reposition()
	if not self.markers then return end
	local list = self.positions or {}
	local size = math.floor(ns.db.objectives.size * 0.85)
	for i, p in ipairs(list) do
		local m = Marker(self, i)
		m:SetSize(size, size)
		if p.tex then m.tex:SetTexture(p.tex) else m.tex:SetColorTexture(1, 1, 1, 1) end
		local vx, vy = ns.MapFrame:NormToViewport(p.x, p.y)
		m:ClearAllPoints()
		m:SetPoint("CENTER", self.overlay, "TOPLEFT", vx, -vy)
		m:Show()
	end
	for i = #list + 1, #self.markers do self.markers[i]:Hide() end
end

-- Status strip ---------------------------------------------------------------------------

-- One flag that is out, as { label, time }: the label may be cut short to
-- fit its half of the line, the time never is.
local function Describe(s, enemyHolds)
	local ago = s.since and Util.FormatSeconds(GetTime() - s.since) or ""
	if s.status == "carried" then
		return { string.format("%s |cffffffff%s|r", enemyHolds and "|cffe2553dEFC|r" or "|cff4c9affFC|r", s.carrier or "?"), ago }
	elseif s.status == "dropped" then
		return { (enemyHolds and "Our flag " or "Their flag ") .. "|cffffd100dropped|r", ago }
	end
end

-- Seconds until a captured flag is back, or nil when unknown or already back.
function Flags:RespawnLeft(s)
	if not (s and s.status == "respawn" and s.since and self.respawnSeconds) then return nil end
	local left = self.respawnSeconds - (GetTime() - s.since)
	return left > 0 and left or nil
end

function Flags:StripText()
	if not self.active then return nil end
	local mine = MapData.PlayerFaction()
	if not mine then return nil end
	if self.neutralMode then
		local s = self.neutral
		if s.status == "unknown" then return nil end
		local ago = s.since and Util.FormatSeconds(GetTime() - s.since) or ""
		if s.status == "carried" then
			local enemy = s.team and s.team ~= mine
			return nil, { { string.format("Flag: %s |cffffffff%s|r", enemy and "|cffe2553dEFC|r" or "|cff4c9affFC|r", s.carrier or "?"), ago } }
		elseif s.status == "dropped" then
			return nil, { { "Flag: |cffffd100dropped|r", ago } }
		elseif s.status == "respawn" then
			local left = self:RespawnLeft(s)
			if left then return "Flag back in " .. Util.FormatSeconds(math.ceil(left)) end
			-- Measured spread: it can take a few seconds longer.
			local over = s.since and self.respawnSeconds and (GetTime() - s.since - self.respawnSeconds)
			if over and over >= 0 and over < (self.respawnWindow or 0) then return "Flag back any second" end
			return nil
		end
		return nil
	end
	local theirs = mine == "Alliance" and "Horde" or "Alliance"
	-- Our flag is carried by an enemy (EFC); their flag by one of us (FC).
	-- Compact: only flags that are out, EFC in the left half, FC in the right
	-- ("EFC Name 0:13 | FC Name 0:17"). A flag at base or respawning says
	-- nothing; nothing out = no line at all.
	local parts = {}
	parts[#parts + 1] = Describe(self.state[mine], true)
	parts[#parts + 1] = Describe(self.state[theirs], false)
	if #parts > 0 then return nil, parts end
	-- After a capture: both flags come back after the respawn time.
	local left = self:RespawnLeft(self.state[mine])
	if left then return "Flags back in " .. Util.FormatSeconds(math.ceil(left)) end
	return nil
end

-- Two halves of the flag line, each a label (cut with "..." when too long)
-- followed by its time, on one line.
function Flags:Columns()
	if self.cols then return self.cols end
	self.cols = {}
	for i = 1, 2 do
		local label = self.stripParent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
		ns.Util.Text(label, 0, true)
		local time = self.stripParent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		time:SetPoint("LEFT", label, "RIGHT", 4, 0)
		time:SetWordWrap(false)
		ns.Util.Text(time, 0, true)
		self.cols[i] = { label = label, time = time }
	end
	local vp = ns.MapFrame.viewport
	self.cols[1].label:SetPoint("TOPLEFT", vp, "TOPLEFT", 5, -3)
	self.cols[2].label:SetPoint("TOPLEFT", vp, "TOP", 3, -3)
	return self.cols
end

function Flags:ShowColumns(parts)
	local cols = self:Columns()
	local full = (ns.MapFrame.viewport:GetWidth() or 200) - 10
	-- One flag out: it gets the whole line. Two: half each.
	local width = (parts and #parts == 2) and (full / 2 - 4) or full
	local height = 0
	for i, c in ipairs(cols) do
		local part = parts and parts[i]
		if part then
			c.time:SetText(part[2])
			c.label:SetText(part[1])
			c.label:SetWidth(1000)
			local room = width - (c.time:GetStringWidth() or 0) - 4
			local need = (c.label:GetStringWidth() or 0) + 1
			c.label:SetWidth(math.max(10, math.min(need, room)))
			c.label:Show()
			c.time:Show()
			height = math.max(height, c.label:GetStringHeight() or 0)
		else
			c.label:SetText("")
			c.time:SetText("")
			c.label:Hide()
			c.time:Hide()
		end
	end
	return height
end

function Flags:UpdateStrip()
	if not self.strip then return end
	local text, parts
	if self.active and ns.db.objectives.flagStatus and ns.MapFrame.mapW then text, parts = self:StripText() end
	self.strip:SetText(text or "")
	local colHeight = (parts or self.cols) and self:ShowColumns(parts) or 0
	if self.band then
		local h = text and self.strip.GetStringHeight and self.strip:GetStringHeight() or (parts and colHeight)
		if h and h > 0 then
			self.band:SetHeight(h + 6)
			self.band:Show()
		else
			self.band:Hide()
		end
	end
end

-- Which faction's flag a reported flag texture is. The texture name says so on
-- most clients; otherwise it is learned while chat says only one flag is out.
function Flags:TextureFaction(tex)
	if tex == nil then return nil end
	if type(tex) == "string" then
		local l = tex:lower()
		if l:find("alliance", 1, true) then return "Alliance" end
		if l:find("horde", 1, true) then return "Horde" end
	end
	return ns.db.flagTextures[tostring(tex)]
end

local function Out(s) return s and (s.status == "carried" or s.status == "dropped") end

function Flags:LearnTextures()
	local list = self.positions
	if self.neutralMode or not list or #list ~= 1 or list[1].tex == nil then return end
	local a, h = Out(self.state.Alliance), Out(self.state.Horde)
	if a == h then return end
	ns.db.flagTextures[tostring(list[1].tex)] = a and "Alliance" or "Horde"
end

-- Map position of the flag the EFC ("efc") or our FC ("fc") is carrying.
function Flags:CarrierFlagPosition(which)
	local list = self.positions or {}
	if self.neutralMode then
		if #list == 1 then return list[1].x, list[1].y end
		return nil
	end
	local mine = MapData.PlayerFaction()
	if not mine then return nil end
	local want = which == "efc" and mine or (mine == "Alliance" and "Horde" or "Alliance")
	local other = want == "Alliance" and "Horde" or "Alliance"
	for _, p in ipairs(list) do
		if self:TextureFaction(p.tex) == want then return p.x, p.y end
	end
	-- Two flags, the other one known: this is the remaining one.
	if #list == 2 then
		for i, p in ipairs(list) do
			if self:TextureFaction(p.tex) == other then
				local q = list[3 - i]
				if self:TextureFaction(q.tex) == nil then
					if q.tex ~= nil then ns.db.flagTextures[tostring(q.tex)] = want end
					return q.x, q.y
				end
			end
		end
	end
	-- Only one flag reported and chat says only this one is out: it is this one.
	if #list == 1 and Out(self.state[want]) and not Out(self.state[other]) then return list[1].x, list[1].y end
	return nil
end

local function GroupUnit(name)
	if not name then return nil end
	local prefix, n = "party", 4
	if IsInRaid() then prefix, n = "raid", 40 end
	for i = 1, n do
		local u = prefix .. i
		local un = Util.Plain(UnitName(u))
		if un and un == name then return u end
	end
end

-- Where the EFC or our FC is: rec, how ("flag"|"teammate"|"you"), carrier name.
-- rec is nil when it cannot be told; callers then use your own location.
function Flags:CarrierPlace(which, cfg)
	if not self.active then return nil end
	local name = self:Carrier(which)
	name = type(name) == "string" and Util.Plain(name) or nil
	local short = name and name:match("^([^%-]+)") or name
	local me = Util.Plain(UnitName("player"))
	if short and me and short == me then return nil, "you", name end
	local mapID = ns.MapFrame.mapID
	local x, y = self:CarrierFlagPosition(which)
	local how = "flag"
	if not x and which == "fc" then
		local u = GroupUnit(short)
		if u then x, y = ns.Units:ReadPosition(u); how = "teammate" end
	end
	local rec = x and ns.BaseDetector:PlaceAt(x, y, cfg, mapID) or nil
	return rec, rec and how or nil, name
end

-- Carrier names for callout messages ({efc} / {fc} tokens).
function Flags:Carrier(which)
	local mine = MapData.PlayerFaction()
	if not mine then return nil end
	local theirs = mine == "Alliance" and "Horde" or "Alliance"
	if self.neutralMode then
		local s = self.neutral
		if s.status ~= "carried" then return nil end
		if (which == "efc") == (s.team ~= mine) then return s.carrier end
		return nil
	end
	local s = which == "efc" and self.state[mine] or self.state[theirs]
	return s and s.status == "carried" and s.carrier or nil
end

-- Carrier marks on units ---------------------------------------------------------------
-- The game marks a flag carrier on the unit itself (UnitPvpClassification, the
-- flag icon over his nameplate): 0 carries the Horde flag, 1 the Alliance flag,
-- 2 the neutral flag (Darkspear). Read from units we can see, so a carrier is
-- known even when his announcement was missed (joined late, other wording).
-- It only fills in a carrier, never clears one: not seeing the mark on the
-- few units in reach says nothing. (Idea from BattlegroundMapForever 6.1.8.)
local MARK_FLAG = { [0] = "Horde", [1] = "Alliance", [2] = "neutral" }
local SCAN_EVERY = 0.5

local function FirstName(name)
	local first = type(name) == "string" and name:match("^%s*([^%s%-]+)")
	return first and first:lower() or nil
end

function Flags:CheckMark(unit)
	if not UnitPvpClassification then return end
	local okE, exists = pcall(UnitExists, unit)
	if not (okE and Util.Plain(exists)) then return end
	local ok, c = pcall(UnitPvpClassification, unit)
	local flag = ok and MARK_FLAG[Util.Plain(c) or -1]
	if not flag then return end
	local okP, isPlayer = pcall(UnitIsPlayer, unit)
	if not (okP and Util.Plain(isPlayer)) then return end
	local okN, name = pcall(UnitName, unit)
	name = okN and Util.Plain(name)
	if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then return end
	local now = GetTime()
	if flag == "neutral" then
		if not self.neutralMode then return end
		local s = self.neutral
		if s.status == "carried" and FirstName(s.carrier) == FirstName(name) then return end
		local okF, team = pcall(UnitFactionGroup, unit)
		team = okF and Util.Plain(team)
		if team ~= "Alliance" and team ~= "Horde" then
			local okA, hostile = pcall(UnitCanAttack, "player", unit)
			hostile = okA and Util.Plain(hostile)
			local mine = MapData.PlayerFaction()
			if hostile == nil or not mine then return end
			team = hostile and (mine == "Alliance" and "Horde" or "Alliance") or mine
		end
		self.neutral = { status = "carried", carrier = name, team = team, since = now, fromMark = true }
		return
	end
	if self.neutralMode then return end
	local s = self.state[flag]
	if s and s.status == "carried" and FirstName(s.carrier) == FirstName(name) then return end
	self.state[flag] = { status = "carried", carrier = name, since = now, fromMark = true }
end

function Flags:ScanCarrierMarks()
	if not (self.active and ns.Core and ns.Core.inBG) then return end
	local now = GetTime()
	if self.lastMarkScan and now - self.lastMarkScan < SCAN_EVERY then return end
	self.lastMarkScan = now
	for _, u in ipairs({ "target", "focus", "mouseover", "arena1", "arena2" }) do self:CheckMark(u) end
	for i = 1, 40 do self:CheckMark("nameplate" .. i) end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do self:CheckMark("raid" .. i) end
	else
		self:CheckMark("player")
		for i = 1, 4 do self:CheckMark("party" .. i) end
	end
end
