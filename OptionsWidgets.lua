-- CallMap: the settings pages' own controls.
--
-- Why not the game's Settings controls: the settings list reuses its row frames
-- for every page. A row that has shown an addon's setting keeps values written by
-- addon code, and the next game setting drawn in it runs as addon code too. With
-- CallMap's old pages, changing "Status Text" afterwards made the health bars
-- fail on their secret numbers ("execution tainted by 'CallMap'", 2026-12-20;
-- worked out from the Forever UI source). So each page is a frame of our own in
-- our own window, and nothing here uses the game's templates or menus.
local _, ns = ...

local Widgets = {}
ns.OptionsWidgets = Widgets

local MINT = { 0.24, 0.86, 0.77 }
local LABEL_X, CONTROL_X, CONTROL_W, ROW_H = 16, 290, 230, 28

local Page = {}

local function Fill(frame, layer, r, g, b, a)
	local t = frame:CreateTexture(nil, layer)
	t:SetAllPoints()
	t:SetColorTexture(r, g, b, a)
	return t
end

-- A dark box with a thin edge and a mouseover highlight.
local function Box(kind, parent, w, h)
	local f = CreateFrame(kind, nil, parent)
	f:SetSize(w, h)
	Fill(f, "BACKGROUND", 1, 1, 1, 0.22)
	local inner = f:CreateTexture(nil, "BORDER")
	inner:SetPoint("TOPLEFT", 1, -1)
	inner:SetPoint("BOTTOMRIGHT", -1, 1)
	inner:SetColorTexture(0.07, 0.08, 0.10, 1)
	if kind == "Button" then Fill(f, "HIGHLIGHT", 1, 1, 1, 0.10) end
	return f
end

local function Text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font)
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

local function TextButton(parent, w, h, text, onClick)
	local b = Box("Button", parent, w, h)
	b.text = Text(b, "GameFontHighlightSmall", "CENTER")
	b.text:SetPoint("LEFT", 6, 0)
	b.text:SetPoint("RIGHT", -6, 0)
	b.text:SetWordWrap(false)
	b.text:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

Widgets.TextButton = TextButton

