-- CallMap: the made-up match shown in the preview.
--
-- So every setting can be seen at work outside a battleground (Skeide,
-- 2026-12-20). Only the data is made up: teammates, bases, timers, flags and the
-- estimate go through the same drawing code as a real match. Nothing here is
-- saved, sent, or used in a battleground (Core ends the preview on the way in).
--
-- The base positions and icon numbers are ones CallMap saw in real matches.
-- They are for this picture only: a match always uses what the game reports.
local _, ns = ...
local L = ns.L

local Demo = { units = {}, team = {}, recs = {} }
ns.Demo = Demo

local A, H = "Alliance", "Horde"

function Demo.On()
	return ns.Core ~= nil and ns.Core.preview == true
end

local function Mine() return ns.MapData.PlayerFaction() or A end
local function Other(f) return f == A and H or A end

-- Icon numbers: neutral, Alliance attacking, Alliance, Horde attacking, Horde.
local function Block(start) return { start, start + 1, start + 2, start + 3, start + 4 } end
local GRAVEYARD, TOWER, MINE = { 8, 4, 15, 14, 13 }, { 11, 9, 11, 12, 10 }, { 1, 1, 3, 1, 2 }
local BURNT = 55

-- side: "ours" / "theirs" / a faction / nil (neutral). left: under attack by
-- that side, with this many seconds to go. at: where you stand.
local MAPS = {
	ArathiBasin = {
		at = "stables", you = { 0.392, 0.300 }, size = 14, max = 1600,
		bases = {
			{ "stables", L["Stables"], 0.383, 0.279, Block(36), "ours" },
			{ "goldmine", L["Gold Mine"], 0.590, 0.282, Block(16), "ours", left = 22 },
			{ "blacksmith", L["Blacksmith"], 0.482, 0.444, Block(26), "theirs", left = 41 },
			{ "lumbermill", L["Lumber Mill"], 0.385, 0.594, Block(21), nil },
			{ "farm", L["Farm"], 0.587, 0.585, Block(31), "theirs" },
		},
		spots = { { 0.575, 0.300 }, { 0.470, 0.425 }, { 0.415, 0.350 }, { 0.400, 0.570 }, { 0.500, 0.465 } },
	},
	AlteracValley = {
		at = "snowfall graveyard", you = { 0.458, 0.470 }, size = 30,
		bases = {
			{ "irondeep mine", L["Irondeep Mine"], 0.498, 0.103, MINE, A },
			{ "dun baldar north bunker", L["Dun Baldar North Bunker"], 0.453, 0.144, TOWER, A },
			{ "dun baldar south bunker", L["Dun Baldar South Bunker"], 0.441, 0.187, TOWER, A },
			{ "stormpike aid station", L["Stormpike Aid Station"], 0.424, 0.157, GRAVEYARD, A },
			{ "stormpike graveyard", L["Stormpike Graveyard"], 0.492, 0.148, GRAVEYARD, A },
			{ "icewing bunker", L["Icewing Bunker"], 0.507, 0.310, TOWER, A },
			{ "stonehearth graveyard", L["Stonehearth Graveyard"], 0.518, 0.361, GRAVEYARD, A },
			{ "stonehearth bunker", L["Stonehearth Bunker"], 0.528, 0.441, TOWER, H, left = 161 },
			{ "snowfall graveyard", L["Snowfall Graveyard"], 0.447, 0.456, GRAVEYARD, nil },
			{ "iceblood graveyard", L["Iceblood Graveyard"], 0.516, 0.572, GRAVEYARD, H },
			{ "iceblood tower", L["Iceblood Tower"], 0.484, 0.583, TOWER, A, burnt = true },
			{ "tower point", L["Tower Point"], 0.502, 0.653, TOWER, A, left = 72 },
			{ "coldtooth mine", L["Coldtooth Mine"], 0.466, 0.719, MINE, H },
			{ "frostwolf graveyard", L["Frostwolf Graveyard"], 0.493, 0.768, GRAVEYARD, H },
			{ "west frostwolf tower", L["West Frostwolf Tower"], 0.483, 0.844, TOWER, H },
			{ "east frostwolf tower", L["East Frostwolf Tower"], 0.493, 0.845, TOWER, H },
			{ "frostwolf relief hut", L["Frostwolf Relief Hut"], 0.492, 0.885, GRAVEYARD, H },
		},
		spots = { { 0.505, 0.400 }, { 0.495, 0.480 }, { 0.500, 0.550 }, { 0.495, 0.635 }, { 0.470, 0.440 } },
	},
	WarsongGulch = {
		at = "mid", you = { 0.500, 0.500 }, size = 9,
		spots = { { 0.480, 0.400 }, { 0.530, 0.480 }, { 0.470, 0.590 } },
		-- Their flag with our carrier, ours with theirs.
		fc = { 0.500, 0.385 }, efc = { 0.465, 0.610 },
	},
	DarkspearIslands = {
		at = "cove", you = { 0.428, 0.450 }, size = 14, max = 2000,
		bases = {
			{ "cove", L["Shipwreck Cove"], 0.415, 0.434, { nil, 218, 215, 219, 216 }, "ours" },
			{ "tower", L["Abandoned Tower"], 0.616, 0.452, { nil, 152, 151, 154, 153 }, "theirs", left = 34 },
			{ "camp", L["Camp"], 0.421, 0.624, Block(31), "theirs" },
			{ "ruins", L["Ruins"], 0.612, 0.621, { nil, 147, 146, 149, 148 }, "ours", left = 48 },
		},
		spots = { { 0.600, 0.470 }, { 0.510, 0.500 }, { 0.440, 0.600 }, { 0.595, 0.605 } },
		efc = { 0.511, 0.524 },
	},
}
Demo.MAPS = MAPS

