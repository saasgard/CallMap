-- CallMap: estimated winner and time to victory in resource battlegrounds
-- (Arathi Basin, Battle for the Darkspear Islands).
--
-- Only what the game shows is used:
--   * Scores and the score to win come from the battleground's score display at
--     the top of the screen (C_UIWidgetManager, top-centre widget set). Both
--     layouts are read: a double bar (left/right values and max) and text
--     widgets ("Bases: 3  Resources: 1200/1600").
--   * Tick math (as REPorter does it): each time a team's score goes up, that
--     is a resource tick. Points per tick and seconds between ticks are taken
--     once two ticks in a row agree; a change off the tick rhythm (points for
--     taking a base) counts for the score but not for the rate. Time to win = ceil(points left / points per tick) x
--     seconds per tick, counted down from the last tick. Jumps of 100+ (bonus)
--     are not ticks. After a base flips, until two new ticks are seen, the
--     rate remembered for that many bases (db.scoreRates) fills the gap.
-- Shown in the title bar as "Win ~3:40" (green) or "Loss ~3:40" (red); the
-- tooltip on the title has the details. Nothing is shown until both scores
-- and a rate are known.
-- UNTESTED ON FOREVER: which side of the score display is Alliance. With text
-- widgets the base counts are matched against the map's own base colours; the
-- double bar is assumed Alliance left, Horde right (Blizzard's layout).
local _, ns = ...
local L = ns.L
local Util, MapData = ns.Util, ns.MapData

local Score = {}
ns.Score = Score

local TICK = 0.25 -- score is read this often, so tick times are exact to a quarter second
local BONUS = 66 -- a jump this big is a bonus (Darkspear flag caps give 75-100), not a tick

local function Plain(v) return Util.Plain(v) end

local function StripCodes(s)
	return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

function Score:Init()
	self.frame = CreateFrame("Frame")
	local acc = 0
	self.frame:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		if acc < TICK then return end
		acc = 0
		if Score.gate then
			-- Gate countdown: refresh the title every tick, drop it once open.
			if GetTime() >= Score.gate then Score.gate = nil end
			Score:Show()
		end
		local ok, err = pcall(Score.Update, Score)
		if not ok then Score.lastError = tostring(err) end
	end)
	-- The score display changing is the tick itself: read it right away.
	Util.SafeRegister(self.frame, "UPDATE_UI_WIDGET")
	-- The game's own start countdown ("battle begins in 2 minutes"): timerType,
	-- timeRemaining, totalTime. Shown in the title as "Gates open in 0:45".
	Util.SafeRegister(self.frame, "START_TIMER")
	self.frame:SetScript("OnEvent", function(_, event, timerType, remaining)
		if event == "START_TIMER" then
			local secs = Util.Plain(remaining)
			if type(secs) == "number" and secs > 0 then
				Score.gate = GetTime() + secs
			else
				Score.gate = nil
			end
			Score:Show()
			return
		end
		if not Score.cfg then return end
		local ok, err = pcall(Score.Update, Score)
		if not ok then Score.lastError = tostring(err) end
	end)
	self:SetMap(nil)
end

function Score:SetMap(cfg)
	self.cfg = cfg and cfg.scoring and cfg or nil
	self.teams = { Alliance = {}, Horde = {} }
	self.max, self.estimate = nil, nil
	self:Show()
end

-- Bases each faction holds according to the map markers.
local function MapBaseCounts()
	local a, h = 0, 0
	for _, rec in ipairs(ns.Objectives:AllRecs()) do
		if rec.x and rec.state == "owned" then
			if rec.faction == "Alliance" then a = a + 1 elseif rec.faction == "Horde" then h = h + 1 end
		end
	end
	return a, h
end