local function Tooltip(frame, title, tip)
	if not tip then return end
	frame:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title)
		GameTooltip:AddLine(tip, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A new page. build(page) adds the rows the first time the page is shown.
function Widgets.NewPage(title, build, onError)
	local frame = CreateFrame("Frame")
	frame:Hide()
	local page = setmetatable({ frame = frame, title = title, build = build, y = 0, refreshers = {} }, { __index = Page })
	frame:SetScript("OnShow", function()
		if not page.content then
			page:CreateBody()
			local ok, err = pcall(build, page)
			if not ok and onError then onError(title, err) end
			page.content:SetHeight(page.y + 10)
		end
		page:Refresh()
		page:UpdateScroll()
	end)
	frame:SetScript("OnHide", function() page:CloseList() end)
	return page
end

function Page:CreateBody()
	local frame = self.frame
	local head = Text(frame, "GameFontNormalLarge")
	head:SetPoint("TOPLEFT", LABEL_X, -14)
	head:SetText(self.title)

	local scroll = CreateFrame("ScrollFrame", nil, frame)
	scroll:SetPoint("TOPLEFT", 0, -42)
	scroll:SetPoint("BOTTOMRIGHT", -22, 8)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(600, 1)
	scroll:SetScrollChild(content)

	local bar = CreateFrame("Slider", nil, frame)
	bar:SetOrientation("VERTICAL")
	bar:SetWidth(10)
	bar:SetPoint("TOPRIGHT", -8, -42)
	bar:SetPoint("BOTTOMRIGHT", -8, 8)
	Fill(bar, "BACKGROUND", 1, 1, 1, 0.06)
	local thumb = bar:CreateTexture(nil, "ARTWORK")
	thumb:SetSize(10, 40)
	thumb:SetColorTexture(1, 1, 1, 0.35)
	bar:SetThumbTexture(thumb)
	bar:SetMinMaxValues(0, 0)
	bar:SetValue(0)
	bar:SetScript("OnValueChanged", function(_, v)
		self:CloseList()
		scroll:SetVerticalScroll(v)
	end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(_, delta)
		bar:SetValue(math.max(0, math.min(self.range or 0, bar:GetValue() - delta * ROW_H * 2)))
	end)
	scroll:SetScript("OnSizeChanged", function() self:UpdateScroll() end)
	self.scroll, self.content, self.bar = scroll, content, bar
end

function Page:UpdateScroll()
	if not self.content then return end
	local w, h = self.scroll:GetWidth(), self.scroll:GetHeight()
	if w > 0 then self.content:SetWidth(w) end
	self.range = math.max(0, self.y + 10 - h)
	self.bar:SetMinMaxValues(0, self.range)
	self.bar:SetShown(self.range > 0)
	if self.bar:GetValue() > self.range then self.bar:SetValue(self.range) end
end

-- Puts every control on the page in line with the saved settings.
function Page:Refresh()
	for _, fn in ipairs(self.refreshers) do fn() end
end

function Page:Row(label, tip)
	local row = CreateFrame("Frame", nil, self.content)
	row:SetHeight(ROW_H)
	row:SetPoint("TOPLEFT", 0, -self.y)
	row:SetPoint("RIGHT")
	row:EnableMouse(true)
	self.y = self.y + ROW_H
	local fs = Text(row, "GameFontHighlight")
	fs:SetPoint("LEFT", LABEL_X, 0)
	fs:SetWidth(CONTROL_X - LABEL_X - 10)
	fs:SetWordWrap(false)
	fs:SetText(label)
	Tooltip(row, label, tip)
	return row
end

function Page:Header(text)
	self.y = self.y + 10
	local fs = Text(self.content, "GameFontNormal")
	fs:SetPoint("TOPLEFT", LABEL_X, -self.y)
	fs:SetText(text)
	self.y = self.y + 22
end

function Page:Button(label, buttonText, onClick, tip)
	local row = self:Row(label, tip)
	local b = TextButton(row, CONTROL_W, 22, buttonText, function() onClick() end)
	b:SetPoint("LEFT", CONTROL_X, 0)
	Tooltip(b, label, tip)
end

function Page:Checkbox(label, get, set, tip)
	local row = self:Row(label, tip)
	local b = Box("Button", row, 20, 20)
	b:SetPoint("LEFT", CONTROL_X, 0)
	local mark = b:CreateTexture(nil, "ARTWORK")
	mark:SetPoint("TOPLEFT", 4, -4)
	mark:SetPoint("BOTTOMRIGHT", -4, 4)
	mark:SetColorTexture(MINT[1], MINT[2], MINT[3], 1)
	local function Toggle()
		set(not get())
		self:Refresh()
	end
	b:SetScript("OnClick", Toggle)
	row:SetScript("OnMouseUp", Toggle) -- the label works too
	Tooltip(b, label, tip)
	self.refreshers[#self.refreshers + 1] = function() mark:SetShown(get() and true or false) end
end

-- v on the nearest step, without 0.30000000000000004.
function Widgets.Snap(v, lo, hi, step)
	v = lo + math.floor((v - lo) / step + 0.5) * step
	v = math.max(lo, math.min(hi, v))
	return math.floor(v * 100 + 0.5) / 100
end

function Page:Slider(label, lo, hi, step, get, set, tip)
	local row = self:Row(label, tip)
	local s = CreateFrame("Slider", nil, row)
	s:SetOrientation("HORIZONTAL")
	s:SetSize(CONTROL_W - 48, 18)
	s:SetPoint("LEFT", CONTROL_X + 24, 0)
	s:EnableMouse(true)
	local line = s:CreateTexture(nil, "BACKGROUND")
	line:SetPoint("LEFT")
	line:SetPoint("RIGHT")
	line:SetHeight(4)
	line:SetColorTexture(1, 1, 1, 0.22)
	local thumb = s:CreateTexture(nil, "ARTWORK")
	thumb:SetSize(8, 16)
	thumb:SetColorTexture(MINT[1], MINT[2], MINT[3], 1)
	s:SetThumbTexture(thumb)
	s:SetMinMaxValues(lo, hi)
	s:SetValueStep(step)
	s:SetObeyStepOnDrag(true)
	local value = Text(row, "GameFontHighlightSmall")
	value:SetPoint("LEFT", CONTROL_X + CONTROL_W + 8, 0)

	local syncing = false
	local function Show()
		syncing = true
		s:SetValue(get())
		syncing = false
		value:SetText(tostring(math.floor(get() * 100 + 0.5) / 100))
	end
	local function Change(v)
		v = Widgets.Snap(v, lo, hi, step)
		if v ~= get() then set(v) end
		Show()
	end
	s:SetScript("OnValueChanged", function(_, v) if not syncing then Change(v) end end)
	TextButton(row, 18, 18, "-", function() Change(get() - step) end):SetPoint("LEFT", CONTROL_X, 0)
	TextButton(row, 18, 18, "+", function() Change(get() + step) end):SetPoint("LEFT", CONTROL_X + CONTROL_W - 18, 0)
	Tooltip(s, label, tip)
	self.refreshers[#self.refreshers + 1] = Show
end

-- options: { { value = , text = }, ... } in the order shown.
function Page:Dropdown(label, options, get, set, tip)
	local row = self:Row(label, tip)
	local b
	b = TextButton(row, CONTROL_W, 22, "", function()
		if self.listOwner == b then self:CloseList() return end
		self:OpenList(b, options, get(), function(v)
			set(v)
			self:Refresh()
		end)
	end)
	b:SetPoint("LEFT", CONTROL_X, 0)
	b.text:SetPoint("RIGHT", -20, 0)
	local arrow = Text(b, "GameFontNormalSmall", "RIGHT")
	arrow:SetPoint("RIGHT", -8, 0)
	arrow:SetText("v")
	Tooltip(b, label, tip)
	self.refreshers[#self.refreshers + 1] = function()
		local current = get()
		local shown = tostring(current)
		for _, o in ipairs(options) do if o.value == current then shown = o.text end end
		b.text:SetText(shown)
	end
end

-- The open list of a dropdown. One per page; a click anywhere else closes it.
function Page:OpenList(owner, options, current, onPick)
	local catcher = self.catcher
	if not catcher then
		catcher = CreateFrame("Button", nil, self.frame)
		catcher:SetFrameStrata("FULLSCREEN_DIALOG")
		catcher:SetAllPoints(UIParent)
		catcher:SetScript("OnClick", function() self:CloseList() end)
		catcher:EnableMouseWheel(true)
		catcher:SetScript("OnMouseWheel", function() self:CloseList() end)
		self.catcher = catcher
		self.list = Box("Frame", catcher, CONTROL_W, 10)
		self.list:EnableMouse(true)
		self.list:SetClampedToScreen(true)
		self.items = {}
	end
	for i, o in ipairs(options) do
		local item = self.items[i]
		if not item then
			item = CreateFrame("Button", nil, self.list)
			item:SetSize(CONTROL_W - 4, 20)
			item:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
			Fill(item, "HIGHLIGHT", 1, 1, 1, 0.12)
			item.text = Text(item, "GameFontHighlightSmall")
			item.text:SetPoint("LEFT", 6, 0)
			item.text:SetPoint("RIGHT", -6, 0)
			item.text:SetWordWrap(false)
			self.items[i] = item
		end
		item.text:SetText(o.text)
		if o.value == current then
			item.text:SetTextColor(MINT[1], MINT[2], MINT[3])
		else
			item.text:SetTextColor(1, 1, 1)
		end
		item:SetScript("OnClick", function()
			self:CloseList()
			onPick(o.value)
		end)
		item:Show()
	end
	for i = #options + 1, #self.items do self.items[i]:Hide() end
	self.list:SetHeight(#options * 20 + 4)
	self.list:ClearAllPoints()
	self.list:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
	self.listOwner = owner
	catcher:Show()
end

function Page:CloseList()
	self.listOwner = nil
	if self.catcher then self.catcher:Hide() end
end
