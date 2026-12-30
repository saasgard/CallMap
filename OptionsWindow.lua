-- CallMap: the settings window (/cm options), with the pages in a sidebar.
--
-- Esc > Options > AddOns > CallMap holds only a button that opens it. The window
-- uses our own controls only, see the top of OptionsWidgets.lua for why.
--
-- The preview: on pages that change how the map looks, the real map window opens
-- beside this one with a made-up match in it (Demo.lua), so each change shows at
-- once. In a battleground the live map takes that part.
local _, ns = ...
local L = ns.L
local Util, Widgets, Options = ns.Util, ns.OptionsWidgets, ns.Options

local W, H, TITLE_H, SIDE_W, FOOT_H = 760, 540, 30, 150, 40
local MINT = { 0.24, 0.86, 0.77 }

local function Fill(frame, layer, r, g, b, a)
	local t = frame:CreateTexture(nil, layer)
	t:SetAllPoints()
	t:SetColorTexture(r, g, b, a)
	return t
end

-- Highlights the chosen one of a set of buttons.
local function Mark(button, on)
	if on then button.text:SetTextColor(MINT[1], MINT[2], MINT[3]) else button.text:SetTextColor(1, 1, 1) end
	if button.chosen then button.chosen:SetShown(on) end
end

function Options:CreateWindow()
	if self.window then return self.window end
	local w = CreateFrame("Frame", "CallMapSettings", UIParent)
	self.window = w
	w:Hide()
	w:SetSize(W, H)
	w:SetPoint("CENTER")
	w:SetFrameStrata("DIALOG")
	w:SetClampedToScreen(true)
	w:SetMovable(true)
	w:EnableMouse(true)
	if w.SetDontSavePosition then w:SetDontSavePosition(true) end
	Fill(w, "BACKGROUND", 0.05, 0.06, 0.08, 0.97)

	local title = CreateFrame("Frame", nil, w)
	title:SetPoint("TOPLEFT")
	title:SetPoint("TOPRIGHT")
	title:SetHeight(TITLE_H)
	Fill(title, "BACKGROUND", 0.10, 0.12, 0.16, 1)
	title:EnableMouse(true)
	title:RegisterForDrag("LeftButton")
	title:SetScript("OnDragStart", function()
		w.dragged = true -- from now on it stays where you put it
		w:StartMoving()
	end)
	title:SetScript("OnDragStop", function() w:StopMovingOrSizing() end)
	local name = title:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	name:SetPoint("LEFT", 12, 0)
	name:SetText(L["CallMap settings"])
	Widgets.TextButton(title, 22, 20, "x", function() w:Hide() end):SetPoint("RIGHT", -5, 0)

	local side = CreateFrame("Frame", nil, w)
	side:SetPoint("TOPLEFT", 0, -TITLE_H)
	side:SetPoint("BOTTOMLEFT", 0, FOOT_H)
	side:SetWidth(SIDE_W)
	Fill(side, "BACKGROUND", 0, 0, 0, 0.25)
	self.tabs = {}
	for i, page in ipairs(self.allPages) do
		local f = page.frame
		f:SetParent(w)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", SIDE_W, -TITLE_H)
		f:SetPoint("BOTTOMRIGHT", 0, FOOT_H)
		local b = CreateFrame("Button", nil, side)
		b:SetSize(SIDE_W, 28)
		b:SetPoint("TOPLEFT", 0, -8 - (i - 1) * 30)
		b.chosen = Fill(b, "BACKGROUND", 1, 1, 1, 0.08)
		Fill(b, "HIGHLIGHT", 1, 1, 1, 0.08)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		b.text:SetPoint("LEFT", 14, 0)
		b.text:SetText(page.title)
		b:SetScript("OnClick", function() Options:ShowPage(page.id) end)
		self.tabs[page.id] = b
	end
	-- Asks by turning into "Click again": no game popup.
	self.resetButton = Widgets.TextButton(side, SIDE_W - 20, 22, "", function()
		if Options.resetArmed then
			Options:ArmReset(false)
			ns.Core.ResetSettings()
		else
			Options:ArmReset(true)
		end
	end)
	self.resetButton:SetPoint("BOTTOM", 0, 10)
	self:ArmReset(false)

	local foot = CreateFrame("Frame", nil, w)
	foot:SetPoint("BOTTOMLEFT")
	foot:SetPoint("BOTTOMRIGHT")
	foot:SetHeight(FOOT_H)
	Fill(foot, "BACKGROUND", 0.10, 0.12, 0.16, 1)
	self.footText = foot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	self.footText:SetPoint("LEFT", 14, 0)
	self.previewButtons = {}
	local x = 80
	local function Add(key, text, width, onClick)
		local b = Widgets.TextButton(foot, width, 22, text, onClick)
		b:SetPoint("LEFT", x, 0)
		x = x + width + 6
		self.previewButtons[key] = b
	end
	for _, cfg in ipairs(ns.MapConfig.list) do
		Add(cfg.id, cfg.title, 124, function() Options:StartPreview(cfg) end)
	end
	Add("off", L["Off"], 60, function() Options:StopPreview() end)

	w:SetScript("OnShow", function()
		Options.previewOff = nil
		Options:ShowPage(Options.page or Options.allPages[1].id)
		Options:Place()
	end)
	w:SetScript("OnHide", function()
		if w:IsShown() then return end -- only the whole interface was hidden (Alt+Z)
		Options:ArmReset(false)
		if Options.openedPreview then
			-- The map holds secure buttons: closed after combat when in combat.
			Util.AfterCombat("settingsPreview", function()
				if not w:IsShown() and Options.openedPreview then Options:StopPreview() end
			end)
		end
	end)
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "CallMapSettings") end -- Esc closes it
	return w
