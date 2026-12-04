-- CallMap: /bgqc status and /bgqc poi, for checking behaviour on Forever.
local _, ns = ...
local Util, MapData = ns.Util, ns.MapData

local Diagnostics = {}
ns.Diagnostics = Diagnostics

local function Describe(v)
	if Util.IsSecret(v) then return "<secret>" end
	if v == nil then return "nil" end
	return tostring(v)
end

local function Restriction(name)
	if not (C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive and Enum.AddOnRestrictionType) then
		return "n/a"
	end
	local t = Enum.AddOnRestrictionType[name]
	if t == nil then return "n/a" end
	local ok, active = pcall(C_RestrictedActions.IsAddOnRestrictionActive, t)
	return ok and Describe(active) or "error"
end

function Diagnostics.Status()
	local P = Util.Print
	local version, build, _, iface = GetBuildInfo()
	P(string.format("client %s.%s, interface %s", Describe(version), Describe(build), Describe(iface)))
	local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
	local cfg = ns.MapConfig.Current()
	P(string.format("instance: %s, type %s, id %s, battleground config: %s",
		Describe(name), Describe(instanceType), Describe(instanceID), cfg and cfg.id or "none"))
	P("GetBestMapForUnit(player):", Describe(C_Map.GetBestMapForUnit("player")))
	local mapID = ns.MapFrame.mapID
	if mapID then
		local info = C_Map.GetMapInfo(mapID)
		P(string.format("map in use: %d (%s) via %s, art %sx%s",
			mapID, info and Describe(info.name) or "?", tostring(ns.Core.mapSource),
			tostring(ns.MapFrame.mapW), tostring(ns.MapFrame.mapH)))
		local api = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
		local okE, explored = false, nil
		if api then okE, explored = pcall(api, mapID) end
		local shown = 0
		for _, t in ipairs(ns.MapFrame.explored or {}) do if t:IsShown() then shown = shown + 1 end end
		P(string.format("explored overlays: %s from the client, %d pieces drawn",
			not api and "no API" or (okE and type(explored) == "table" and tostring(#explored) or "error"), shown))
		local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
		local x, y
		if ok and pos then x, y = pos:GetXY() end
		P("GetPlayerMapPosition(player):", ok and (pos and (Describe(x) .. ", " .. Describe(y)) or "nil") or "error")
	else
		P("map in use: none")
	end
	local U = ns.Units
	P("teammate markers:", tostring(U.mode),
		U.createError and ("(create error: " .. U.createError .. ")") or "",
		U.safeLook and "(plain dots: styled markers refused)" or "",
		"| team units:", #(U.units or {}))
	if U.lastError then P("last marker error:", U.lastError) end
	if ns.Objectives.lastError then P("last objective error:", ns.Objectives.lastError) end
	P(string.format("restrictions: PvPMatch=%s Map=%s Combat=%s Chat=%s",
		Restriction("PvPMatch"), Restriction("Map"), Restriction("Combat"), Restriction("Chat")))
	P("objectives:", ns.Objectives.count or 0, "| your faction:", tostring(MapData.PlayerFaction()))
end

function Diagnostics.POIs()
	local mapID = ns.MapFrame.mapID or Util.Plain(C_Map.GetBestMapForUnit("player"))
	if not mapID then Util.Print("no map") return end
	local ids = C_AreaPoiInfo.GetAreaPOIForMap(mapID) or {}
	Util.Print("map", mapID, "POIs:", #ids)
	for _, id in ipairs(ids) do
		local info = C_AreaPoiInfo.GetAreaPOIInfo(mapID, id)
		if info then
			local st, faction, how = MapData.ClassifyPOI(info, ns.MapConfig.Current())
			local x, y
			if info.position then x, y = info.position:GetXY() end
			Util.Print(string.format("%s | %s | tex %s | atlas %s | desc %s | at %s,%s -> %s %s",
				Describe(id), Describe(info.name), Describe(info.textureIndex), Describe(info.atlasName),
				Describe(info.description), Describe(x and Util.Plain(x) and string.format("%.3f", x)),
				Describe(y and Util.Plain(y) and string.format("%.3f", y)), st, tostring(faction) .. " via " .. tostring(how)))
		end
	end
end

-- /bgqc probe: what teammate data this client really gives addons right now.
function Diagnostics.Probe()
	local U = ns.Units
	local P = Util.Print
	if not U.mapID then P("no map loaded; run this inside a battleground (or /bgqc preview)") return end
	pcall(U.Probe, U)
	local r = U.probe or {}
	P("marker engine (game draws positions):", tostring(U.mode == "engine"))
	P(string.format("your position via GetPlayerMapPosition: %s", tostring(r.player)))
	P(string.format("teammates: %d | position readable %d, secret %d, nil %d",
		r.total or 0, r.readable or 0, r.secret or 0, r.missing or 0))
	local team = U:IterateTeam()
	local classOK, nameOK = 0, 0
	for _, unit in ipairs(team) do
		local _, class = UnitClass(unit)
		if class ~= nil and not Util.IsSecret(class) then classOK = classOK + 1 end
		local name = UnitName(unit)
		if name ~= nil and not Util.IsSecret(name) then nameOK = nameOK + 1 end
	end
	P(string.format("class readable %d/%d, name readable %d/%d", classOK, #team, nameOK, #team))
	P("names always / portraits possible:", (r.readable or 0) > 0 and "yes, for readable teammates" or "no (positions hidden)")
	if ns.Options.error then P("settings panel error:", ns.Options.error) end
end

-- /bgqc chat: the last battleground announcements seen, and the flag state (WSG).
function Diagnostics.Chat()
	local P = Util.Print
	local log = ns.BGChat.log or {}
	P("battleground announcements seen:", #log)
	for _, line in ipairs(log) do P("  " .. line) end
	if ns.BGChat.lastError then P("last error:", ns.BGChat.lastError) end
	local F = ns.Flags
	if F.active then
		P("flags reported by the game:", tostring(F.lastCount), "| drawn:", #(F.positions or {}))
		for _, side in ipairs({ "Alliance", "Horde" }) do
			local st = F.state[side]
			P(string.format("  %s flag: %s %s", side, st.status, st.carrier or ""))
		end
		if F.lastError then P("last flag error:", F.lastError) end
	end
end

-- /bgqc learned: what each objective icon was seen to mean in battleground chat.
function Diagnostics.Learned()
	local P = Util.Print
	local any = false
	for cfgID, list in pairs(ns.db.poiStates or {}) do
		for idx, e in pairs(list) do
			any = true
			P(string.format("%s icon %s = %s %s (seen %d, %s)", cfgID, tostring(idx), e.state, e.faction or "",
				e.seen or 1, e.confirmed and "in use" or "waiting for a second sighting"))
		end
	end
	if not any then P("nothing learned yet; it fills in during matches") end
end
