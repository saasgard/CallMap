-- CallMap config: Warsong Gulch (capture the flag, no bases).
--
-- What the client gives addons here (Forever 1.60.1 UI source):
--   * Flag positions: GetNumBattlefieldFlagPositions() and
--     C_PvP.GetBattlefieldFlagPosition(index, uiMapID) -> x, y, flag texture.
--     Blizzard's own battlefield map draws flags from exactly these calls.
--   * Flag events: CHAT_MSG_BG_SYSTEM_ALLIANCE / _HORDE / _NEUTRAL, the
--     "flag was picked up by ..." lines every player sees in chat.
-- There are no capture points, so instead of base markers this battleground has
-- three callout AREAS, recognised from the client's own subzone text:
-- the two flag rooms and the middle (blank subzone between them).
-- UNTESTED ON FOREVER: the subzone names. If your area shows as "unknown",
-- pick it once from the area menu (click the area text in the title bar) and
-- the subzone text is learned as an alias.
local _, ns = ...
local L = ns.L

ns.MapConfig.Register({
	id = "WarsongGulch",
	short = "wsg",
	title = L["Warsong Gulch"],
	kind = "flags",
	flagRespawn = 12, -- seconds after a capture before both flags are back (Capping)
	window = { width = 240, height = 330, zoom = 1.6 }, -- the gulch runs north-south (Skeide kept this one)
	flags = true,
	-- 489 original, 2106 remake
	instanceIDs = { [489] = true, [2106] = true },
	instanceNames = { "Warsong Gulch" },
	mapIDs = { 1460, 1339, 92, 859 },
	-- Only HELP and SAFE, one row (Skeide's call): area calls go stale in combat,
	-- where WSG fights happen. The map and flag line stay.
	calls = { "help", "safe" },
	-- Click the map where the EFC is: "[Enemy base] EFC", in combat too (MapClicks.lua).
	efcClicks = true,
	secondRow = {},
	-- Rough areas on the map (0-1, y grows downward) for placing a flag carrier
	-- before any of your own positions have been learned. Read off the game's own
	-- WSG map: Silverwing Hold (Alliance) at the top, Warsong Lumber Mill (Horde)
	-- at the bottom, Mid between. The rooms' entrances and graveyards fall in the
	-- base's band, which is what a call should name. Learned positions win.
	regions = {
		{ key = "silverwing", yMax = 0.27 },
		{ key = "warsong",    yMin = 0.73 },
		{ key = "mid" },
	},
	zones = {
		{ key = "silverwing", name = L["Silverwing Hold"], faction = "Alliance", subzones = { "Silverwing Hold" } },
		{ key = "mid",        name = L["Mid"],             empty = true, subzones = { "Warsong Gulch", L["Warsong Gulch"] } },
		{ key = "warsong",    name = L["Warsong Lumber Mill"], faction = "Horde", subzones = { "Warsong Lumber Mill" } },
	},
})
