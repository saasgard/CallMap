-- CallMap config: Arathi Basin (five bases, capture and hold).
-- No coordinates here on purpose. Base positions come from the client's
-- objective data in every match (see MapConfig.lua).
--
-- iconBlock / textureStates: Interface/Minimap/POIIcons comes in blocks of five
-- per base (+0 neutral, +1 Alliance assaulting, +2 Alliance held, +3 Horde
-- assaulting, +4 Horde held). UNTESTED ON FOREVER: the order inside a block.
-- Ownership changes announced in battleground chat are used to check and
-- correct this table in the match (MapData.Learn), so a wrong guess fixes itself.
-- radius: starting value in yards, not a measured capture area.
local _, ns = ...
local L = ns.L

local BLOCKS = { 16, 21, 26, 31, 36 } -- mine, lumber mill, blacksmith, farm, stables
local STATES = {
	[0] = { state = "neutral" },
	[1] = { state = "contested", faction = "Alliance" },
	[2] = { state = "owned",     faction = "Alliance" },
	[3] = { state = "contested", faction = "Horde" },
	[4] = { state = "owned",     faction = "Horde" },
}
local textureStates = {}
for _, start in ipairs(BLOCKS) do
	for offset = 0, 4 do textureStates[start + offset] = STATES[offset] end
end

ns.MapConfig.Register({
	id = "ArathiBasin",
	short = "ab",
	title = L["Arathi Basin"],
	kind = "bases",
	scoring = true, -- resources race: estimated winner in the title (Score.lua)
	-- 529 original, 2107 remake, 1681 winter, 2177 comp stomp
	instanceIDs = { [529] = true, [2107] = true, [1681] = true, [2177] = true },
	instanceNames = { "Arathi Basin" },
	mapIDs = { 1461, 1366, 93, 837 },
	radius = 40,
	captureSeconds = 60, -- assault to capture when the game gives no time
	-- Forever scoring, per team and independent (from BigWigs' Capping addon,
	-- which supports Forever; not yet checked in game by us): points per tick
	-- and seconds between ticks for 1-5 bases. Observed ticks still correct it.
	ticks = { [1] = { 10, 12 }, [2] = { 10, 9 }, [3] = { 10, 6 }, [4] = { 10, 3 }, [5] = { 30, 1 } },
	scoreWidget = 7467, -- double bar, Alliance on the left (Capping); found by type if missing
	basesWidget = 1645, -- icon row of captured bases per side (Capping)
	-- The game's own IDs for the bases (Alliance / Horde assault), so they are
	-- recognised without relying on names or icon guesses.
	poiIDs = { [1612] = "stables", [1613] = "stables", [1617] = "blacksmith", [1618] = "blacksmith",
		[1622] = "lumbermill", [1623] = "lumbermill", [1627] = "goldmine", [1628] = "goldmine",
		[1632] = "farm", [1633] = "farm" },
	window = { width = 303, height = 288, zoom = 1.75 }, -- default window for this map (Skeide's layout, 1.0.1)
	textureStates = textureStates,
	-- Top: 1 2 3 4 5+ HELP. Bottom: SAFE LOST.
	calls = { "inc1", "inc2", "inc3", "inc4", "inc5", "help", "safe", "lost" },
	secondRow = { "safe", "lost" },
	objectives = {
		{ key = "stables",    iconBlock = 36, names = { "Stables" } },
		-- The mine building is shared with the Riverglades zone and brings its names
		-- along: inside it the game says "Riverglades" (area 16591) instead of "Gold Mine".
		{ key = "goldmine",   iconBlock = 16, names = { "Gold Mine", "Mine" },
			subzones = { "Riverglades", "Farholde Iron Mine" }, areaIDs = { 16591 } },
		{ key = "blacksmith", iconBlock = 26, names = { "Blacksmith" } },
		{ key = "lumbermill", iconBlock = 21, names = { "Lumber Mill" } },
		{ key = "farm",       iconBlock = 31, names = { "Farm" } },
	},
})
