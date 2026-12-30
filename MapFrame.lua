-- CallMap: the map window.
-- Layout: title bar (drag, zoom -/+, lock, close) > map viewport > status line.
-- The viewport clips a "canvas" frame that holds the map tiles at their native
-- size (layerWidth x layerHeight). Zoom is canvas:SetScale(), pan is the
-- canvas anchor offset. Teammates are drawn on the canvas (they scale with it);
-- objective markers live on an unscaled overlay so they keep a fixed screen size.
local _, ns = ...
local L = ns.L

-- How your spot was found, for the title bar tooltip.
local SOURCES = { position = L["position"], subzone = L["area name"], manual = L["picked by hand"], demo = L["preview"] }
local Util, Config = ns.Util, ns.Config

local MapFrame = {}
ns.MapFrame = MapFrame

local TITLE_H, STATUS_H, PAD = 20, 16, 4
local MIN_ZOOM, MAX_ZOOM, ZOOM_STEP = 1, 4, 0.25
local MIN_W, MIN_H, MAX_W, MAX_H = 200, 160, 1000, 800

-- In combat, while map clicks are set up (MapClicks.lua), the view stays put:
-- the secure click areas were placed before combat and can't follow it.
local function Frozen()
	if ns.MapClicks and ns.MapClicks:Frozen() then
		ns.MapClicks:FrozenNotice()
		return true
	end
	return false
end

local function SolidTexture(parent, layer, r, g, b, a)
	local t = parent:CreateTexture(nil, layer)
	t:SetColorTexture(r, g, b, a)
	return t
end

