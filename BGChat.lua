-- CallMap: reads the battleground's own announcements in chat.
--
-- Source: CHAT_MSG_BG_SYSTEM_ALLIANCE / _HORDE / _NEUTRAL, the orange/blue/red
-- lines every player sees ("The Horde has taken the Farm!", "The Alliance flag
-- was picked up by X!"). Reading them is passive; nothing is sent.
--
-- Two uses:
--   1. Objectives: when an announcement names an objective, the icon that
--      objective shows a moment later is remembered as meaning that state
--      (MapData.Learn). This is how ownership is read in Alterac Valley, and
--      how the Arathi Basin icon table is checked in a real match.
--   2. Warsong Gulch: flag pick-ups, drops, returns and captures (Flags.lua).
--
-- The patterns are the English wording. Other client languages, or text the
-- client hands over as a secret value, simply produce no match.
local _, ns = ...
local Util, MapData = ns.Util, ns.MapData

local BGChat = {}
ns.BGChat = BGChat

local EVENTS = {
	CHAT_MSG_BG_SYSTEM_ALLIANCE = "Alliance",
	CHAT_MSG_BG_SYSTEM_HORDE = "Horde",
	CHAT_MSG_BG_SYSTEM_NEUTRAL = false,
}
local LEARN_DELAY = 1.5 -- seconds for the objective icon to follow the announcement

function BGChat:Init()
	local f = CreateFrame("Frame")
	for e in pairs(EVENTS) do Util.SafeRegister(f, e) end
	f:SetScript("OnEvent", function(_, event, text)
		local ok, err = pcall(BGChat.OnMessage, BGChat, event, text)
		if not ok then BGChat.lastError = tostring(err) end
	end)
	self.frame = f
	self.log = {}
end

local function FactionIn(text)
	local l = text:lower()
	local a, h = l:find("alliance", 1, true), l:find("horde", 1, true)
	-- "captured by the Horde" / "the Horde has taken": the last named faction acts.
	if a and h then return a > h and "Alliance" or "Horde" end
	return a and "Alliance" or h and "Horde" or nil
end

-- state ("contested"|"owned"|"destroyed") announced by a line, or nil.
function BGChat.StateOf(text)
	local l = text:lower()
	if l:find("unchallenged", 1, true) or l:find("assault", 1, true) or l:find("under attack", 1, true)
		or l:find(" claims ", 1, true) then
		return "contested"
	end
	if l:find("destroyed", 1, true) then return "destroyed" end
	if l:find("taken", 1, true) or l:find("captured", 1, true) or l:find("claimed", 1, true)
		or l:find("defended", 1, true) or l:find("controls", 1, true) then
		return "owned"
	end
end

-- The objective a line is about: the longest objective name it contains.
function BGChat.FindObjective(text)
	local l = text:lower()
	local best, bestLen
	for i = 1, ns.Objectives.count or 0 do
		local rec = ns.Objectives.order[i]
		local name = rec.name and rec.name:lower()
		if name and #name > 2 and l:find(name, 1, true) and (not bestLen or #name > bestLen) then
			best, bestLen = rec, #name
		end
	end
	return best
end

function BGChat:OnMessage(event, text)
	text = Util.Plain(text)
	if type(text) ~= "string" or text == "" then return end
	local cfg = ns.MapConfig.Current()
	if not cfg then return end
	local faction = EVENTS[event] or FactionIn(text)
	self:Remember(text, faction)

	if cfg.flags and ns.Flags:OnMessage(text, faction, cfg) then return end

	local rec = BGChat.FindObjective(text)
	local state = BGChat.StateOf(text)
	if not (rec and state and rec.id) then return end
	local mapID = ns.Objectives.mapID
	C_Timer.After(LEARN_DELAY, function()
		if ns.Objectives.mapID ~= mapID or not mapID then return end
		local info = C_AreaPoiInfo.GetAreaPOIInfo(mapID, rec.id)
		local idx = info and Util.Plain(info.textureIndex)
		if idx then
			MapData.Learn(cfg, idx, state, faction)
			ns.Objectives:Refresh()
		end
	end)
end

-- Last few lines, for /bgqc chat.
function BGChat:Remember(text, faction)
	local log = self.log
	log[#log + 1] = string.format("[%s] %s", faction or "-", text)
	if #log > 10 then table.remove(log, 1) end
end
