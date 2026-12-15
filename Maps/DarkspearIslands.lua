-- CallMap config: Battle for the Darkspear Islands (new in Forever).
--
-- Confirmed by Blizzard's announcement: 15v15, four capture points that give
-- points over time, and one flag in the middle that a team brings to a base it
-- controls for extra points. First to 2000 wins.
-- Not published anywhere: the capture point names, the instance ID and the map ID.
-- So nothing is hard-coded:
--   * recognised by the instance name, and the map is whatever the client says
--     you are on (GetBestMapForUnit). The map ID is remembered for /bgqc preview di.
--   * every capture point the client reports on the map (C_AreaPoiInfo) is used,
--     keyed by its own name; ownership as in Alterac Valley (atlas, description,
--     or learned from the battleground announcements).
--   * the flag is drawn where C_PvP.GetBattlefieldFlagPosition reports it.
--     Who carries it is read from the announcements; the exact wording is not
--     known yet, so that line only appears once a flag announcement is recognised.
local _, ns = ...

ns.MapConfig.Register({
	id = "DarkspearIslands",
	short = "di",
	title = "Darkspear Islands",
	kind = "bases",
	anyPOI = true,
	scoring = true, -- resources race to 2000: estimated winner in the title (Score.lua)
	flags = true,
	neutralFlag = true,
	instanceIDs = { [2997] = true }, -- Capping's Forever ID; the name works too
	scoreWidget = 7467,
	captureSeconds = 60,
	-- Flag back in the middle 20-25 s after a capture (BattlegroundMapForever
	-- measured 13 captures: 20-25 s). Count to 20, then "any second" for 5 s.
	flagRespawn = 20,
	flagRespawnWindow = 5,
	-- The game's IDs for the four points (Capping), keys stable in any language.
	poiIDs = { [8768] = "camp", [8771] = "ruins", [8772] = "tower", [8773] = "cove" },
	instanceNames = { "Battle for the Darkspear Islands", "Darkspear Islands", "The Darkspear Islands" },
	mapIDs = {},
	radius = 40,
	-- The flag's home in the middle as a callout spot: "[Mid] 2 INC" (Skeide,
	-- 2026-12-15). The game gives no POI there, so the spot is where the flag was
	-- seen resting at home, saved per map (objectiveCoords[mapID].mid).
	-- Addons get no position in Darkspear, only the area name, and the middle has
	-- none (the minimap shows "Darkspear Islands" there, Skeide 2026-12-15), so
	-- unnamed ground counts as Mid (empty = true).
	flagMid = { key = "mid", name = "Mid", empty = true },
	window = { width = 253, height = 349, zoom = 1.75 }, -- Skeide's layout, 1.0.1
	-- Top: 1 2 3 4 5+ HELP, same as Arathi Basin (Skeide, 2026-12-04). Bottom: SAFE LOST.
	-- No EFC/FC buttons: the flag line shows the carrier (Skeide, 2026-12-01).
	calls = { "inc1", "inc2", "inc3", "inc4", "inc5", "help", "safe", "lost" },
	secondRow = { "safe", "lost" },
})