local function TextButton(parent, label, tooltip, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(18, 16)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	ns.Util.Text(b.text, 0)
	local hl = SolidTexture(b, "HIGHLIGHT", 1, 1, 1, 0.15)
	hl:SetAllPoints()
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(type(tooltip) == "function" and tooltip() or tooltip)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

-- Moving the window -------------------------------------------------------------
-- The title bar, the base text on it, the window's edges and Alt+drag on the
-- map all move the window. A locked window says so instead of ignoring the drag.
function MapFrame:StartMove()
	local f = self.frame
	if not f or self.moving then return end
	if ns.db.window.locked then
		if ns.Callouts and ns.Callouts.Flash then
			ns.Callouts:Flash(L["Window is locked. Click L in the title bar to unlock it."], { 0.75, 0.75, 0.75 })
		end
		return
	end
	if Frozen() then return end
	local left, top = f:GetLeft(), f:GetTop()
	if not (left and top) then return end
	-- The addon moves the window itself instead of StartMoving: the client
	-- re-anchored it at drag start and it jumped (Skeide, 2026-12-04). Here the
	-- anchor stays the saved TOPLEFT and only follows the cursor's movement.
	local s = f:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	self.moving = { cx / s, cy / s, left, top }
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	if not self.mover then
		self.mover = CreateFrame("Frame")
		self.mover:SetScript("OnUpdate", function() MapFrame:FollowCursor() end)
	end
	self.mover:Show()
end

function MapFrame:FollowCursor()
	local m, f = self.moving, self.frame
	if not m then self.mover:Hide() return end
	if not IsMouseButtonDown("LeftButton") then self:StopMove() return end
	local s = f:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	local x, y = m[3] + cx / s - m[1], m[4] + cy / s - m[2]
	-- Keep the window on the screen.
	local sw = UIParent:GetWidth() * UIParent:GetEffectiveScale() / s
	local sh = UIParent:GetHeight() * UIParent:GetEffectiveScale() / s
	x = Util.Clamp(x, 0, math.max(0, sw - f:GetWidth()))
	y = Util.Clamp(y, math.min(f:GetHeight(), sh), sh)
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

function MapFrame:StopMove()
	if not self.moving then return end
	self.moving = nil
	if self.mover then self.mover:Hide() end
	self.movedAt = GetTime()
	self:SavePosition()
end

function MapFrame:DragHandle(region)
	region:RegisterForDrag("LeftButton")
	region:SetScript("OnDragStart", function() MapFrame:StartMove() end)
	region:SetScript("OnDragStop", function() MapFrame:StopMove() end)
end

function MapFrame:Create()
	if self.frame then return self.frame end
	local db = ns.db.window

	local f = CreateFrame("Frame", "CallMapMapFrame", UIParent)
	self.frame = f
	f:SetFrameStrata("MEDIUM")
	-- Not toplevel: raising the window on click would put it above the secure
	-- callout bar (a separate frame), hiding the buttons. See Callouts:Sync.
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	-- The addon saves the position itself; keep the client's layout cache out of
	-- it, which otherwise re-places the window on reload (it landed top-left).
	if f.SetDontSavePosition then f:SetDontSavePosition(true) end
	f:SetResizable(true)
	if f.SetResizeBounds then
		f:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
	end
	f:SetSize(db.width, db.height)
	f:Hide()

	local bg = SolidTexture(f, "BACKGROUND", 0.05, 0.06, 0.08, 0.92)
	bg:SetAllPoints()
	-- 1px border
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local t = SolidTexture(f, "BORDER", 0.25, 0.27, 0.32, 1)
		if side == "TOP" or side == "BOTTOM" then
			t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(1)
		else
			t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(1)
		end
	end

	-- Title bar: drag handle.
	local title = CreateFrame("Frame", nil, f)
	title:SetPoint("TOPLEFT", 1, -1)
	title:SetPoint("TOPRIGHT", -1, -1)
	title:SetHeight(TITLE_H)
	SolidTexture(title, "ARTWORK", 0.10, 0.12, 0.16, 1):SetAllPoints()
	title:EnableMouse(true)
	MapFrame:DragHandle(title)
	-- The window's own edges and the status line move it too.
	f:EnableMouse(true)
	MapFrame:DragHandle(f)
	title:SetScript("OnEnter", function(t)
		if not (ns.Score and ns.Score.cfg) then return end
		GameTooltip:SetOwner(t, "ANCHOR_TOP")
		GameTooltip:SetText(L["Estimated result"])
		ns.Score:Tooltip(GameTooltip)
		GameTooltip:Show()
	end)
	title:SetScript("OnLeave", GameTooltip_Hide)
	f.title = title

	local label = title:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("LEFT", 6, 0)
	label:SetText("CallMap")
	ns.Util.Text(label, -1)
	f.titleText = label

	-- Detected / selected base, right side of the title bar.
	local baseText = title:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	baseText:SetJustifyH("RIGHT")
	baseText:SetWordWrap(false)
	ns.Util.Text(baseText, -1)
	f.baseText = baseText

	local close = TextButton(title, "x", L["Close (|cffffffff/cm show|r to reopen)"], function()
		if Frozen() then return end -- the click areas would stay on screen, invisible
		MapFrame:SetShown(false, true)
	end)
	close:SetPoint("RIGHT", -2, 0)
	local lock = TextButton(title, "L", function() return ns.db.window.locked and L["Unlock window"] or L["Lock window"] end,
		function() MapFrame:SetLocked(not ns.db.window.locked) end)
	lock:SetPoint("RIGHT", close, "LEFT", -2, 0)
	f.lockButton = lock
	local zoomIn = TextButton(title, "+", L["Zoom in (or mouse wheel on the map)"], function() MapFrame:ZoomBy(ZOOM_STEP) end)
	zoomIn:SetPoint("RIGHT", lock, "LEFT", -4, 0)
	local zoomOut = TextButton(title, "-", L["Zoom out"], function() MapFrame:ZoomBy(-ZOOM_STEP) end)
	zoomOut:SetPoint("RIGHT", zoomIn, "LEFT", -2, 0)
	baseText:SetPoint("RIGHT", zoomOut, "LEFT", -6, 0)
	baseText:SetPoint("LEFT", label, "RIGHT", 8, 0)
	-- Click the base/area text: pick where you are from a list (manual fallback).
	local baseButton = CreateFrame("Button", nil, title)
	baseButton:SetAllPoints(baseText)
	baseButton:RegisterForClicks("LeftButtonUp")
	MapFrame:DragHandle(baseButton) -- it covers most of the title bar; a click still opens the list
	baseButton:SetScript("OnClick", function(btn)
		if MapFrame.movedAt and GetTime() - MapFrame.movedAt < 0.3 then return end -- end of a drag, not a click
		if ns.BaseDetector then ns.BaseDetector:OpenMenu(btn) end
	end)
	baseButton:SetScript("OnEnter", function(btn)
		GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Where you are"])
		local _, source = ns.BaseDetector:Shown()
		if source then GameTooltip:AddLine(string.format(L["From: %s"], SOURCES[source] or source), 0.7, 0.7, 0.7) end
		GameTooltip:AddLine(L["Click to pick it by hand"], 0.5, 0.8, 1)
		GameTooltip:Show()
	end)
	baseButton:SetScript("OnLeave", GameTooltip_Hide)
	f.baseButton = baseButton

	-- Status line for notices ("positions unavailable", teammate count ...).
	-- Light grey, not the disabled grey: it carries useful notices.
	local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	status:SetTextColor(0.85, 0.85, 0.85)
	ns.Util.Text(status, -1)
	status:SetPoint("BOTTOMLEFT", PAD + 2, 3)
	status:SetPoint("BOTTOMRIGHT", -18, 3)
	status:SetJustifyH("LEFT")
	status:SetWordWrap(false)
	f.status = status

	-- Viewport (clips the canvas).
	local vp = CreateFrame("Frame", nil, f)
	vp:SetPoint("TOPLEFT", PAD, -(TITLE_H + PAD))
	vp:SetPoint("BOTTOMRIGHT", -PAD, STATUS_H + 2)

	-- Callout bar area between the map and the status line (filled by Callouts.lua).
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("BOTTOMLEFT", PAD, STATUS_H + 2)
	bar:SetPoint("BOTTOMRIGHT", -PAD, STATUS_H + 2)
	bar:SetHeight(1)
	bar:Hide()
	self.bar = bar
	vp:SetClipsChildren(true)
	vp:EnableMouse(true)
	vp:EnableMouseWheel(true)
	SolidTexture(vp, "BACKGROUND", 0, 0, 0, 0.6):SetAllPoints()
	self.viewport = vp

	local canvas = CreateFrame("Frame", nil, vp)
	canvas:SetPoint("TOPLEFT")
	canvas:SetSize(1, 1)
	self.canvas = canvas
	self.tiles = {}

	-- Unscaled overlay for objective markers, above the map art.
	local overlay = CreateFrame("Frame", nil, vp)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(canvas:GetFrameLevel() + 2) -- teammates (canvas + 10) draw above bases
	self.overlay = overlay

	-- Unscaled overlay for teammate names/portraits, above the teammate markers (canvas + 10).
	local unitOverlay = CreateFrame("Frame", nil, vp)
	unitOverlay:SetAllPoints()
	unitOverlay:SetFrameLevel(canvas:GetFrameLevel() + 14)
	self.unitOverlay = unitOverlay

	-- Placeholder text when there is no map.
	local empty = vp:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	empty:SetPoint("CENTER")
	empty:SetWidth(220)
	empty:SetText(L["No battleground map"])
	self.emptyText = empty

	-- Zoom with the mouse wheel, centred on the cursor.
	vp:SetScript("OnMouseWheel", function(_, delta) MapFrame:ZoomBy(delta * ZOOM_STEP, true) end)
	-- Drag to pan when zoomed in.
	-- Alt + drag moves the window instead.
	vp:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" and IsAltKeyDown() then
			MapFrame:StartMove()
		elseif button == "LeftButton" and MapFrame.zoom > MIN_ZOOM and not (ns.MapClicks and ns.MapClicks:Frozen()) then
			MapFrame.dragging = { MapFrame:CursorInViewport() }
			MapFrame.dragging[3], MapFrame.dragging[4] = MapFrame.panX, MapFrame.panY
		end
	end)
	vp:SetScript("OnMouseUp", function()
		MapFrame.dragging = nil
		MapFrame:StopMove()
	end)
	vp:SetScript("OnUpdate", function()
		local d = MapFrame.dragging
		if d then
			if not IsMouseButtonDown("LeftButton") then MapFrame.dragging = nil return end
			local cx, cy = MapFrame:CursorInViewport()
			MapFrame:SetPan(d[3] + (cx - d[1]), d[4] + (cy - d[2]))
		end
	end)

	-- Resize grip.
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function()
		if not ns.db.window.locked and not Frozen() then f:StartSizing("BOTTOMRIGHT") end
	end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing()
		MapFrame:SavePosition()
	end)
	f.grip = grip

	f:SetScript("OnSizeChanged", function(_, w, h)
		ns.db.window.width, ns.db.window.height = math.floor(w + 0.5), math.floor(h + 0.5)
		MapFrame:Layout()
	end)

	self.zoom = Util.Clamp(db.zoom or 1, MIN_ZOOM, MAX_ZOOM)
	self.panX, self.panY = 0, 0
	if not db.rememberPosition then db.point = nil end
	self:RestorePosition()
	self:SetLocked(db.locked)
	self:ApplySettings()
	return f
