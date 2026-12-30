-- CallMap: flag carrier row (Warsong Gulch, Darkspear Islands).
--
-- A row on top of the callout bar: EFC on the left, our FC on the right, each
-- with the carrier's name and health.
--
-- Where it comes from (idea and facts from BattlegroundMapForever 6.1.8, MIT):
--   * The game gives ENEMY flag carriers the unit tokens arena1 / arena2 in a
--     battleground (ARENA_OPPONENT_UPDATE). So the EFC's health is readable even
--     when he is far away, and a macro can target or ping him through those
--     tokens. The macro text never changes, so it works in combat too.
--   * Our own carrier is found in the raid by the name from the flag message.
--   * Health may be a "secret" value: it goes straight into a StatusBar and a
--     FontString, which may show it; the addon never reads the number.
--
-- EFC: left-click targets him, right-click pings him (attack) for the team.
-- FC: left-click targets him, right-click pings him (assist). Both are set out
-- of combat, so they may lag in combat (Darkspear arena tokens excepted).
-- Keys: Options > Keybindings > CallMap (Target EFC, Ping EFC, Ping FC).
local _, ns = ...
local L = ns.L
local Util, MapData = ns.Util, ns.MapData

local Carriers = {}
ns.Carriers = Carriers

local TICK = 0.2
-- Enemy carriers hold the tokens arena1 and arena2. "harm" already means the
-- unit exists and is an enemy. Ping type 1 = attack (works in any client language).
local TARGET_EFC = "/target [@arena1,harm] arena1; [@arena2,harm] arena2"
local PING_EFC = "/ping [@arena1,harm] 1; [@arena2,harm] 1"
-- Our carrier gets an "assist" ping (type 4; the numeric ping ids come from the
-- table in OPie's ActionBook: 1 attack, 2 warning, 3 on my way, 4 assist).
-- In Darkspear a friendly carrier may hold an arena token, which is always
-- current; otherwise the group unit found by name, set out of combat.
local PING_FC_ARENA = "[@arena1,help] 4; [@arena2,help] 4"
local function PingFC(unit)
	if unit then return "/ping " .. PING_FC_ARENA .. "; [@" .. unit .. ",exists] 4" end
	return "/ping " .. PING_FC_ARENA
end
-- Target our carrier the same way: the friendly arena token first (Darkspear,
-- tested 2026-12-04: our carrier holds one), then the group unit, then the
-- announced name as a last resort.
local function TargetFC(unit, name)
	local m = "/target [@arena1,help] arena1; [@arena2,help] arena2"
	if unit then m = m .. "; [@" .. unit .. ",exists] " .. unit end
	if name and not unit then m = m .. "\n/targetexact " .. name end
	return m
end
local EFC, FC = "|cffff6050" .. L["EFC"] .. "|r", "|cff60a0ff" .. L["FC"] .. "|r"
local NONE = "|cff999999" .. L["none"] .. "|r"
local RED, BLUE = { 0.80, 0.22, 0.20 }, { 0.22, 0.48, 0.90 }

local function Plain(v) return Util.Plain(v) end

-- Safe call that only returns readable (non-secret) results.
local function Read(fn, ...)
	local ok, v = pcall(fn, ...)
	if ok then return Plain(v) end
end

-- Enemy carrier unit and, in Darkspear Islands, a friendly one.
-- Warsong Gulch: only enemies get these tokens, so an unknown side counts as
-- enemy there. Darkspear: one shared flag, so an unknown side is skipped.
function Carriers:ArenaUnits()
	local neutral = ns.Flags and ns.Flags.neutralMode
	local found = {}
	for i = 1, 2 do
		local token = "arena" .. i
		if Read(UnitExists, token) == true then
			local attackable = Read(UnitCanAttack, "player", token)
			local side
			if attackable == nil then
				side = not neutral and "enemy" or nil
			else
				side = attackable and "enemy" or "friend"
			end
			if side and not found[side] then found[side] = token end
		end
	end
	return found.enemy, found.friend
end

local function GroupUnit(name)
	if not name then return nil end
	local short = name:match("^([^%-]+)") or name
	local me = Plain(UnitName("player"))
	if me and me == short then return "player" end
	local prefix, n = "party", 4
	if IsInRaid() then prefix, n = "raid", 40 end
	for i = 1, n do
		local u = prefix .. i
		local un = Plain(UnitName(u))
		if un and un == short then return u end
	end
end

-- UI ------------------------------------------------------------------------------

local function CreateSide(parent, name, color)
	local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
	b:SetAttribute("useOnKeyDown", false)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.08, 0.09, 0.11, 0.95)
	b.bar = CreateFrame("StatusBar", nil, b)
	b.bar:SetAllPoints()
	b.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	b.bar:SetStatusBarColor(color[1], color[2], color[3], 0.75)
	b.bar:SetMinMaxValues(0, 1)
	b.bar:SetValue(0)
	b.bar:SetFrameLevel(b:GetFrameLevel())
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.12)
	local textLayer = CreateFrame("Frame", nil, b)
	textLayer:SetAllPoints()
	textLayer:SetFrameLevel(b.bar:GetFrameLevel() + 2)
	b.label = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.label:SetPoint("LEFT", 4, 0)
	b.label:SetPoint("RIGHT", -30, 0)
	b.label:SetJustifyH("LEFT")
	b.label:SetWordWrap(false)
	Util.Text(b.label, -1, true)
	b.pct = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.pct:SetPoint("RIGHT", -4, 0)
	Util.Text(b.pct, -1, true)
	b.color = color
	return b
