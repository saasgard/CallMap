-- CallMap: battleground detection, map lookup and objective ownership.
local _, ns = ...
local Util = ns.Util

local MapData = {}
ns.MapData = MapData

-- Returns instanceType ("pvp", "none", ...), instanceID and the localized instance name.
function MapData.GetInstance()
	local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
	return Util.Plain(instanceType), Util.Plain(instanceID), Util.Plain(name)
end

function MapData.InBattleground()
	local instanceType = MapData.GetInstance()
	return instanceType == "pvp"
end

-- In a battleground this addon has a config for (Arathi Basin, Warsong Gulch, Alterac Valley).
function MapData.InSupported()
	return ns.MapConfig.InstanceConfig() ~= nil
end

function MapData.InArathiBasin()
	local cfg = ns.MapConfig.InstanceConfig()
	return cfg ~= nil and cfg.id == "ArathiBasin"
end

-- A map is usable when the client returns art for it.
function MapData.HasArt(mapID)
	if not mapID then return false end
	local ok, layers = pcall(C_Map.GetMapArtLayers, mapID)
	return ok and type(layers) == "table" and layers[1] ~= nil
end

-- Last resort for a battleground whose map ID is not published (Darkspear
-- Islands): look the name up among the client's own maps. Only for preview.
local function ScanForName(cfg)
	for id = 1, 5000 do
		local ok, info = pcall(C_Map.GetMapInfo, id)
		local name = ok and info and Util.Plain(info.name)
		if type(name) == "string" then
			for _, n in ipairs(cfg.instanceNames or {}) do
				if n:lower() == name:lower() and MapData.HasArt(id) then return id end
			end
		end
	end
end

local function FindConfigMapID(cfg, instanceName, allowScan)
	if not cfg then return nil end
	local seen = ns.db.mapIDs[cfg.id]
	if seen and MapData.HasArt(seen) then return seen end
	-- Prefer the candidate whose name matches the current instance name.
	for _, id in ipairs(cfg.mapIDs or {}) do
		local info = C_Map.GetMapInfo(id)
		if info and instanceName and Util.Plain(info.name) == instanceName and MapData.HasArt(id) then
			return id
		end
	end
	for _, id in ipairs(cfg.mapIDs or {}) do
		if MapData.HasArt(id) then return id end
	end
	if allowScan then
		local id = ScanForName(cfg)
		if id then ns.db.mapIDs[cfg.id] = id end
		return id
	end
end

-- Returns mapID, source ("player", "instance", "preview") or nil.
-- In a battleground the client's own answer (GetBestMapForUnit) always wins; the
-- config's candidate list is only a fallback while that is still nil.
function MapData.ResolveMapID(preview)
	if not preview then
		local id = Util.Plain(C_Map.GetBestMapForUnit("player"))
		local cfg = ns.MapConfig.InstanceConfig()
		if id and MapData.HasArt(id) then
			-- Remember the client's map for this battleground (used by preview).
			if cfg then ns.db.mapIDs[cfg.id] = id end
			return id, "player"
		end
		if cfg then
			local _, _, name = MapData.GetInstance()
			id = FindConfigMapID(cfg, name)
			if id then return id, "instance" end
		end
		return nil
	end
	local id = FindConfigMapID(ns.MapConfig.Current(), nil, true)
	if id then return id, "preview" end
end

-- "Alliance" and "Horde" are the ids used in the code; this is what is shown.
local FACTION_NAMES = { Alliance = ns.L["Alliance"], Horde = ns.L["Horde"] }
function MapData.FactionName(faction)
	return FACTION_NAMES[faction] or faction
end

-- "Alliance" / "Horde" / nil for the player's battleground team.
function MapData.PlayerFaction()
	local faction = Util.Plain(UnitFactionGroup("player"))
	if faction == "Alliance" or faction == "Horde" then return faction end
end

local function lower(s)
	s = Util.Plain(s)
	return type(s) == "string" and s:lower() or nil
end

-- Icon states learned from battleground chat, per config: db.poiStates[cfgID][textureIndex].
local function Learned(cfg, idx)
	local store = cfg and idx and ns.db.poiStates[cfg.id]
	local e = store and store[idx]
	if e and e.state then return e end
end

-- Reads ownership from one AreaPOIInfo table.
-- Returns state ("neutral"|"owned"|"contested"|"destroyed"|"unknown"), faction, source.
-- Faction is the owner for "owned", the attacker for "contested", the destroyer for "destroyed".
function MapData.ClassifyPOI(info, cfg)
	-- 1) Atlas name, when the client uses atlases for these icons.
	local atlas = lower(info.atlasName)
	if atlas then
		local faction = atlas:find("alliance") and "Alliance" or atlas:find("horde") and "Horde" or nil
		local contested = atlas:find("contest") or atlas:find("assault") or atlas:find("capping") or atlas:find("conflict") or atlas:find("progress")
		if atlas:find("destroy") then return "destroyed", faction, "atlas" end
		if contested and faction then return "contested", faction, "atlas" end
		if faction then return "owned", faction, "atlas" end
		if atlas:find("neutral") or atlas:find("grey") or atlas:find("gray") then return "neutral", nil, "atlas" end
	end

	local idx = Util.Plain(info.textureIndex)
	-- 2) What battleground chat showed this icon means (seen in a real match).
	local e = Learned(cfg, idx)
	if e and (e.confirmed or not (cfg.textureStates and cfg.textureStates[idx])) then
		return e.state, e.faction, "learned"
	end
	-- 3) The config's fixed icon table (Arathi Basin only).
	if cfg and cfg.textureStates and idx and cfg.textureStates[idx] then
		local t = cfg.textureStates[idx]
		return t.state, t.faction, "table"
	end

	-- 4) Description text, using the client's own localized faction names.
	local desc = lower(info.description)
	if desc then
		local a, h = lower(FACTION_ALLIANCE), lower(FACTION_HORDE)
		local faction = (a and desc:find(a, 1, true)) and "Alliance" or (h and desc:find(h, 1, true)) and "Horde" or nil
		if desc:find("destroy") then return "destroyed", faction, "description" end
		local contested = desc:find("contest") or desc:find("assault") or desc:find("conflict") or desc:find("attack")
		if contested then return "contested", faction, "description" end
		if faction then return "owned", faction, "description" end
		if desc:find("uncontrolled") or desc:find("neutral") then return "neutral", nil, "description" end
	end

	return "unknown"
end

-- Stores what an icon means after battleground chat announced the change.
-- A new icon is accepted at once. One that contradicts the config's fixed table
-- needs to be seen twice the same way before it overrides the table.
function MapData.Learn(cfg, idx, state, faction)
	if not (cfg and idx and state) then return end
	local store = ns.db.poiStates
	store[cfg.id] = store[cfg.id] or {}
	local e = store[cfg.id][idx]
	if e and e.state == state and e.faction == faction then
		e.seen = (e.seen or 1) + 1
		e.confirmed = true
		return
	end
	local fixed = cfg.textureStates and cfg.textureStates[idx]
	local agrees = fixed and fixed.state == state and fixed.faction == faction
	store[cfg.id][idx] = { state = state, faction = faction, seen = 1, confirmed = (not fixed) or agrees }
end