end

-- Per-battleground window ------------------------------------------------------

-- Size and zoom are kept per battleground (pan per map, see SetMap). The
-- current one lives in db.window.width/height/zoom; switching battlegrounds
-- stores it under the old key and loads the new one, or the map's default.
function MapFrame:UseView(cfg)
	local w = ns.db.window
	local key = cfg and cfg.id or "default"
	w.views = w.views or {}
	-- Before 0.6.20 there was one size for everything: it becomes Arathi Basin's.
	-- A fresh install still has the plain default size, which is not anyone's
	-- Arathi Basin layout: it stays "default", so Arathi Basin gets its own.
	if not w.viewKey then
		local d = Config.DEFAULTS.window
		local fresh = next(w.views) == nil and w.width == d.width and w.height == d.height
		w.viewKey = fresh and "default" or "ArathiBasin"
	end
	if key == w.viewKey then return end
	w.views[w.viewKey] = { width = w.width, height = w.height, zoom = w.zoom }
	local v = w.views[key] or (cfg and cfg.window) or {}
	local d = Config.DEFAULTS.window
	w.width, w.height, w.zoom = v.width or d.width, v.height or d.height, v.zoom or 1
	w.viewKey = key
	if self.frame then
		self:StopMove()
		self:RestorePosition() -- this battleground's spot and size
		self.mapW = nil -- re-lay out the map at the new size and zoom
	end