end

function Carriers:Init(holder)
	self.holder = holder
	local efc = CreateSide(holder, "CallMapEFCButton", RED)
	efc:SetAttribute("type1", "macro")
	efc:SetAttribute("macrotext1", TARGET_EFC)
	efc:SetAttribute("type2", "macro")
	efc:SetAttribute("macrotext2", PING_EFC)
	efc:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(L["Enemy flag carrier"])
		GameTooltip:AddLine(L["Left-click: target him"], 1, 1, 1)
		GameTooltip:AddLine(L["Right-click: ping him for your team (attack)"], 1, 1, 1)
		GameTooltip:AddLine(L["Works in combat. Only while the game sees him."], 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	efc:SetScript("OnLeave", GameTooltip_Hide)
	efc:Hide()
	self.efc = efc

	local fc = CreateSide(holder, "CallMapFCButton", BLUE)
	fc:SetAttribute("type1", "macro")
	fc:SetAttribute("macrotext1", TargetFC(nil, nil))
	fc:SetAttribute("type2", "macro")
	fc:SetAttribute("macrotext2", PingFC(nil))
	fc:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(L["Our flag carrier"])
		local who = btn.targetName and string.format(L["Left-click: target %s"], btn.targetName)
			or (btn.hasCarrier and L["Left-click: target him"]) or L["Nobody carries their flag"]
		GameTooltip:AddLine(who, 1, 1, 1, true)
		GameTooltip:AddLine(L["Right-click: ping him for your team (assist)"], 1, 1, 1)
		if Util.InCombat() then GameTooltip:AddLine(L["In combat: targets and pings who carried it when combat started"], 0.7, 0.7, 0.7, true) end
		GameTooltip:Show()
	end)
	fc:SetScript("OnLeave", GameTooltip_Hide)
	fc:Hide()
	self.fc = fc

	-- Hidden copies for key bindings, so keys work without the row.
	local function KeyButton(name, macro)
		local k = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
		k:SetAttribute("useOnKeyDown", false)
		k:RegisterForClicks("AnyUp", "AnyDown")
		k:SetAttribute("type", "macro")
		k:SetAttribute("macrotext", macro)
		k:Hide()
		return k
	end
	KeyButton("CallMapTargetEFC", TARGET_EFC)
	KeyButton("CallMapPingEFC", PING_EFC)
	self.pingFCKey = KeyButton("CallMapPingFC", PingFC(nil))

	local driver = CreateFrame("Frame")
	local acc = 0
	driver:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		if acc < TICK then return end
		acc = 0
		local ok, err = pcall(Carriers.Update, Carriers)
		if not ok then Carriers.lastError = tostring(err) end
	end)
	self.driver = driver
end

-- Should the row show for this battleground?
function Carriers:Wanted(cfg)
	return cfg ~= nil and cfg.flags == true and ns.db.callouts.carriers ~= false
end

-- Out of combat: place both halves in the bar holder (row at y from the top).
function Carriers:Layout(w, h, y, gap)
	if not self.efc or Util.InCombat() then return end
	local half = (w - gap) / 2
	self.efc:SetSize(half, h)
	self.efc:ClearAllPoints()
	self.efc:SetPoint("TOPLEFT", self.holder, "TOPLEFT", 0, -y)
	self.efc:Show()
	self.fc:SetSize(half, h)
	self.fc:ClearAllPoints()
	self.fc:SetPoint("TOPLEFT", self.holder, "TOPLEFT", half + gap, -y)
	self.fc:Show()
	self.shown = true
end

function Carriers:Hide()
	if not self.efc or Util.InCombat() then return end
	self.efc:Hide()
	self.fc:Hide()
	self.shown = false