end

function Options:ArmReset(on)
	self.resetArmed = on or nil
	self.resetButton.text:SetText(on and L["Click again to reset"] or L["Reset all settings"])
	if on then
		self.resetButton.text:SetTextColor(1, 0.4, 0.3)
		self.armedAt = GetTime()
		local at = self.armedAt
		C_Timer.After(5, function() if Options.resetArmed and Options.armedAt == at then Options:ArmReset(false) end end)
	else
		self.resetButton.text:SetTextColor(1, 1, 1)
	end
end

function Options:ShowPage(id)
	local chosen
	for _, page in ipairs(self.allPages) do
		if page.id == id then chosen = page end
	end
	if not chosen then return end
	self.page = id
	for _, page in ipairs(self.allPages) do
		if page ~= chosen then page.frame:Hide() end
		Mark(self.tabs[page.id], page == chosen)
	end
	chosen.frame:Show()
	if chosen.look and not self.previewOff then self:AutoPreview() end
	self:UpdateFooter()
end

-- Preview -----------------------------------------------------------------------------

-- A page about looks: opens the preview, unless something is shown already or it can't.
function Options:AutoPreview()
	if ns.MapData.InBattleground() or Util.InCombat() or ns.Core.preview then return end
	self:StartPreview(ns.Core.previewCfg or ns.MapConfig.configs.ArathiBasin)
end

function Options:StartPreview(cfg)
	if ns.MapData.InBattleground() then return end
	if Util.InCombat() then Util.Print(L["the preview can't be opened or closed in combat"]) return end
	if not ns.Core.preview then
		self.openedPreview = true
		self.mapWasShown = ns.MapFrame:IsShown() and true or false
	end
	self.previewOff = nil
	ns.Core:StartPreview(cfg)
	self:Place(true)
	self:UpdateFooter()
end

function Options:StopPreview()
	if not ns.Core.preview then return end
	if Util.InCombat() then Util.Print(L["the preview can't be opened or closed in combat"]) return end
	if self.openedPreview and self.mapWasShown then
		ns.Core:EndPreview() -- the map was open before the preview: it stays open
	else
		ns.MapFrame:SetShown(false)
	end
end

-- Called by Core when a preview ended, whoever ended it.
function Options:PreviewEnded()
	self.openedPreview, self.previewOff = nil, true
	self:UpdateFooter()
end

function Options:UpdateFooter()
	if not self.window then return end
	local live = ns.MapData.InBattleground()
	self.footText:SetText(live and L["You are in a battleground: changes show on the live map."] or L["Preview"])
	local now = ns.Core.preview and ns.Core.previewCfg and ns.Core.previewCfg.id or "off"
	for key, b in pairs(self.previewButtons) do
		b:SetShown(not live)
		Mark(b, key == now)
	end
end

-- Puts the window beside the map, on the side with more room, until you drag it
-- yourself. ifCovered: only when it would lie over the map.
function Options:Place(ifCovered)
	local w, f = self.window, ns.MapFrame.frame
	if not w or not w:IsShown() or w.dragged or not (f and f:IsShown()) then return end
	local ui = UIParent:GetEffectiveScale()
	local s = f:GetEffectiveScale() / ui
	local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
	if not (l and r and t and b) then return end
	l, r, t, b = l * s, r * s, t * s, b * s
	if ifCovered then
		local wl, wr, wt, wb = w:GetLeft(), w:GetRight(), w:GetTop(), w:GetBottom()
		if wl and (wl >= r or wr <= l or wb >= t or wt <= b) then return end
	end
	w:ClearAllPoints()
	if l + r > UIParent:GetWidth() then
		w:SetPoint("RIGHT", UIParent, "LEFT", l - 12, 0)
	else
		w:SetPoint("LEFT", UIParent, "LEFT", r + 12, 0)
	end
end

-- Opening -----------------------------------------------------------------------------

function Options:Open(page)
	if not self.allPages then return false end
	local w = self:CreateWindow()
	if page then self.page = page end
	if w:IsShown() then self:ShowPage(self.page) else w:Show() end
	w:Raise()
	return true
end

function Options:AskReset()
	if not self:Open() then return end
	self:ArmReset(true)
	Util.Print(L["click \"Click again to reset\" in the settings window to reset every setting"])
end

-- The page in the game's own options.
function Options.BuildLauncher(page)
	page:Button(L["CallMap has its own settings window"], L["Open settings"], function() Options:Open() end,
		L["Also: /cm options"])
end