end

-- Window position -----------------------------------------------------------

-- Saved between sessions only when "Remember window position" is on.
-- Stored as the window's top-left corner on the screen (in the window's own
-- scale), which does not depend on how the client anchored it while dragging.
function MapFrame:SavePosition()
	local f = self.frame
	if f.SetUserPlaced and f.IsUserPlaced and f:IsUserPlaced() then f:SetUserPlaced(false) end
	local left, top = f:GetLeft(), f:GetTop()
	if not (left and top) then return end
	-- [5] is the width it had, so a window of another size can keep the same
	-- right edge when it was nearer the right side of the screen.
	local p = { "TOPLEFT", "BOTTOMLEFT", math.floor(left + 0.5), math.floor(top + 0.5), math.floor((f:GetWidth() or 0) + 0.5) }
	local w = ns.db.window
	local key = w.viewKey or "default"
	-- Each battleground keeps its own spot (w.positions); w.point is the last
	-- one dragged, used for a battleground that has none yet.
	self.sessionPoint = p
	self.sessionPoints = self.sessionPoints or {}
	self.sessionPoints[key] = p
	if w.rememberPosition then
		w.point = p
		w.positions = w.positions or {}
		w.positions[key] = p
	else
		w.point = nil
	end
end

-- The spot for the current battleground, else the last one dragged anywhere.
function MapFrame:SavedPoint()
	local w = ns.db.window
	local key = w.viewKey or "default"
	return (w.rememberPosition and w.positions and w.positions[key])
		or (self.sessionPoints and self.sessionPoints[key])
		or w.point or self.sessionPoint
end

-- Window scale, transparency, map transparency and zoom from settings.
function MapFrame:ApplySettings()
	local f, w = self.frame, ns.db.window
	if not f then return end
	self:SetLocked(w.locked) -- the L and the resize corner follow the setting
	local scale = Util.Clamp(w.scale or 1, 0.5, 2)
	if f:GetScale() ~= scale then
		f:SetScale(scale)
		self:RestorePosition() -- saved offsets are in the window's scale
	end
	f:SetAlpha(Util.Clamp(w.alpha or 1, 0.2, 1))
	local art = Util.Clamp(ns.db.map.artAlpha or 1, 0.1, 1)
	for _, t in ipairs(self.tiles or {}) do t:SetAlpha(art) end
	for _, t in ipairs(self.explored or {}) do t:SetAlpha(art) end
	local z = Util.Clamp(w.zoom or 1, MIN_ZOOM, MAX_ZOOM)
	if self.mapW and z ~= self.zoom then
		self:ZoomBy(z - self.zoom)
	else
		self.zoom = z
	end