-- Reads the score display. Returns { Alliance = {score, bases?}, Horde = {...} }, max or nil.
function Score:Read()
	local W = C_UIWidgetManager
	if not (W and W.GetTopCenterWidgetSetID and W.GetAllWidgetsBySetID) then return nil end
	local okSet, setID = pcall(W.GetTopCenterWidgetSetID)
	setID = okSet and Plain(setID)
	if not setID then return nil end
	local okAll, widgets = pcall(W.GetAllWidgetsBySetID, setID)
	if not okAll or type(widgets) ~= "table" then return nil end
	local VT = Enum and Enum.UIWidgetVisualizationType or {}
	local DOUBLE, ICONTEXT = VT.DoubleStatusBar or 3, VT.IconAndText or 0
	-- The battleground's known score widget first (Alliance left), then any.
	local cfg = self.cfg
	if cfg and cfg.scoreWidget and W.GetDoubleStatusBarWidgetVisualizationInfo then
		local ok, info = pcall(W.GetDoubleStatusBarWidgetVisualizationInfo, cfg.scoreWidget)
		if ok and type(info) == "table" then
			local l, r, mx = Plain(info.leftBarValue), Plain(info.rightBarValue), Plain(info.leftBarMax)
			if type(l) == "number" and type(r) == "number" and type(mx) == "number" and mx > 0 then
				self.source = "widget " .. cfg.scoreWidget
				local ba, bh = self:ReadBases()
				return { Alliance = { score = l, bases = ba }, Horde = { score = r, bases = bh } }, mx
			end
		end
	end
	local texts = {}
	for _, w in ipairs(widgets) do
		local id, kind = Plain(w.widgetID), Plain(w.widgetType)
		if id and kind == DOUBLE and W.GetDoubleStatusBarWidgetVisualizationInfo then
			local ok, info = pcall(W.GetDoubleStatusBarWidgetVisualizationInfo, id)
			if ok and type(info) == "table" then
				local l, r, mx = Plain(info.leftBarValue), Plain(info.rightBarValue), Plain(info.leftBarMax)
				if type(l) == "number" and type(r) == "number" and type(mx) == "number" and mx > 0 then
					self.source = "bar"
					local ba, bh = self:ReadBases()
					return { Alliance = { score = l, bases = ba }, Horde = { score = r, bases = bh } }, mx
				end
			end
		elseif id and kind == ICONTEXT and W.GetIconAndTextWidgetVisualizationInfo then
			local ok, info = pcall(W.GetIconAndTextWidgetVisualizationInfo, id)
			local text = ok and type(info) == "table" and Plain(info.text)
			if type(text) == "string" then
				text = StripCodes(text)
				local score, mx = text:match("(%d+)%s*/%s*(%d+)")
				if score then
					texts[#texts + 1] = { score = tonumber(score), max = tonumber(mx), bases = tonumber(text:match("[Bb]ases:?%s*(%d+)")) }
				end
			end
		end
	end
	if #texts ~= 2 then return nil end
	-- Which text is Alliance: match base counts with the map's colours; else display order.
	local first, second = texts[1], texts[2]
	local ma, mh = MapBaseCounts()
	if first.bases and second.bases and first.bases ~= second.bases
		and first.bases == mh and second.bases == ma then
		first, second = second, first
	end
	self.source = "text"
	return { Alliance = first, Horde = second }, first.max or second.max
end

-- Bases held per side from the game's base-count widget (an icon per base,
-- state 2 = captured), or nil when there is none.
function Score:ReadBases()
	local W, cfg = C_UIWidgetManager, self.cfg
	if not (cfg and cfg.basesWidget and W and W.GetDoubleStateIconRowVisualizationInfo) then return nil end
	local ok, info = pcall(W.GetDoubleStateIconRowVisualizationInfo, cfg.basesWidget)
	if not ok or type(info) ~= "table" then return nil end
	local function count(icons)
		if type(icons) ~= "table" then return nil end
		local n = 0
		for _, ic in ipairs(icons) do if Plain(ic.iconState) == 2 then n = n + 1 end end
		return n
	end
	return count(info.leftIcons), count(info.rightIcons)
end

local function Learned(cfgID, bases)
	local t = ns.db.scoreRates[cfgID]
	return t and bases and t[bases] or nil
end

local function Learn(cfgID, bases, rate)
	if not bases then return end
	local all = ns.db.scoreRates
	all[cfgID] = all[cfgID] or {}
	local old = all[cfgID][bases]
	all[cfgID][bases] = old and (old * 0.7 + rate * 0.3) or rate
end

