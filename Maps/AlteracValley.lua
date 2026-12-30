-- CallMap config: Alterac Valley (towers, bunkers, graveyards, mines).
--
-- Every objective the client reports on the AV map (C_AreaPoiInfo) is used, keyed
-- by the client's own name, so nothing is hard-coded about how many towers or
-- graveyards this server's version has. Ownership is read from the POI's atlas or
-- description when present, otherwise from what battleground chat announces
-- ("... is under attack", "The Horde has taken ...", "... was destroyed")
-- matched to the objective's icon (MapData.Learn). Until a state has been seen
-- once, the marker shows Blizzard's own icon on a plain disc.
-- radius: starting value in yards, not a measured capture area.
local _, ns = ...
local L = ns.L

-- The game's icon numbers for AV objectives on Forever, as BattlegroundMapForever
-- 6.1.8 (MIT, me0wg4ming) reports seeing them in matches. Not yet seen by us.
-- The point: "In Conflict" doesn't say WHO attacks, the icon number does.
-- Chat-learned states (MapData.Learn) still correct this table if it is wrong.
local A, H = "Alliance", "Horde"
local textureStates = {
	-- graveyards
	[15] = { state = "owned", faction = A }, [13] = { state = "owned", faction = H },
	[8]  = { state = "neutral" },
	[4]  = { state = "contested", faction = A }, [14] = { state = "contested", faction = H },
	-- towers and bunkers (55: burnt down; who burnt it comes from the assault before)
	[11] = { state = "owned", faction = A }, [10] = { state = "owned", faction = H },
	[9]  = { state = "contested", faction = A }, [12] = { state = "contested", faction = H },
	[55] = { state = "destroyed" },
	-- mines
	[3]  = { state = "owned", faction = A }, [2] = { state = "owned", faction = H },
	[1]  = { state = "neutral" },
}

-- The detail painted on the bare base picture: north, middle, south. From the
-- client's WorldMapOverlay and WorldMapOverlayTile tables (1.60.1 and 1.60.2 the
-- same). The other battleground maps have no such pieces.
local mapDetail = {
	[1459] = {
		{ textureWidth = 288, textureHeight = 256, offsetX = 348, offsetY = 13, fileDataIDs = { 8097530, 8097531 } },
		{ textureWidth = 320, textureHeight = 320, offsetX = 335, offsetY = 172, fileDataIDs = { 8097534, 8097535, 8097536, 8097537 } },
		{ textureWidth = 256, textureHeight = 293, offsetX = 399, offsetY = 375, fileDataIDs = { 8097532, 8097533 } },
	},
}

ns.MapConfig.Register({
	id = "AlteracValley",
	short = "av",
	title = L["Alterac Valley"],
	kind = "objectives",
	anyPOI = true,
	-- 30 original, 2197 Korrak's Revenge
	instanceIDs = { [30] = true, [2197] = true },
	instanceNames = { "Alterac Valley" },
	mapIDs = { 1459, 91, 1537 },
	mapDetail = mapDetail,
	radius = 35,
	textureStates = textureStates,
	captureSeconds = 300, -- Forever: 5 minutes (Capping's Forever value; retail is 242)
	window = { width = 251, height = 489, zoom = 2.75 }, -- the valley runs north-south (Skeide's layout, 1.0.1)
	markerScale = 0.65,
	-- 40 players: smaller teammate dots so towers and timers stay readable.
	teammateScale = 0.7,
	-- Crowded map: names (on hover) shortened ("S. Bunker", "Stonehearth GY").
	shortLabels = true,
	-- TIMER posts just "[Tower Point] in 0:33" (Skeide: towers burn, no team or "caps").
	shortTimer = true,
	-- AV groups are large: top 2 5+ 10+ HELP, bottom SAFE LOST.
	calls = { "inc2", "inc5", "inc10", "help", "safe", "lost" },
	secondRow = { "safe", "lost" },
})