end

-- Settings > Window > Move window: show it, unlock it, and point at the title bar.
function MapFrame:StartMoveHint()
	self:SetShown(true, true)
	self:SetLocked(false)
	local t = self.frame.title
	if not t.hint then
		t.hint = t:CreateTexture(nil, "OVERLAY")
		t.hint:SetAllPoints()
		t.hint:SetColorTexture(1, 0.82, 0, 0.35)
	end
	t.hint:Show()
	C_Timer.After(3, function() t.hint:Hide() end)
	if ns.Util then ns.Util.Print(L["drag the highlighted title bar to move the map"]) end
end

function MapFrame:RestorePosition()
	local f, p = self.frame, self:SavedPoint()
	local width = ns.db.window.width
	f:ClearAllPoints()
	if p then
		local x = p[3]
		-- A spot saved at another width (another battleground's window, or before
		-- a resize): keep the edge that was nearer the screen side. A window kept
		-- at the right no longer runs off the screen and gets pushed against it.
		local was = tonumber(p[5])
		if was and was > 0 and was ~= width then
			local sw = UIParent:GetWidth() * UIParent:GetEffectiveScale() / f:GetEffectiveScale()
			if sw - (x + was) < x then x = x + was - width end
		end
		f:SetPoint(p[1], UIParent, p[2], x, p[4])
	else
		f:SetPoint("RIGHT", UIParent, "RIGHT", -60, 60)
	end
	f:SetSize(ns.db.window.width, ns.db.window.height)
end

function MapFrame:SetLocked(locked)
	ns.db.window.locked = locked and true or false
	if not self.frame then return end
	self.frame.grip:SetShown(not locked)
	self.frame.lockButton.text:SetTextColor(locked and 1 or 0.6, locked and 0.82 or 0.6, locked and 0 or 0.6)
end

-- userAction = true when the player closed/opened it by hand (remembered).
function MapFrame:SetShown(show, userAction)
	self:Create()
	if userAction then ns.db.window.shown = show and true or false end
	self.frame:SetShown(show)
	if show then self:Layout() elseif ns.Core then ns.Core:EndPreview() end
end

function MapFrame:IsShown()
	return self.frame and self.frame:IsShown()
end

function MapFrame:SetStatus(text)
	if self.frame then self.frame.status:SetText(text or "") end
end

-- Reserves `height` pixels under the map for the callout bar (0 = none).
function MapFrame:SetBarHeight(height)
	self:Create()
	local vp = self.viewport
	vp:ClearAllPoints()
	vp:SetPoint("TOPLEFT", PAD, -(TITLE_H + PAD))
	if height and height > 0 then
		self.bar:SetHeight(height)
		self.bar:Show()
		vp:SetPoint("BOTTOMRIGHT", -PAD, STATUS_H + 2 + height + PAD)
	else
		self.bar:Hide()
		vp:SetPoint("BOTTOMRIGHT", -PAD, STATUS_H + 2)
	end
	if self.frame.SetResizeBounds then
		self.frame:SetResizeBounds(MIN_W, MIN_H + (height or 0), MAX_W, MAX_H)
	end
	self:Layout()
end

function MapFrame:SetBaseText(text)
	if self.frame then self.frame.baseText:SetText(text or "") end
end

function MapFrame:SetTitle(text)
	if self.frame then self.frame.titleText:SetText(text or "CallMap") end
end

-- Map art ---------------------------------------------------------------------

