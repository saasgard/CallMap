"""The texts: python tests/test_locales.py
Checks that enUS.lua lists exactly the texts the code uses, that every other
language file keeps the %s and %d, and runs the addon in a made-up language to
find text that is not translatable."""
import pathlib
import re
from fake_wow import load_addon

ROOT = pathlib.Path(__file__).resolve().parent.parent
STR = r'"(?:\\.|[^"\\])*"'


def entries(path):
    return re.findall(r'(?m)^L\[(%s)\] = (%s)\s*$' % (STR, STR), path.read_text(encoding='utf-8'))


# enUS.lua and the code agree.
used = set()
for f in [*ROOT.glob('*.lua'), *ROOT.glob('Maps/*.lua')]:
    code = re.sub(r'(?m)^\s*--.*$', '', f.read_text(encoding='utf-8'))
    used |= set(re.findall(r'\bL\[(%s)\]' % STR, code))
    odd = [k for k in re.findall(r'\bL\[([^\]"][^\]]*)\]', code)]
    assert not odd, (f.name, 'only plain texts in L[...]', odd)
english = entries(ROOT / 'Locales/enUS.lua')
listed = [k for k, _ in english]
assert len(listed) == len(set(listed)), 'listed twice: %s' % [k for k in set(listed) if listed.count(k) > 1]
assert used == set(listed), ('not in enUS.lua:', used - set(listed), 'no longer used:', set(listed) - used)
assert all(k == v for k, v in english)

# The same values go into every translation.
SPEC = r'%(?:(\d)\$)?(\.\d)?([sdf])'


def specs(text):
    found = re.findall(SPEC, text)
    return sorted((int(n or i + 1), p + c) for i, (n, p, c) in enumerate(found))


for f in ROOT.glob('Locales/*.lua'):
    if f.stem in ('Locale', 'enUS'):
        continue
    assert ('ns.NewLocale("%s")' % f.stem) in f.read_text(encoding='utf-8'), f.name
    assert 'Locales\\%s.lua' % f.stem in (ROOT / 'CallMap.toc').read_text(), f.name + ' is not in the .toc'
    done = entries(f)
    for k, v in done:
        assert k in used, (f.name, 'unknown text', k)
        assert v == '""' or specs(k) == specs(v), (f.name, 'different %s or %d', k, v)
    print(f.stem, '%d of %d texts' % (sum(v != '""' for _, v in done), len(used)))

# A made-up language: every text gets marks around it.
OPEN, CLOSE = '\u00ab', '\u00bb'
fake = 'local _, ns = ...\nlocal L = ns.NewLocale("koKR")\nif not L then return end\n' + ''.join(
    'L[%s] = "%s%s%s"\n' % (k, OPEN, k[1:-1], CLOSE) for k in listed)