-- The game's flag pictures, as reported in Warsong Gulch.
local FLAG = { [A] = 137200, [H] = 137218 }

local CLASSES = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN", "SHAMAN" }
local NAMES = { "Bram Holt", "Ivy Marsh", "Otto Finch", "Runa Vale", "Nils Brook", "Edda Thorn", "Pip Alder",
	"Greta Moss", "Tor Flint", "Wren Ashby", "Hugo Birch", "Sif Harrow", "Milo Reed", "Asta Crane", "Finn Barrow" }
local CARRIER = { ours = "Runa Vale", theirs = "Grim Hollow" }

-- Makes the match for one battleground. Called by Core before the map is set.
function Demo:Start(cfg)
	local now = GetTime()
	local map = MAPS[cfg and cfg.id] or {}
	self.map, self.cfg, self.startedAt = map, cfg, now
	self.units, self.team, self.recs = {}, {}, {}
	local mine = Mine()
	for i = 1, map.size or 0 do
		local spot = map.spots[(i - 1) % #map.spots + 1]
		-- Spread around the spot, the same way every time.
		local ring = 0.010 + 0.006 * math.floor((i - 1) / #map.spots)
		local unit = "demo" .. i
		self.team[i] = unit
		self.units[unit] = {
			name = NAMES[(i - 1) % #NAMES + 1], class = CLASSES[(i - 1) % #CLASSES + 1],
			status = (i % 7 == 3) and "dead" or (i % 11 == 6) and "offline" or "alive",
			x = spot[1] + math.cos(i * 2.4) * ring, y = spot[2] + math.sin(i * 2.4) * ring * 1.5,
		}
	end
	local cap = cfg and cfg.captureSeconds or 60
	for i, b in ipairs(map.bases or {}) do
		local side = b[6]
		local faction = side == "ours" and mine or side == "theirs" and Other(mine) or side
		local rec = { key = b[1], name = b[2], x = b[3], y = b[4], faction = faction, how = "demo" }
		if b.burnt then
			rec.state, rec.textureIndex = "destroyed", BURNT
		elseif b.left then
			rec.state, rec.prevOwner = "contested", Other(faction)
			rec.demoLeft, rec.since = b.left, now - (cap - b.left)
			rec.textureIndex = b[5][faction == A and 2 or 4]
		else
			rec.state = faction and "owned" or "neutral"
			rec.textureIndex = b[5][not faction and 1 or faction == A and 3 or 5]
		end
		self.recs[i] = rec
	end
end

-- The bases; an assault that has run out starts again.
function Demo:Bases()
	local cap = self.cfg and self.cfg.captureSeconds or 60
	local now = GetTime()
	for _, rec in ipairs(self.recs) do
		if rec.demoLeft and now - rec.since >= cap then rec.since = now - (cap - rec.demoLeft) end
	end
	return self.recs
end

-- The place you stand at in the demo: one of the bases, or an area (Warsong Gulch).
function Demo:Here(recs)
	for _, rec in ipairs(recs) do if rec.key == (self.map and self.map.at) then return rec end end
end

function Demo:PlayerPosition()
	local p = self.map and self.map.you
	if p then return p[1], p[2] end
end

-- Flag positions, in the form Flags:ReadPositions gives.
function Demo:FlagPositions()
	local map, mine = self.map or {}, Mine()
	local list = {}
	-- The enemy carries our flag, our carrier theirs.
	if map.efc then list[#list + 1] = { x = map.efc[1], y = map.efc[2], tex = FLAG[mine] } end
	if map.fc then list[#list + 1] = { x = map.fc[1], y = map.fc[2], tex = FLAG[Other(mine)] } end
	return list
end

function Demo:FillFlags(flags)
	local map, mine = self.map or {}, Mine()
	local since = (self.startedAt or GetTime()) - 17
	if flags.neutralMode then
		if map.efc then
			flags.neutral = { status = "carried", carrier = CARRIER.theirs, team = Other(mine), since = since }
		end
		return
	end
	if map.efc then flags.state[mine] = { status = "carried", carrier = CARRIER.theirs, since = since } end
	if map.fc then flags.state[Other(mine)] = { status = "carried", carrier = CARRIER.ours, since = since - 25 } end
end

-- The title's estimate: a win in 3:40.
function Demo:Estimate()
	local mine, max = Mine(), self.map and self.map.max
	if not max then return nil end
	return { winner = mine, eta = 220, final = { [mine] = max, [Other(mine)] = max - 270 } }, max,
		{ [mine] = { score = max - 360, bases = 2 }, [Other(mine)] = { score = max - 520, bases = 2 } }
end