-- Builds the map tiles for mapID (layer 1). Returns true when art exists.
function MapFrame:SetMap(mapID)
	self:Create()
	if self.mapID == mapID and self.mapW then return true end
	for _, t in ipairs(self.tiles) do t:Hide() end
	for _, t in ipairs(self.explored or {}) do t:Hide() end
	self.mapID, self.mapW, self.mapH = mapID, nil, nil
	self.zoom = Util.Clamp(ns.db.window.zoom or 1, MIN_ZOOM, MAX_ZOOM)
	self.panX, self.panY = 0, 0
	-- Where you had the view on this map (its centre, 0-1). Applied by Layout once
	-- the map's size is known; without it a zoomed map opened at its top-left corner.
	local centers = ns.db.window.centers
	local c = mapID and centers and centers[mapID]
	self.pendingCenter = c and { c[1], c[2] } or { 0.5, 0.5 }

	local layers = mapID and C_Map.GetMapArtLayers(mapID)
	local layer = layers and layers[1]
	local textures = layer and C_Map.GetMapArtLayerTextures(mapID, 1)
	if not (layer and textures) then
		self.emptyText:Show()
		self:Layout()
		return false
	end
	self.emptyText:Hide()

	local W, H = layer.layerWidth, layer.layerHeight
	local tw, th = layer.tileWidth, layer.tileHeight
	local cols, rows = math.ceil(W / tw), math.ceil(H / th)
	self.mapW, self.mapH = W, H
	self.canvas:SetSize(W, H)

	-- Same tile order as Blizzard's MapCanvasDetailLayer: index = (row-1)*cols + col.
	local i = 0
	for row = 1, rows do
		for col = 1, cols do
			i = i + 1
			local tile = self.tiles[i]
			if not tile then
				tile = self.canvas:CreateTexture(nil, "BACKGROUND", nil, -7)
				self.tiles[i] = tile
			end
			tile:SetTexture(textures[(row - 1) * cols + col], nil, nil, "TRILINEAR")
			tile:SetSize(tw, th)
			tile:ClearAllPoints()
			tile:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", (col - 1) * tw, -(row - 1) * th)
			tile:SetAlpha(Util.Clamp(ns.db.map.artAlpha or 1, 0.1, 1))
			tile:Show()
		end
	end
	self:DrawExplored(mapID)
	self:Layout()
	return true
end