lua = load_addon('koKR', fake)
lua.execute(r'''
texts = {}
local function Keep(t) if type(t) == "string" then texts[t] = true end end
for i = 1, #made do Keep(made[i].text) end
-- Saved before the translation: untouched texts follow, one written by hand stays.
CallMapDB = { callouts = { buttons = { inc2 = { label = "2", say = "2 INC", enabled = true, order = 4 },
  safe = { label = "SAFE", say = "all good", enabled = true, order = 9 } } } }
for _, f in ipairs({ unpack(made) }) do if f.events.ADDON_LOADED then f:Fire("OnEvent", "ADDON_LOADED", "CallMap") end end
local b = ns.db.callouts.buttons
assert(b.inc2.label == "2" and b.inc2.say == ns.L["2 INC"] and b.inc2.say ~= "2 INC", b.inc2.say)
assert(b.safe.label == ns.L["SAFE"] and b.safe.say == "all good" and b.help.say == ns.L["HELP"])
b.lost.say = "LOST" -- picked by hand: English on purpose
ns.Config.Init(); assert(b.lost.say == "LOST" and b.help.say == ns.L["HELP"])

local meta = getmetatable(made[1]).__index
for _, k in ipairs({ "AddLine", "SetText" }) do
  local old = GameTooltip[k]; rawset(GameTooltip, k, function(self, t) Keep(t) end)
end
rawset(DEFAULT_CHAT_FRAME, "AddMessage", function(_, m) Keep((tostring(m):gsub("^|cff4c9affCallMap|r:%s*", ""))) end)
ns.db.objectiveCoords[2524] = {}
local function Look()
  for r = 1, 2 do
    now = now + 1
    for i = 1, #made do local f = made[i]; if f:IsVisible() and f.scripts.OnUpdate then f:Fire("OnUpdate", 1) end end
    ticker()
  end
  for i = 1, #made do local f = made[i]
    if f:IsVisible() then
      if f.kind ~= "Frame" and f.scripts.OnEnter then f:Fire("OnEnter") end
      Keep(f.text)
    end
  end
end
local O = ns.Options
for _, cfg in ipairs(ns.MapConfig.list) do
  O:Open("Players"); O:StartPreview(cfg); Look()
  for i = 1, ns.Objectives.count do ns.Objectives:ShowTooltip(ns.Objectives.markers[i]) end
  for _, c in ipairs(ns.Callouts.buttons) do if c:IsShown() then c:Fire("PostClick", "LeftButton"); Look() end end
  if ns.Objectives.count > 0 then ns.Callouts:OpenDropdown(ns.Objectives.markers[2]); Look(); ns.Callouts.menu:Hide() end
end
for _, page in ipairs(O.allPages) do O:ShowPage(page.id); Look(); assert(page.frame:IsShown()) end
for _, w in ipairs({ "battlegrounds", "window", "players", "bases", "buttons", "chat" }) do SlashCmdList.BGQUICKCALL("options " .. w) end
O:OpenTextEditor(); Look()
for _, c in ipairs({ "help", "lock", "unlock", "keys", "base nowhere", "format nothing", "format {base} {call}", "preview zz", "resetall" }) do SlashCmdList.BGQUICKCALL(c) end
for k, v in pairs(_G) do if type(k) == "string" and k:find("^BINDING_NAME") then Keep(v) end end
for k, v in pairs(ns) do if type(v) == "table" then for _, e in ipairs({ "lastError", "createError", "error" }) do
  if rawget(v, e) then error(k .. "." .. e .. ": " .. tostring(v[e])) end end end end
''')
# What may stay: names, commands and texts the player wrote.
ALLOWED = r'Runa Vale|Grim Hollow|nowhere|all good|LOST|CallMap|preview ab \| wsg \| av \| di|\{base\}|\{call\}'
MARKED = '%s[^%s%s]*%s' % (OPEN, OPEN, CLOSE, CLOSE)
left, seen = set(), 0
for t in lua.globals().texts.keys():
    seen += 1
    rest = re.sub(r'\|c[0-9a-f]{8}|\|r', '', t)
    while re.search(MARKED, rest):
        rest = re.sub(MARKED, '', rest)
    if re.search('[A-Za-z]', re.sub(ALLOWED, '', rest)) and rest not in ('L', 'x', 'v'):
        left.add(t)
assert not left, ('not translatable:', left)
assert seen > 300, seen

# A half finished file: empty and missing lines show in English.
lua = load_addon('koKR', 'local _, ns = ...\nlocal L = ns.NewLocale("koKR")\nL["SAFE"] = "OK"\nL["HELP"] = ""')
lua.execute('assert(ns.L["SAFE"] == "OK" and ns.L["HELP"] == "HELP" and ns.L["LOST"] == "LOST")')
# Another language's file does nothing.
lua = load_addon('deDE', 'local _, ns = ...\nassert(ns.NewLocale("koKR") == nil)')
print(len(used), 'texts,', seen, 'different lines seen')
print('ok')
