# CallMap 1.1.0
**Battleground Map and Quick Calls** (formerly BG QuickCall)

## Upgrading from BG QuickCall

Install the `CallMap` folder in `_forever_\Interface\AddOns\` and delete the old
`BG QuickCall` folder. Your settings carry over when the old saved settings file
`WTF\Account\<account>\SavedVariables\BG QuickCall.lua` is copied as `CallMap.lua`
in the same folder (done for you on this PC). Key bindings stay. Commands
start with `/cm` or `/callmap`; the old `/bgqc` still works.


Battleground map for WoW Forever 1.60.1 (interface 16001) with teammate
markers, objective ownership, automatic "where am I" detection and one-click
callouts ("[Blacksmith] 2 INC").

## Translations

All text is in `Locales\enUS.lua`. Copy that file to translate CallMap; the
steps are at the top of it. Lines without a translation show in English.

## New in 0.7.3

- The buttons under the map work when no base is detected: the call names the
  game's own area name for where you stand ("[Icewing Pass] 2 INC"). Before,
  they did nothing then, and stayed dead for the whole fight.
- Combat starting right after a call no longer leaves the buttons stuck on
  "wait (anti-spam)" until the fight ends.

## New in 0.7.2

- Capture timers no longer print on each other or on other bases: each goes
  above, below, right or left of its base, wherever it's free.
- Alterac Valley: teammate dots 70 % of their size (cfg.teammateScale).
- Base menu: TIMER has its own full-width row and shows the time it will post
  ("POST TIMER 3:58").

## New in 0.7.1

- Timers survive a /reload again: the match clock now comes from
  C_PvP.GetActiveMatchDuration (the old call isn't on Forever, so nothing was saved).
- Base menu rows fill the menu's width, split like the bar (AV: 2 5+ 10+ HELP /
  SAFE LOST TIMER).
- TIMER can't be in the menu during combat: a secure click can't read the clock.

## New in 0.7.0

Ideas taken from BattlegroundMapForever 6.1.8 (MIT, me0wg4ming). None of it
seen in a match yet.

- **Map clicks in combat.** Left-click a base: its menu opens in combat too
  (no TIMER button in combat). Warsong Gulch: click the map where the enemy
  flag carrier is to post "[Enemy base] EFC" / "[Mid] EFC" / "[Our base] EFC",
  in combat too. A secure snippet writes the macro at the click. While in
  combat the map can't be panned, zoomed, moved, resized or closed. Option:
  "Map clicks work in combat".
- **Flag carrier row** (WSG, Darkspear) above the buttons: EFC and FC with
  health. The EFC comes from the game's arena1/arena2 tokens, so health shows
  even far away. Left-click the EFC to target, right-click to ping him. Right-click
  our FC to ping him (assist). Keys: "Target enemy flag carrier", "Ping enemy
  flag carrier", "Ping our flag carrier". Carriers are also
  picked up from the flag icon the game puts on units (joined late).
- **Alterac Valley attacker from the icon.** Fixed table of the game's icon
  numbers (graveyard 4/14, tower 9/12 = assaulted by Alliance/Horde, 55 burnt).
- **Res in 0:17** in the status line while you are dead.
- **Expected final score** in the estimate tooltip and the posted estimate.
- **Darkspear flag:** "Flag back in" counts 20 s, then "Flag back any second" for 5 s.

## Join popup timer

When a battleground queue pops, a box under Blizzard's "enter battleground"
popup counts down the time the game gives you to enter ("Enter in 0:32",
yellow under 20 s, red under 10 s), from GetBattlefieldPortExpiration. If the
popup isn't on screen it sits at the top of the screen with the battleground's
name. Turn it off with "Join popup timer" in the options.

## Battlegrounds

The addon recognises the battleground from the instance and loads its config
from `Maps\`. Each one works differently:

- **Arathi Basin**: five bases with ownership colours and capture timers.
  Buttons: 1 2 3 4 5+ HELP, second row SAFE LOST.
  The title shows the estimated result, "Win ~3:40" or "Loss ~3:40", from the
  score display: points per tick and seconds between ticks, so it counts down
  steadily between ticks (bonus points are ignored). Arathi Basin uses the
  Forever scoring table (+10 every 12/9/6/3 s for 1-4 bases, +30 every second
  with 5), so the estimate is right the moment a base flips; the ticks that
  follow confirm or correct it. Scores and base counts come from the game's
  own score widgets (7467, 1645) when present, else from any score display.
  Bases are matched by the game's POI ids, so names in other languages work.
  Numbers and ids come from the Capping addon, not yet checked in game.
  Hover the title for both scores and rates; click it to post the estimate in
  battleground chat ("Estimate: we lose in ~10:40 (1200 vs 1350)"). Also in
  Darkspear Islands. A base being captured gets a ring that fills in the
  attacker's colour, clockwise from the top, as the capture timer runs.
- **Warsong Gulch**: no bases. Flags are drawn where the game reports them,
  and a line at the top shows who carries each flag ("EFC Name 0:13    FC Name 0:05"),
  only while a flag is out, read from the battleground announcements. After a
  capture it shows "Flags back in 0:12" (Darkspear Islands: "Flag back in 0:23").
  Before the gates open the title counts down "Gates open in 0:45" (any BG). Callout
  areas are the two flag rooms and Mid. Buttons: just HELP and SAFE
  in one row (the map and flag line do the rest).
  Areas are said from your side: "Our base", "Mid", "Enemy base".
- **Alterac Valley**: every tower, bunker, graveyard and mine the game puts on
  the map, with smaller markers. Ownership is learned from the battleground
  announcements during the match. Groups are big here, so the buttons are
  2 5+ 10+ HELP, second row SAFE LOST.
  Names are shortened here ("S. Bunker", "Stonehearth GY").

- **Battle for the Darkspear Islands**: the four capture points the game puts
  on the map, ownership learned as in Alterac Valley, and the middle flag drawn
  where the game reports it. The flag carrier line appears once the game's flag
  announcement wording has been recognised. Buttons: 1 2 3 4 5+ HELP, second
  row SAFE LOST (no flag carrier buttons: the flag line already shows the carrier). Its map is remembered after your first match, which makes
  `/cm preview di` work.

Each battleground keeps its own window size, zoom and view (Warsong Gulch and
Alterac Valley start tall and narrow). Capture timers use the map's real time
(Arathi Basin 60 s, Alterac Valley 300 s); a base already under attack when you
arrive gets no countdown, because its start is unknown. Assaults you saw start
keep their countdown through a /reload in the same match.
A base that only drops off the map for a moment while the game swaps its
icon, or a map that is briefly lost on a zone change, keeps its timer.
Base names show only when the mouse is over a marker (setting "Base names on
hover"), so the map stays clean.
`/cm bases` lists every base with its state, how long, and time left.

Other battlegrounds get no config; `/cm show` opens a plain map there.

## Install

1. Close WoW (or be ready to `/reload`).
2. Copy the whole `CallMap` folder to
   `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
   so the result is `...\AddOns\CallMap\CallMap.toc`.