-- Some maps (Alterac Valley) are a bare base picture with the detail painted on
-- as "explored area" overlays, like the zone maps. Without them the map looks
-- undiscovered. Each overlay comes in 256 px pieces placed from its offset; a
-- piece at the right or bottom edge is narrower, and its file is the next power
-- of two wide, so only part of that file is shown.
-- (Facts from the client's C_MapExplorationInfo data; drawn our own way.)
local PIECE = 256
local function FileSize(px)
	local size = 16
	while size < px and size < PIECE do size = size * 2 end
	return size
end

-- The client's explored overlays, plus the ones the battleground's config knows
-- (mapDetail) that it left out: it gives none for areas the character has not
-- explored, and none were drawn in the preview (2026-12-20).
function MapFrame:DetailOverlays(mapID)
	local list, have = {}, {}
	local api = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
	local ok, seen
	if api then ok, seen = pcall(api, mapID) end
	if ok and type(seen) == "table" then
		for _, info in ipairs(seen) do
			list[#list + 1] = info
			local first = info.fileDataIDs and info.fileDataIDs[1]
			if first then have[first] = true end
		end
	end
	for _, cfg in ipairs(ns.MapConfig.list) do
		for _, info in ipairs(cfg.mapDetail and cfg.mapDetail[mapID] or {}) do
			if not have[info.fileDataIDs[1]] then list[#list + 1] = info end
		end
	end
	return list
end

function MapFrame:DrawExplored(mapID)
	self.explored = self.explored or {}
	for _, t in ipairs(self.explored) do t:Hide() end
	if not mapID then return end
	local list = self:DetailOverlays(mapID)
	local alpha = Util.Clamp(ns.db.map.artAlpha or 1, 0.1, 1)
	local n = 0
	for _, info in ipairs(list) do
		local files = info.fileDataIDs
		-- Hover-only overlays are highlights, not map detail.
		if files and not info.isShownByMouseOver and info.textureWidth and info.textureHeight then
			local wide = math.ceil(info.textureWidth / PIECE)
			local tall = math.ceil(info.textureHeight / PIECE)
			for row = 1, tall do
				local h = math.min(PIECE, info.textureHeight - (row - 1) * PIECE)
				for col = 1, wide do
					local w = math.min(PIECE, info.textureWidth - (col - 1) * PIECE)
					local file = files[(row - 1) * wide + col]
					if file and w > 0 and h > 0 then
						n = n + 1
						local t = self.explored[n]
						if not t then
							t = self.canvas:CreateTexture(nil, "BACKGROUND", nil, -6)
							self.explored[n] = t
						end
						t:SetTexture(file, nil, nil, "TRILINEAR")
						t:SetTexCoord(0, w / FileSize(w), 0, h / FileSize(h))
						t:SetSize(w, h)
						t:ClearAllPoints()
						t:SetPoint("TOPLEFT", self.canvas, "TOPLEFT",
							(info.offsetX or 0) + (col - 1) * PIECE, -((info.offsetY or 0) + (row - 1) * PIECE))
						t:SetAlpha(alpha)
						t:Show()
					end
				end
			end
		end
	end
end

-- Zoom / pan / layout -----------------------------------------------------------

function MapFrame:CursorInViewport()
	local vp = self.viewport
	local x, y = GetCursorPosition()
	local s = vp:GetEffectiveScale()
	return x / s - (vp:GetLeft() or 0), (vp:GetTop() or 0) - y / s
end

function MapFrame:GetScale()
	return self.scale or 1
end

-- Clamps and applies pan (viewport pixels, top-left origin, y down).
function MapFrame:SetPan(px, py)
	local vw, vh = self.viewport:GetSize()
	local s = self:GetScale()
	local mw, mh = (self.mapW or 0) * s, (self.mapH or 0) * s
	if mw <= vw then px = (vw - mw) / 2 else px = Util.Clamp(px, vw - mw, 0) end
	if mh <= vh then py = (vh - mh) / 2 else py = Util.Clamp(py, vh - mh, 0) end
	self.panX, self.panY = px, py
	-- Remember the view centre for this map (normalized), so a reload or the next
	-- match shows the same part of the map.
	if self.mapW and self.mapID and mw > 0 and mh > 0 and not self.pendingCenter then
		local w = ns.db.window
		w.centers = w.centers or {}
		w.centers[self.mapID] = { (vw / 2 - px) / mw, (vh / 2 - py) / mh }
	end
	-- Anchor offsets are in the canvas's own (scaled) units.
	self.canvas:ClearAllPoints()
	self.canvas:SetPoint("TOPLEFT", self.viewport, "TOPLEFT", px / s, -py / s)
	if ns.Objectives then ns.Objectives:Reposition() end
	if ns.Units then ns.Units:Reposition() end
end

function MapFrame:ZoomBy(delta, atCursor)
	if not self.mapW then return end
	if Frozen() then return end
	local old = self.zoom
	self.zoom = Util.Clamp(self.zoom + delta, MIN_ZOOM, MAX_ZOOM)
	ns.db.window.zoom = self.zoom
	if self.zoom == old then return end
	local vw, vh = self.viewport:GetSize()
	local cx, cy = vw / 2, vh / 2
	if atCursor then cx, cy = self:CursorInViewport() end
	local oldScale = self:GetScale()
	local mx, my = (cx - self.panX) / oldScale, (cy - self.panY) / oldScale -- map point under cursor
	self:Layout(true)
	local s = self:GetScale()
	self:SetPan(cx - mx * s, cy - my * s)
end

-- Recomputes the fit scale after a resize/zoom and tells the layers.
function MapFrame:Layout(keepPan)
	if not self.frame or not self.mapW then
		if ns.Objectives then ns.Objectives:Reposition() end
		return
	end
	local vw, vh = self.viewport:GetSize()
	if vw <= 0 or vh <= 0 then return end
	local fit = math.min(vw / self.mapW, vh / self.mapH)
	self.scale = fit * self.zoom
	self.canvas:SetScale(self.scale)
	local c = self.pendingCenter
	if c then
		self.pendingCenter = nil
		local mw, mh = self.mapW * self.scale, self.mapH * self.scale
		self:SetPan(vw / 2 - c[1] * mw, vh / 2 - c[2] * mh)
	elseif not keepPan then
		self:SetPan(self.panX, self.panY)
	end
	if ns.Units then ns.Units:OnCanvasScaleChanged(self.scale) end
	if keepPan then return end
	if ns.Objectives then ns.Objectives:Reposition() end
end

-- Normalized map coordinate -> viewport pixel offset (top-left origin, y down).
function MapFrame:NormToViewport(nx, ny)
	local s = self:GetScale()
	return self.panX + nx * (self.mapW or 0) * s, self.panY + ny * (self.mapH or 0) * s
end