function Score:Update()
	if self.cfg and ns.Demo and ns.Demo.On() and ns.db.window.estimate ~= false then
		self.estimate, self.max, self.teams = ns.Demo:Estimate()
		self.teams = self.teams or { Alliance = {}, Horde = {} }
		self.source = "demo"
		self:Show()
		return
	end
	if not (self.cfg and ns.Core.inBG and ns.db.window.estimate ~= false) then
		if self.estimate then self.estimate = nil; self:Show() end
		return
	end
	local data, mx = self:Read()
	if not data or not mx then
		self.estimate = nil
		self:Show()
		return
	end
	self.max = mx
	local now = GetTime()
	local ma, mh = MapBaseCounts()
	local mapBases = { Alliance = ma, Horde = mh }
	for faction, t in pairs(self.teams) do
		local d = data[faction]
		local bases = d.bases or mapBases[faction]
		if t.score and d.score ~= t.score then
			t.changedAt = now
			local gain = d.score - t.score
			if gain > 0 and gain < BONUS then
				local iv = t.lastTickAt and (now - t.lastTickAt)
				local function near(a, b) return math.abs(a - b) <= b * 0.25 end
				if t.ppt and t.interval then
					if gain == t.ppt and ((iv and iv >= t.interval * 0.75) or (not iv and t.fromTable)) then
						-- A regular tick: move the countdown's start to it.
						if iv and near(iv, t.interval) and not t.fromTable then t.interval = t.interval * 0.7 + iv * 0.3 end
						t.lastTickAt, t.odd = now, nil
					elseif t.odd and gain == t.odd.gain and now - t.odd.at > 0.5 then
						-- Two odd ticks alike: the tick changed (a base flip the map
						-- has not shown yet). These are the numbers now.
						t.ppt, t.interval, t.fromTable = gain, now - t.odd.at, nil
						t.lastTickAt, t.odd = now, nil
						Learn(self.cfg.id, bases, t.ppt / t.interval)
					else
						-- Off the rhythm (points for taking a base, a late update): a
						-- one-off. The score counts, the tick numbers stay as they are.
						t.odd = { gain = gain, at = now }
					end
				else
					-- Not known yet (start, or after a flip): take the numbers once two
					-- ticks in a row agree.
					local c = t.cand
					if iv and iv > 0 and c and gain == c.ppt and near(iv, c.iv) then
						t.ppt, t.interval, t.fromTable = gain, (iv + c.iv) / 2, nil
						Learn(self.cfg.id, bases, t.ppt / t.interval)
					end
					t.cand = iv and iv > 0 and { ppt = gain, iv = iv } or nil
					t.lastTickAt = now
				end
			end
			-- Nobody gained, a bonus (100+) or a reset: not a tick, timing untouched.
		end
		if t.bases ~= nil and bases ~= t.bases then
			-- Base flipped: the tick size and speed change. Until two clean ticks
			-- agree on the new numbers, the rate seen before for this many bases
			-- is used.
			t.ppt, t.interval, t.cand, t.odd, t.fromTable = nil, nil, nil, nil, nil
		end
		-- The map's scoring table gives the numbers at once (after a flip too);
		-- the ticks that follow confirm or correct them.
		local row = self.cfg.ticks and bases and self.cfg.ticks[bases]
		if row and not t.ppt then
			t.ppt, t.interval, t.fromTable = row[1], row[2], true
		end
		t.bases, t.score = bases, d.score
		local left = mx - d.score
		t.eta, t.rate, t.rateFrom = nil, nil, nil
		if left <= 0 then
			t.eta, t.rate, t.rateFrom = 0, 0, "done"
		elseif bases == 0 then
			t.rate, t.rateFrom = 0, "no bases"
		elseif t.ppt and t.interval and t.interval > 0 then
			-- Exact: whole ticks still needed, counted from the last tick.
			local ticks = math.ceil(left / t.ppt)
			local since = t.lastTickAt and math.min(now - t.lastTickAt, t.interval) or 0
			t.eta = math.max(0, ticks * t.interval - since)
			t.rate, t.rateFrom = t.ppt / t.interval, t.fromTable and "scoring table" or "ticks"
		else
			-- Right after a flip, until new ticks are seen: the rate seen before
			-- with this many bases.
			local learned = Learned(self.cfg.id, bases)
			if learned and learned > 0 then
				-- Counted down from the last score change, like the tick math.
				t.eta = math.max(0, left / learned - (now - (t.changedAt or now)))
				t.rate, t.rateFrom = learned, "learned"
			end
		end
	end
	local a, h = self.teams.Alliance, self.teams.Horde
	local winner, eta
	if a.rate == nil or h.rate == nil then
		-- Both teams' speeds are needed to say who gets there first.
	elseif a.eta and (not h.eta or a.eta < h.eta) then winner, eta = "Alliance", a.eta
	elseif h.eta then winner, eta = "Horde", h.eta end
	self.estimate = winner and { winner = winner, eta = eta } or nil
	-- Expected final score: the winner ends on the score to win, the other side
	-- on its score plus the ticks it still gets until then.
	if self.estimate then
		local loser = winner == "Alliance" and h or a
		local final = loser.score or 0
		if loser.ppt and loser.interval and loser.interval > 0 then
			local since = loser.lastTickAt and math.min(now - loser.lastTickAt, loser.interval) or 0
			final = final + math.floor((eta + since) / loser.interval) * loser.ppt
		elseif loser.rate then
			final = final + math.floor(loser.rate * eta)
		end
		final = math.min(final, mx - 1)
		self.estimate.final = {
			Alliance = winner == "Alliance" and mx or final,
			Horde = winner == "Horde" and mx or final,
		}
	end
	self:Show()
