-- CallMap: registry for per-battleground configuration.
-- Each file in Maps\ calls MapConfig.Register with one table. A config says how
-- to RECOGNISE the battleground and its objectives. It holds no coordinates:
-- positions come from the client in every match (C_AreaPoiInfo for bases and
-- towers, C_PvP.GetBattlefieldFlagPosition for flags) and the ones seen are
-- saved per map in CallMapDB.objectiveCoords (/cm bases).
local _, ns = ...
local Util = ns.Util

local MapConfig = { configs = {}, list = {} }
ns.MapConfig = MapConfig

--[[ Config fields
	id            unique key, e.g. "ArathiBasin"
	short         word for /cm preview <short>
	title         display name
	instanceIDs   { [instanceID] = true } (8th return of GetInstanceInfo)
	instanceNames English instance names, second way to recognise the battleground
	mapIDs        uiMapID candidates, only used when GetBestMapForUnit gives nothing and for preview
	kind          "bases" (AB), "flags" (WSG), "objectives" (AV): changes markers and status
	objectives    list of { key, iconBlock?, names = {...}, radius? } for known POIs
	              subzones / areaIDs: other area names the game uses at that base (English
	              names, and AreaTable ids whose name is read in the player's language)
	anyPOI        true: every POI the client reports is an objective (keyed by its name)
	zones         list of { key, name, subzones = {...}, empty = true? }: callout areas
	              with no map icon (WSG). empty = used when the subzone text is blank.
	textureStates { [textureIndex] = { state, faction } } fixed icon table (AB only)
	calls         call ids shown on the bar for this battleground (see Config.CALLS)
	mapDetail     { [uiMapID] = overlays } the map's detail pieces, for maps whose base
	              picture is bare (AV). Same fields as GetExploredMapTextures.
	markerScale   marker size factor (AV has many objectives)
	radius        default detection radius in yards
	flags         true: draw flag positions and track flag carriers (WSG)
]]
function MapConfig.Register(cfg)
	MapConfig.configs[cfg.id] = cfg
	MapConfig.list[#MapConfig.list + 1] = cfg
	cfg.byKey = {}
	cfg.objectives = cfg.objectives or {}
	for _, o in ipairs(cfg.objectives) do cfg.byKey[o.key] = o end
	for _, z in ipairs(cfg.zones or {}) do cfg.byKey[z.key] = z end
	if cfg.calls then
		cfg.callSet = {}
		for _, id in ipairs(cfg.calls) do cfg.callSet[id] = true end
	end
	-- secondRow: this battleground's own split of the bar (ids on the lower row).
	if cfg.secondRow then
		cfg.secondRowSet = {}
		for _, id in ipairs(cfg.secondRow) do cfg.secondRowSet[id] = true end
	end
end

function MapConfig.ForInstance(instanceID, instanceName)
	if instanceID then
		for _, cfg in ipairs(MapConfig.list) do
			if cfg.instanceIDs[instanceID] then return cfg end
		end
	end
	if type(instanceName) == "string" then
		local n = instanceName:lower()
		for _, cfg in ipairs(MapConfig.list) do
			for _, name in ipairs(cfg.instanceNames or {}) do
				if name:lower() == n then return cfg end
			end
		end
	end
end

function MapConfig.ByShort(word)
	word = word and word:lower()
	if not word then return nil end
	for _, cfg in ipairs(MapConfig.list) do
		if cfg.short == word or cfg.id:lower() == word then return cfg end
	end
end

-- Config of the battleground we are in (only inside a "pvp" instance).
function MapConfig.InstanceConfig()
	local instanceType, instanceID, name = ns.MapData.GetInstance()
	if instanceType ~= "pvp" then return nil end
	return MapConfig.ForInstance(instanceID, name)
end

-- Current battleground's config, or the previewed one.
function MapConfig.Current()
	local cfg = MapConfig.InstanceConfig()
	if cfg then return cfg end
	local Core = ns.Core
	if Core and Core.preview then return Core.previewCfg or MapConfig.configs.ArathiBasin end
end

-- Objective key for one AreaPOIInfo, or nil if this config doesn't know it.
function MapConfig.KeyFor(cfg, info, poiID)
	if not cfg then return nil end
	local pid = Util.Plain(info.areaPoiID) or poiID
	if pid and cfg.poiIDs and cfg.poiIDs[pid] then return cfg.poiIDs[pid] end
	local idx = Util.Plain(info.textureIndex)
	if idx then
		for _, o in ipairs(cfg.objectives) do
			if o.iconBlock and idx >= o.iconBlock and idx <= o.iconBlock + 4 then return o.key end
		end
	end
	local name = Util.Plain(info.name)
	name = type(name) == "string" and name:lower() or nil
	if name then
		for _, o in ipairs(cfg.objectives) do
			for _, n in ipairs(o.names or {}) do
				if n:lower() == name then return o.key end
			end
		end
		if cfg.anyPOI then return name end
	end
end

-- Is this call id used in this battleground? (no config = all calls)
-- Is the call on the lower row of the bar in this battleground?
function MapConfig.OnSecondRow(cfg, call)
	if cfg and cfg.secondRowSet then return cfg.secondRowSet[call.id] == true end
	return call.row == 2
end

function MapConfig.UsesCall(cfg, id)
	if not cfg or not cfg.callSet then return true end
	return cfg.callSet[id] == true
end

function MapConfig.Radius(cfg, key)
	local o = cfg and cfg.byKey[key]
	local override = ns.db.detection.radius
	if override and override > 0 then return override end
	return (o and o.radius) or (cfg and cfg.radius) or 40
end
