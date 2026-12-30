-- CallMap: the text system. Loaded before everything else.
--
-- The code asks for L["English text"]. With no translation the English text
-- itself comes back, so a half finished translation works.
-- enUS.lua lists every text and says how to add a language.
local _, ns = ...

local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

local writer = setmetatable({}, { __newindex = function(_, key, text)
	-- Left empty = not translated yet.
	if type(text) == "string" and text ~= "" then rawset(L, key, text) end
end })

-- For the first line of a language file: the table to fill, or nil when the
-- game runs in another language.
function ns.NewLocale(code)
	if code == (GetLocale and GetLocale() or "enUS") then return writer end
end