end

-- Show a unit's health on a side. The values may be secret, so they go
-- straight into the bar and the text; nothing here compares them.
local function Empty(side)
	side.bar:SetMinMaxValues(0, 1)
	side.bar:SetValue(0)
	side.pct:SetText("")
end

local function FillHealth(side, unit)
	if not unit then Empty(side) return false end
	local okCur, cur = pcall(UnitHealth, unit)
	local okTop, top = pcall(UnitHealthMax, unit)
	if not (okCur and okTop) or cur == nil or top == nil
		or not pcall(side.bar.SetMinMaxValues, side.bar, 0, top)
		or not pcall(side.bar.SetValue, side.bar, cur) then
		Empty(side)
		return false
	end
	-- Percent text only where the client offers the curve-scaled percent.
	local scale = CurveConstants and CurveConstants.ScaleTo100
	local okText = false
	if UnitHealthPercent and scale then
		local okPct, pct = pcall(UnitHealthPercent, unit, true, scale)
		okText = okPct and pct ~= nil and pcall(side.pct.SetFormattedText, side.pct, "%d%%", pct)
	end
	if not okText then side.pct:SetText("") end
	return true
end

-- Name text: the announced name, else the unit's own (may be secret: the
-- FontString shows it, the addon doesn't read it).
local function SetName(side, prefix, name, unit)
	if name then
		side.label:SetText(prefix .. " " .. name)
		return
	end
	if unit and pcall(side.label.SetFormattedText, side.label, prefix .. " %s", (UnitName(unit))) then return end
	side.label:SetText(prefix .. " " .. NONE)
end

function Carriers:Update()
	if not self.shown or not ns.Flags or not self.holder:IsShown() then return end
	local Flags = ns.Flags
	if ns.Demo and ns.Demo.On() then
		-- The preview: names and health for show, the macros stay as they are.
		for side, info in pairs({ efc = { EFC, 0.45 }, fc = { FC, 0.8 } }) do
			local b, name = self[side], Flags:Carrier(side)
			b.label:SetText(info[1] .. " " .. (name or NONE))
			b.bar:SetMinMaxValues(0, 1)
			b.bar:SetValue(name and info[2] or 0)
			b.pct:SetText(name and string.format("%d%%", info[2] * 100) or "")
		end
		return
	end
	local enemyUnit, friendUnit = self:ArenaUnits()
	self.enemyUnit = enemyUnit
	-- EFC
	local efcName = Flags:Carrier("efc")
	efcName = type(efcName) == "string" and Plain(efcName) or nil
	if efcName or enemyUnit then
		SetName(self.efc, EFC, efcName, enemyUnit)
	else
		self.efc.label:SetText(EFC .. " " .. NONE)
	end
	FillHealth(self.efc, enemyUnit)
	-- FC
	local fcName = Flags:Carrier("fc")
	fcName = type(fcName) == "string" and Plain(fcName) or nil
	local fcUnit = GroupUnit(fcName) or friendUnit
	self.fc.hasCarrier = (fcName or fcUnit) and true or nil
	if fcName or fcUnit then
		SetName(self.fc, FC, fcName, fcUnit)
	else
		self.fc.label:SetText(FC .. " " .. NONE)
	end
	FillHealth(self.fc, fcUnit)
	-- Target macro for our FC: only out of combat (game rule).
	if not Util.InCombat() then
		local short = fcName and (fcName:match("^([^%-]+)") or fcName) or nil
		-- Both macros follow the carrier's unit token (raidN moves when the group changes).
		local unit = GroupUnit(fcName)
		if short ~= self.fc.targetName or unit ~= self.fc.macroUnit or not self.fc.macroSet then
			self.fc.targetName, self.fc.macroUnit, self.fc.macroSet = short, unit, true
			self.fc:SetAttribute("macrotext1", TargetFC(unit, short))
			local ping = PingFC(unit)
			self.fc:SetAttribute("macrotext2", ping)
			self.pingFCKey:SetAttribute("macrotext", ping)
		end
	end
	-- Flag carrier marks on units we can see: fills in a carrier the flag
	-- message missed (joined late, other wording).
	Flags:ScanCarrierMarks()
end

-- Key binding names (Bindings.xml).
_G["BINDING_NAME_CLICK CallMapTargetEFC:LeftButton"] = L["Target enemy flag carrier"]
_G["BINDING_NAME_CLICK CallMapPingEFC:LeftButton"] = L["Ping enemy flag carrier (attack)"]
_G["BINDING_NAME_CLICK CallMapPingFC:LeftButton"] = L["Ping our flag carrier (assist)"]