end

-- Title text: the estimate, or the battleground name.
function Score:Show()
	local cfg = ns.Core and ns.Core.mapConfig
	local base = cfg and cfg.title or nil
	local e = self.estimate
	if self.gate and ns.MapFrame.frame and ns.Core and ns.Core.inBG then
		local left = self.gate - GetTime()
		if left > 0 then
			ns.MapFrame:SetTitle(string.format(L["Gates open in %s"], Util.FormatSeconds(math.ceil(left))))
			return
		end
	end
	if not e then
		if base and ns.MapFrame.frame then ns.MapFrame:SetTitle(base) end
		return
	end
	local mine = MapData.PlayerFaction()
	-- Every second, so it visibly counts down between score ticks.
	local secs = math.ceil(e.eta)
	local text = string.format("%s ~%s", e.winner == mine and ("|cff40d040" .. L["Win"] .. "|r") or ("|cffe04040" .. L["Loss"] .. "|r"),
		Util.FormatSeconds(secs))
	if not mine then text = string.format("%s ~%s", MapData.FactionName(e.winner), Util.FormatSeconds(secs)) end
	ns.MapFrame:SetTitle(text)
end

-- Where a team's rate comes from, for the tooltip.
local RATE_FROM = { done = L["done"], ["no bases"] = L["no bases"], ["scoring table"] = L["scoring table"],
	ticks = L["ticks"], learned = L["learned"] }

-- Tooltip lines for the title bar.
function Score:Tooltip(tt)
	if not self.cfg then return end
	if not self.max then
		tt:AddLine(L["Estimate: waiting for the score display"], 0.7, 0.7, 0.7)
		return
	end
	tt:AddLine(string.format(L["Estimate to %d (from the score display, %s)"], self.max, self.source or "?"), 1, 0.82, 0)
	for _, f in ipairs({ "Alliance", "Horde" }) do
		local t = self.teams[f]
		local rate = t.ppt and t.interval and string.format(L["%d per %.1fs"], t.ppt, t.interval)
			or t.rate and string.format(L["%.1f/s %s"], t.rate, RATE_FROM[t.rateFrom] or "") or L["rate not known yet"]
		tt:AddLine(string.format(L["%s: %s, %s bases, %s"], MapData.FactionName(f), tostring(t.score or "?"), tostring(t.bases or "?"), rate)
			.. (t.eta and (", " .. string.format(L["done in %s"], Util.FormatSeconds(t.eta))) or ""), 0.85, 0.85, 0.85)
	end
	local e = self.estimate
	if e and e.final then
		tt:AddLine(string.format(L["Expected final: Alliance %d : %d Horde"], e.final.Alliance, e.final.Horde), 1, 1, 1)
	end
	tt:AddLine(L["From the score ticks; right after a base flips, from rates seen before."], 0.6, 0.6, 0.6, true)
end
