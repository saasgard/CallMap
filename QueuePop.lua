-- CallMap: countdown on the battleground "ready to enter" popup.
--
-- When a queue pops, the game gives a limited time to enter. The time left
-- comes from the game itself (GetBattlefieldPortExpiration for the queue whose
-- status is "confirm"); nothing is guessed. It is shown in a small box just
-- under Blizzard's popup ("Enter in 0:32"), or at the top of the screen when
-- that popup can't be found. Our box is only anchored to the popup, never the
-- other way round, so the popup's Enter button is left untouched.
local _, ns = ...
local L = ns.L
local Util = ns.Util

local QueuePop = {}
ns.QueuePop = QueuePop

local TICK = 0.2
local POPUPS = { "PVPReadyDialog", "PVPReadyPopup" }

local function Plain(v) return Util.Plain(v) end

-- Seconds left for queue i, or nil. Some clients answer in milliseconds.
local function SecondsLeft(i)
	if not GetBattlefieldPortExpiration then return nil end
	local ok, v = pcall(GetBattlefieldPortExpiration, i)
	v = ok and Plain(v) or nil
	if type(v) ~= "number" or v <= 0 then return nil end
	if v > 300 then v = v / 1000 end
	return v
end

-- The queue that is waiting for you to enter: index, name, seconds left.
function QueuePop:Find()
	if not GetBattlefieldStatus then return nil end
	local n = GetMaxBattlefieldID and Plain(GetMaxBattlefieldID()) or 3
	if type(n) ~= "number" then n = 3 end
	for i = 1, n do
		local ok, status, name = pcall(GetBattlefieldStatus, i)
		if ok and Plain(status) == "confirm" then
			return i, Plain(name), SecondsLeft(i)
		end
	end
	return nil
end

local function Popup()
	for _, name in ipairs(POPUPS) do
		local f = _G[name]
		if f and f.IsShown and f:IsShown() then return f end
	end
	return nil
end

function QueuePop:Init()
	local box = CreateFrame("Frame", "CallMapQueueTimer", UIParent, "BackdropTemplate")
	box:SetSize(220, 28)
	box:SetFrameStrata("DIALOG")
	if box.SetBackdrop then
		box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		box:SetBackdropColor(0, 0, 0, 0.75)
		box:SetBackdropBorderColor(1, 0.82, 0, 0.8)
	end
	local text = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	text:SetPoint("CENTER")
	Util.Text(text, 3, true)
	box.text = text
	box:Hide()
	self.box = box

	local ev = CreateFrame("Frame")
	Util.SafeRegister(ev, "UPDATE_BATTLEFIELD_STATUS")
	Util.SafeRegister(ev, "PLAYER_ENTERING_WORLD")
	ev:SetScript("OnEvent", function() QueuePop:Check() end)
	local acc = 0
	ev:SetScript("OnUpdate", function(_, elapsed)
		if not QueuePop.endsAt then return end
		acc = acc + elapsed
		if acc < TICK then return end
		acc = 0
		local ok, err = pcall(QueuePop.Show, QueuePop)
		if not ok then QueuePop.lastError = tostring(err) end
	end)
	self.events = ev
end

-- Re-reads the queues: starts, corrects or ends the countdown.
function QueuePop:Check()
	if ns.db and ns.db.window and ns.db.window.queueTimer == false then
		self.endsAt = nil
		if self.box then self.box:Hide() end
		return
	end
	local i, name, left = self:Find()
	if i and left then
		self.index, self.name, self.endsAt = i, name, GetTime() + left
	else
		self.index, self.name, self.endsAt = nil, nil, nil
	end
	self:Show()
end

function QueuePop:Show()
	local box = self.box
	if not box then return end
	local left = self.endsAt and (self.endsAt - GetTime())
	if not left or left <= 0 then
		self.endsAt = nil
		box:Hide()
		return
	end
	-- Still waiting on that queue? (Entered or left: the event usually says so first.)
	if self.index and GetBattlefieldStatus then
		local ok, status = pcall(GetBattlefieldStatus, self.index)
		if ok and Plain(status) ~= "confirm" then
			self.endsAt = nil
			box:Hide()
			return
		end
	end
	local secs = math.ceil(left)
	local colour = secs <= 10 and "|cffff4040" or (secs <= 20 and "|cffffd100" or "|cff40d040")
	local popup = Popup()
	-- Without Blizzard's popup on screen, say which battleground it is.
	local time = colour .. Util.FormatSeconds(secs) .. "|r"
	box.text:SetText(not popup and self.name and string.format(L["%s: enter in %s"], self.name, time)
		or string.format(L["Enter in %s"], time))
	box:SetWidth(math.max(140, (box.text:GetStringWidth() or 120) + 24))
	if popup ~= box.anchor then
		box:ClearAllPoints()
		if popup then
			box:SetPoint("TOP", popup, "BOTTOM", 0, -4)
		else
			box:SetPoint("TOP", UIParent, "TOP", 0, -140)
		end
		box.anchor = popup
	end
	box:Show()
end
