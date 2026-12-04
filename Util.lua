-- CallMap: shared helpers.
-- Everything that touches values which may be "secret" on the Midnight-based
-- Forever client goes through these helpers, so a restricted value never
-- reaches string formatting, comparisons or a widget setter.

local ADDON_NAME, ns = ...
ns.name = ADDON_NAME

local Util = {}
ns.Util = Util

local issecretvalue = issecretvalue -- nil on clients without secret values

-- Readable text ----------------------------------------------------------------
-- Every addon text registers here with a size relative to the "Text size"
-- setting (General) and an optional outline, so one setting scales them all.
local texts = setmetatable({}, { __mode = "k" })

-- Names come in every alphabet (Cyrillic, Korean, Chinese). SetFont with one
-- file would drop the game's per-alphabet fallbacks and draw boxes, so each
-- size becomes a font family with one file per alphabet: the base font's own
-- choice where the client says, else the game's standard file for it.
local ALPHABETS = {
	{ "roman", "Fonts\\FRIZQT__.TTF" },
	{ "russian", "Fonts\\FRIZQT___CYR.TTF" },
	{ "korean", "Fonts\\2002.TTF" },
	{ "simplifiedchinese", "Fonts\\ARKai_T.ttf" },
	{ "traditionalchinese", "Fonts\\blei00d.TTF" },
}
local families = {}

local function AlphabetFile(obj, alphabet, fallback)
	if obj and obj.GetFontObjectForAlphabet then
		local ok, member = pcall(obj.GetFontObjectForAlphabet, obj, alphabet)
		if ok and member and member.GetFont then
			local file = member:GetFont()
			if type(file) == "string" and file ~= "" then return file end
		end
	end
	return fallback
end

local function Family(e, size)
	if not CreateFontFamily then return nil end
	local flags = e.outline and "OUTLINE" or ""
	local key = (e.objName or "base") .. "_" .. (e.file or ""):gsub("%W", "") .. "_" .. size .. "_" .. flags
	if families[key] ~= nil then return families[key] or nil end
	local members = {}
	for i, a in ipairs(ALPHABETS) do
		local file = AlphabetFile(e.obj, a[1], a[2])
		-- Roman keeps the file this text was styled with (the addon's look).
		if a[1] == "roman" and e.file then file = e.file end
		members[i] = { alphabet = a[1], file = file, height = size, flags = flags }
	end
	local ok, fam = pcall(CreateFontFamily, "CallMapFont_" .. key, members)
	families[key] = ok and fam or false
	return ok and fam or nil
end

local function StyleText(fs, e)
	local base = ns.db and ns.db.window and ns.db.window.textSize or 12
	local size = math.max(7, base + e.delta)
	local fam = Family(e, size)
	if fam then
		fs:SetFontObject(fam)
	elseif e.file then
		fs:SetFont(e.file, size, e.outline and "OUTLINE" or "")
	end
	if e.outline then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 1) end
end

-- delta: points relative to the setting. outline: draw a dark outline.
function Util.Text(fs, delta, outline)
	local file = fs.GetFont and fs:GetFont()
	if type(file) ~= "string" then file = STANDARD_TEXT_FONT end
	local obj = fs.GetFontObject and fs:GetFontObject()
	local objName = obj and obj.GetName and obj:GetName()
	local e = { delta = delta or 0, outline = outline, file = file, obj = obj, objName = objName }
	texts[fs] = e
	StyleText(fs, e)
	return fs
end

function Util.ApplyText()
	for fs, e in pairs(texts) do StyleText(fs, e) end
end

-- True when the client says the value is secret (unreadable by addons).
function Util.IsSecret(v)
	return issecretvalue ~= nil and v ~= nil and issecretvalue(v) or false
end

-- Returns v when it is a plain readable value, otherwise nil.
function Util.Plain(v)
	if Util.IsSecret(v) then return nil end
	return v
end

-- pcall wrapper that returns ok plus all results.
function Util.Try(fn, ...)
	return pcall(fn, ...)
end

-- Clamp a number into [lo, hi].
function Util.Clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

-- "#4C9AFF" -> r, g, b (0..1)
function Util.HexToRGB(hex)
	hex = tostring(hex or ""):gsub("#", "")
	if #hex ~= 6 then return nil end
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)
	if not (r and g and b) then return nil end
	return r / 255, g / 255, b / 255
end

-- Copies keys from src that are missing in dst (recursive). Used for saved-variable defaults.
function Util.MergeDefaults(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			Util.MergeDefaults(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

function Util.Print(...)
	local msg = "|cff4c9affCallMap|r:"
	for i = 1, select("#", ...) do
		msg = msg .. " " .. tostring((select(i, ...)))
	end
	DEFAULT_CHAT_FRAME:AddMessage(msg)
end

-- Format seconds as m:ss.
function Util.FormatSeconds(s)
	s = math.max(0, math.floor(s + 0.5))
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

-- Registers an event only if this client knows it (Forever lacks some retail events).
-- Returns true when registered.
function Util.SafeRegister(frame, event)
	if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then
		return false
	end
	return (pcall(frame.RegisterEvent, frame, event))
end

-- Combat lockdown: secure buttons can't be changed, moved, shown or hidden.
function Util.InCombat()
	return InCombatLockdown ~= nil and InCombatLockdown() == true
end

-- Runs fn now, or once combat ends (latest fn per key wins).
local afterCombat, afterFrame = {}, nil
function Util.AfterCombat(key, fn)
	if not Util.InCombat() then return fn() end
	afterCombat[key] = fn
	if not afterFrame then
		afterFrame = CreateFrame("Frame")
		afterFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
		afterFrame:SetScript("OnEvent", function()
			local list = afterCombat
			afterCombat = {}
			for _, f in pairs(list) do pcall(f) end
		end)
	end
end