3. Enable it on the character screen (AddOns button).
4. `/cm preview` shows Arathi Basin with a made-up match outside a battleground. The same
   command again closes it.

## Settings

Type `/cm options`, or use the button under **Esc > Options > AddOns > CallMap**.
On pages that change how the map looks, a preview with a made-up match opens
beside the window. Pick the battleground for it at the bottom.
Everything is saved in the `CallMapDB` saved variable and works with the
defaults out of the box.

- **Battlegrounds**: open the map in battlegrounds, one box per battleground
  (untick one to keep the map closed there), hide outside battlegrounds, join
  popup timer, estimated winner.
- **Window**: size, zoom, text size, opacity, move, lock, remember position.
- **Players**: your own marker (small facing arrow, or a dot with a gold
  centre); teammates as class dots / class icons / portraits, names always / on
  mouseover / hidden, dead and offline appearance.
- **Bases and flags**: marker size, names on hover, ownership colours, contested
  ring and timer, flags and the carrier line, base detection.
- **Buttons**: show/hide each callout, position, colour, labels (Edit labels),
  button size and spacing, last callout display, keyboard shortcuts (Set keys).
- **Chat**: channel, message format (must contain `{call}`), cooldown,
  sounds (sent / blocked / teammate INC).
- **Reset all settings** is at the bottom left and asks for a second click.

Key bindings: **Esc > Options > Keybindings > CallMap**
(`/cm keys` lists the current ones).

## Using it

- Drag the title bar (or the window edge, or Alt + drag on the map) to move,
  the corner grip to resize; `L` locks. Each battleground remembers its own
  window spot and size.
- Mouse wheel zooms; drag the map to pan when zoomed in.
- Left-click a base: callout menu for that base. A base under attack also gets a
  TIMER button there that posts its countdown ("[Farm] Horde caps in 0:42", or "[Tower Point] capped in 0:33" when the attacking team is not known; in Alterac Valley just "[Tower Point] in 0:33"). Right-click: set it manually
  as "your" base.
- Click the place name in the title bar to pick where you are from a list
  (also the way to choose a Warsong Gulch area by hand).
- Buttons under the map send the call for the base you are at. They show
  just the number (1, 2, 3, 4, 5+); the chat message still says "[Farm] 2 INC".
  Both texts can be changed in Settings > Buttons > Edit labels.
- Each battleground has its own button set and rows (see Battlegrounds above).
  Each row shares the full width. All buttons can be turned off, recoloured,
  relabelled and bound to keys; a button a battleground doesn't use is hidden there.
- The buttons are secure macro buttons: your click runs "/i [Farm] 2 INC" the
  same way an action-bar macro would. Addons may not send battleground chat
  themselves on Forever, so this is the allowed way. Nothing is ever sent
  automatically.
- In combat the game freezes these buttons: they keep calling the base you were
  at when combat started (the status line says so if you have moved). They
  update as soon as combat ends. The base menu on the map opens only out of
  combat; the buttons under the map always work.

## Slash commands

`/cm help` lists all of them. Useful ones: `show`, `hide`, `lock`, `options`,
`keys`, `preview ab | wsg | av | di`, `status`, `probe`, `bases`, `poi`, `chat`,
`learned`, `pos`, `resetall`.

## Files

Util, Config (defaults), MapData, MapConfig + Maps\ArathiBasin, WarsongGulch,
AlteracValley, DarkspearIslands (per-battleground config), MapFrame, Units (teammates),
Objectives (bases/towers), Flags (WSG), BGChat (battleground announcements),
BaseDetector, Callouts, Carriers (flag carrier row), MapClicks (map clicks in combat), Score (estimated winner), Diagnostics, Demo (the made-up match in the preview), OptionsWidgets (controls for the settings pages), Options (settings pages), OptionsWindow (the settings window), Core (events,
slash), Bindings.xml.
