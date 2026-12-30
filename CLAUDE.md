# CallMap (formerly BG QuickCall)

Battleground map and one-click callouts for WoW Forever 1.60.1 (Interface 16001). Version 1.0.3.
Arathi Basin, Warsong Gulch, Alterac Valley and Battle for the Darkspear Islands.

Also read the global skill `wow-forever-addons` (`~\.claude\skills\wow-forever-addons`) before changing code. It holds the client facts shared by all of Skeide's addons. This file holds what is specific to CallMap.

## Workflow

- **This folder is the source of truth**: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\CallMap`, git, branch `main`, GitHub https://github.com/saasgard/CallMap (public). Push `main` when Skeide asks. Releases: push a tag `vX.Y.Z` only when Skeide says so; `.github/workflows/release.yml` runs BigWigsMods/packager with the `CF_API_KEY` secret (Skeide sets it, never Claude) and uploads to CurseForge 1850433 and GitHub releases. `.pkgmeta` lists what the zip leaves out; `CHANGELOG.md` is the release notes.
- The game loads `_forever_\Interface\AddOns\CallMap`. Never edit there. It is only a deployed copy.
- Cycle: edit here, commit, deploy, Skeide runs `/reload` in game and reports back (Claude can't test in game).
  ```powershell
  powershell -ExecutionPolicy Bypass -File "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\CallMap\tools\deploy.ps1"
  ```
  `deploy.ps1` mirrors (robocopy /MIR) runtime files to AddOns and skips `.git`, `tools`, `tests`, `dist`, `art`, `branding`, `CHANGELOG.md`, `CURSEFORGE.md`, `CLAUDE.md` and dotfiles. `LICENSE` ships, like Postmann and FlashCD. Files deleted here are deleted in AddOns too.
- Don't develop in the cloud. The old cloud copies (`/mnt/project-files/bg-quickcall`, `/mnt/project-files/callmap`) are history only and older than this folder.
- New `.lua` files must be added to `CallMap.toc` in load order. `/reload` picks up new files on this client.
- Bump `## Version` in the .toc and the README heading together.
- Saved variables and old names: see "Rename compatibility" below.

## Skeide's decisions (don't undo without asking)

- **No copied code from other addons, ever** (2026-12-04). Facts and ideas only, written our own way, with the source credited in a comment. Before shipping, check new work against the reference addons with a normalized line diff.
- **Own branding.** Art is original (see `branding/BRAND.md`), mint `|cff3ddcc4` and amber `|cffffb627`. No Blizzard art or logos.
- **Nothing is sent automatically.** Every chat post is a real click or keybind on a secure macro button (`/i [Farm] 2 INC`). Addons can't send battleground chat themselves on Forever.
- **Button sets per battleground** (in `Maps\*.lua`, `calls` and `secondRow`):
  - Arathi Basin: `1 2 3 4 5+ HELP`, second row `SAFE LOST`.
  - Warsong Gulch: only `HELP SAFE`, one row. Area calls go stale in combat, where WSG fights happen. Map clicks post EFC location instead.
  - Alterac Valley: `2 5+ 10+ HELP`, second row `SAFE LOST` (big groups).
  - Darkspear Islands: `1 2 3 4 5+ HELP` like Arathi Basin (2026-12-04), second row `SAFE LOST`. No EFC/FC buttons, the flag line shows the carrier (2026-12-01).
  - Each row shares the full width. Buttons show only the number; the chat text is still "[Farm] 2 INC".
- **WSG areas are said from your own side**: "Our base", "Mid", "Enemy base" (internally silverwing / mid / warsong).
- **Base names only on mouse hover** ("Base names on hover", 2026-12-04), so the map stays clean. AV names are shortened ("S. Bunker", "Stonehearth GY").
- **Timer wording**: AB/DI "[Farm] Horde caps in 0:42", or "[Tower Point] capped in 0:33" when the attacker is unknown. AV is just "[Tower Point] in 0:33" (towers burn, no team, no "caps").
- **Blank timer when unknown.** A base already contested when you arrive gets no countdown, never a fake 5:00; its ring is drawn whole and dimmed.
- Teammate dots coloured by class. Your own marker is a small facing arrow (0.6.15: the dot was hard to spot).
- Anti-spam cooldown 3 s by default (0-15).
- Public text (README, CurseForge, in-game) reads like a person wrote it: no em dashes, no hype.

## Forever client facts CallMap relies on

Status: **tested** = Skeide confirmed in game; otherwise from code, Capping or BattlegroundMapForever and not yet seen by us.

- Interface 16001. Check every API exists (`C_X and C_X.Y`); wrap risky calls in `pcall`.
- Secret values: names, chat text, class and more can be secret. `Util` wraps `issecretvalue`; treat secret as unknown. Never compare or index a secret.
- Two-part character names ("Bear Minimum"). Never split names on spaces.
- Names come in every alphabet. `SetFont` with one file draws boxes for Cyrillic/CJK, so `Util.Text` builds a `CreateFontFamily` per size with one file per alphabet (0.8.3, tested: CreateFontFamily exists on Forever and non-Latin names now read).
- Secure frames are locked in combat: the callout buttons keep the base they had when combat started and refresh on `PLAYER_REGEN_ENABLED`. TIMER can't be offered in combat (a secure click can't read the clock). Map can't be panned, zoomed, moved, resized or closed in combat.
- Map clicks in combat work through a secure snippet that writes the macro at click time (`MapClicks.lua`).
- Enemy flag carriers get unit tokens `arena1` / `arena2`, so EFC health shows at any range. Macros: `/target [@arena1,harm] arena1; [@arena2,harm] arena2` and `/ping [@arena1,harm] 1; [@arena2,harm] 1`.
- Match clock: `C_PvP.GetActiveMatchDuration` (the older call is missing on Forever). Used so timers survive `/reload` (fixed in 0.7.1).
- Flags: `GetNumBattlefieldFlagPositions` + `C_PvP.GetBattlefieldFlagPosition(index, uiMapID)`. Flag events from `CHAT_MSG_BG_SYSTEM_ALLIANCE/_HORDE/_NEUTRAL`.
- Bases/towers: `C_AreaPoiInfo`. Positions are never hard-coded; seen ones are saved per map in `CallMapDB.objectiveCoords`.
- Res timer: `GetAreaSpiritHealerTime`. Queue pop timer: `GetBattlefieldPortExpiration`.

## Map data

| | Arathi Basin | Warsong Gulch | Alterac Valley | Darkspear Islands |
|---|---|---|---|---|
| instanceIDs | 529, 2107, 1681, 2177 | 489, 2106 | 30, 2197 (Korrak) | 2997 (Capping) |
| uiMapIDs | 1461, 1366, 93, 837 | 1460, 1339, 92, 859 | 1459, 91, 1537 | not known, learned in first match |
| Capture time | 60 s | n/a | 300 s (Forever; retail 242) | 60 s |
| Flag back | n/a | 12 s after capture | n/a | count 20 s, then "any second" for 5 s (measured 20-25 s) |
| Score widgets | 7467 (double bar, Alliance left), 1645 (bases row) | | | 7467 |

- **AB tick table** (Forever, per team): 1 base +10 every 12 s, 2 bases every 9 s, 3 every 6 s, 4 every 3 s, 5 bases +30 every 1 s. Bonus points ignored. Observed ticks correct it.
- **AB POI ids**: stables 1612/1613, blacksmith 1617/1618, lumber mill 1622/1623, gold mine 1627/1628, farm 1632/1633 (Alliance/Horde assault).
- **AB POIIcons blocks** (start index): mine 16, lumber mill 21, blacksmith 26, farm 31, stables 36. Offsets +0 neutral, +1 Alliance assaulting, +2 Alliance held, +3 Horde assaulting, +4 Horde held. Order inside a block is **untested**; chat announcements correct it.
- **AV icon numbers** (from BattlegroundMapForever, not seen by us): graveyards 15 A owned, 13 H owned, 8 neutral, 4 A assaulting, 14 H assaulting. Towers/bunkers 11 A, 10 H, 9 A assaulting, 12 H assaulting, 55 destroyed. Mines 3 A, 2 H, 1 neutral.
- **DI POI ids** (Capping): 8768 camp, 8771 ruins, 8772 tower, 8773 cove. 15v15, first to 2000. Flag announcement wording unknown, so the carrier line appears once recognised.
- **WSG areas**: Silverwing Hold (top, y < 0.27), Mid (subzone "Warsong Gulch" or blank), Warsong Lumber Mill (bottom, y > 0.73).

## Rename compatibility (keep)

- `CallMapDB` is the saved variable. `Config.lua` copies `BGQuickCallDB` into it once (copy only, the old one is left alone).
- Binding IDs `BGQUICKCALL_*`, `SlashCmdList.BGQUICKCALL` and the click bindings `CLICK BGQuickCallTargetEFC` / `BGQuickCallPingEFC` keep their old names so players' keys survive. `BINDING_HEADER_BGQUICKCALL = "CallMap"`.
- `/cm` is the main command and the one all text shows (Skeide, 2026-12-20). `/callmap`, `/bgqc` and `/bgquickcall` still work. Notes below that say `/bgqc` mean the same commands.

## Version history (from project memory, 2026-12-04)

- 0.6.24: estimate from tick math (points per tick and interval from the last two ticks; off-rhythm changes one-off; jumps of 100+ ignored); title estimate to the second, chat post rounded. Bases contested at first sight get `rec.unknownStart` and no countdown. Per-BG window size/zoom in `db.window.views` (WSG 240x330 z1.6, AV 250x420 z2, AB 320x300), pan per map in `db.window.centers`. Click the title to post the estimate. Contested ring of 32 segments in the attacker's colour. Window position saved as screen TOPLEFT with `SetDontSavePosition`. "Win/Loss ~m:ss" for AB and DI. Own marker a 16 px yellow arrow. WSG buttons HELP + SAFE (2026-11-30). WSG carrier area from y-bands, learned samples in `db.zoneSamples`, flag textures in `db.flagTextures`. Text size default 11.
- 0.6.25 (Capping facts, unverified in game): AB tick table, widgets 7467/1645, bases keyed by POI id, AV capture 300 s, score jumps over 65 = bonus, "Flags back in 0:12", "Gates open in m:ss" from `START_TIMER`.
- 0.6.26: `QueuePop.lua` "Enter in 0:32" under `PVPReadyDialog` from `GetBattlefieldPortExpiration` (values over 300 are ms, divide by 1000). Option `window.queueTimer`.
- 0.6.27: `Objectives.known` per match, unseen bases kept 20 s, a new POI at the same spot inherits the record, `/bgqc bases`.
- 0.6.28: DI buttons 1 2 3 5+ HELP / SAFE LOST, EFC and HELP FC dropped (2026-12-01).
- 0.6.29: AV short labels, markerScale 0.65, overlapping labels hidden, status "N unknown".
- 0.6.30: base names on all maps only on mouseover, hovered marker raised.
- 0.6.31: TIMER in the base click menu (Skeide chose per base over a bar button), only for contested bases with a known timer; macro refreshed every 0.25 s.
- 0.6.32: attacker from `rec.faction`, else opposite of previous owner, else "[X] capped in m:ss".
- 0.6.33: AV TIMER posts "[X] in m:ss" (`cfg.shortTimer`).
- 0.7.0 (untested in game): `MapClicks.lua` secure hit buttons on base markers plus `SecureHandlerWrapScript` open the base menu in combat; WSG secure layer posts "[Enemy base] EFC" by clicked third (`cfg.efcClicks`); map frozen in combat; option `callouts.mapClicks`. `Carriers.lua` EFC/FC row (option `callouts.carriers`). `Flags:ScanCarrierMarks` via `UnitPvpClassification`. AV `textureStates`, destroyed keeps the attacker. "Res in". Expected final score. DI flag 20 + 5 s.
- 0.7.1: `GetBattlefieldInstanceRunTime` is NOT on Forever; match clock from `C_PvP.GetActiveMatchDuration`. Saved assaults older than capture + 5 s are rejected. Menu rows follow `cfg.secondRow` and stretch. No TIMER in combat (restricted environment has no clock).
- 0.7.2: `Objectives:DeclutterTimers` puts each timer top/bottom/right/left by least overlap (sticky). AV `teammateScale` 0.7. TIMER on its own third row "POST TIMER m:ss".
- 0.7.3: with no detected base, calls use `BaseDetector:AreaFallback` (`GetSubZoneText`). `Callouts:Arm(true)` on `PLAYER_REGEN_DISABLED` skips anti-spam so buttons never freeze disarmed.
- 0.8.0: renamed to "CallMap - Battleground Map and Quick Calls".
- 0.8.1: `CallMap.tga` icon in `## IconTexture`; migration copy only.
- 0.8.2: keybinding help says Keybindings > CallMap. Rewrote the parts that were near-verbatim from BattlegroundMapForever (carrier health, arena units, macros, MatchSeconds, ResText).
- Dropped 2026-12-15: a Darkspear "Mid" callout spot at the flag (Skeide scrapped it). Learned on the way: **in DI the player position is not readable** (`lastProbe.player = "nil"`, all teammates missing; the arrow comes from the map engine), so DI base detection is by subzone only. The middle has no subzone: the minimap shows "Darkspear Islands" there. The game reports a POI named "Darkspear Flag" near the centre (0.511, 0.524 on map 2524).
- 1.1.0 (untested in game, 2026-12-30): translations, after a player offered Korean. `Locales\Locale.lua` (the `L` table, `ns.NewLocale`) and `Locales\enUS.lua` (every text; the English text is the key). Rules:
  - Every text a player sees goes through `L["..."]` with a plain string, and into `enUS.lua`; `python tests/test_locales.py` fails otherwise. Build sentences with `%s`, never by joining pieces.
  - Never compare or look up by a shown text. Settings pages have `page.id` (English) and `page.title` (shown); factions are "Alliance"/"Horde" in code and `MapData.FactionName` on screen.
  - Saved button texts: `callouts.defaultTexts` holds the defaults they came from, so untouched ones follow the language (`FollowLanguage` in Config.lua).
  - Diagnostics (`/cm status`, `bases`, `probe`, `poi`, `chat`, `learned`, `pos`) stay English for bug reports.
  - Still English only: the flag announcements in `Flags.lua` / `BGChat.lua` (need the real lines from `/cm chat` on that client), and the AV short names (`SHORT` in Objectives.lua).
- 1.0.4 (tested, Skeide 2026-12-30; a player reported it): AB's mine building is WMO 721 name set 5, "Farholde Iron Mine" in area 16591 "Riverglades" (WMOAreaTable/AreaTable on wago.tools, 1.60.1.71619), so the subzone inside it is not "Gold Mine". `subzones` / `areaIDs` on the objective in `Maps\ArathiBasin.lua` map it back; `C_Map.GetAreaInfo` gives the name in other languages. AB positions are not readable either (`lastProbe.player = "nil"`), so detection there is by subzone only. Test: `python tests/test_subzones.py`.
- 1.0.3 (untested in game, 2026-12-20): settings pages are own frames with own controls (`OptionsWidgets.lua`, canvas categories), built the first time they are shown. Skeide got "secret number value (execution tainted by 'CallMap')" from TextStatusBar when changing Status Text: the game's settings list reuses its row frames, and rows that had shown CallMap's proxy settings stayed tainted. After the change the same error came back naming QuestieTrace instead (2026-12-20, Status Text found through the options search box). It registers only a checkbox and a button, so the row reuse is not the whole story: the search also reads every addon's list settings. Canvas pages are skipped by both. **Never go back to `Settings.RegisterProxySetting` / `CreateCheckbox` / `CreateDropdown` / vertical layouts.**
  Also 1.0.3 (Skeide asked for an own settings window and a demo, 2026-12-20, untested in game): `OptionsWindow.lua` is the window (`CallMapSettings`, sidebar, preview buttons at the bottom, two-click reset instead of StaticPopup); the game's options hold one canvas page with a button. Pages: Battlegrounds, Window, Players, Bases and flags, Buttons, Chat; old `/cm options` names are aliases. Pages with `look = true` open the preview. `Demo.lua` gives the preview a made-up match; `Demo.On()` (= `Core.preview`) switches the data source in Units, Objectives, Flags, Carriers, Score and BaseDetector, the drawing code is shared. Nothing from the demo may be learned, saved or sent. Teammates are drawn by the Lua fallback there, as UnitPositionFrame only takes real units. `MapFrame:SetShown(false)` always ends a preview (`Core:EndPreview`). `contestedSeconds` has no control any more (all base maps have `captureSeconds`), `/cm timer` remains.
  Also 1.0.3: AV's three detail overlays are in `Maps\AlteracValley.lua` (`mapDetail`, from WorldMapOverlay/WorldMapOverlayTile on wago.tools, UiMapArt 2186) and fill in what `GetExploredMapTextures` leaves out (Skeide saw a bare map in the preview). AB, WSG and DI have no overlays.
  Also 1.0.3: the same `/cm preview` again closes the window (Skeide, 2026-12-20); refused in combat. Preview and match share size, zoom, spot and pan (`UseView`).
- 1.0.2 (untested in game): settings page "Battlegrounds" (first page, Skeide wanted it easy to find, 2026-12-17) with one box per battleground plus autoShow and hideOutside moved from General; `supportedOnly` and `/bgqc supportedonly` removed (always only configured BGs; new BGs come with an update, Skeide); `/bgqc options battlegrounds`. `behaviour.skipMaps[configID] = true` keeps the map from auto-opening there (`Core:Evaluate`); `/bgqc show` still opens it.
- 1.0.1: default window per BG is Skeide's own layout (2026-12-04, from Skeide's saved variables): AB 303x288 z1.75, WSG 240x330 z1.6, AV 251x489 z2.75, DI 253x349 z1.75 (`window` in `Maps\*.lua`; DI had none). Fresh installs start with `viewKey = "default"` (an empty `views` and the default size), so AB gets its own default; older one-size users still carry theirs over to AB.
- 1.0.0 (first full release, 2026-12-04; was 0.8.5 in development): `MapFrame:DrawExplored` draws `C_MapExplorationInfo.GetExploredMapTextures` overlays (256 px pieces, edge pieces in power-of-two files, hover-only skipped) over the base art; AV looked undiscovered without them. `/bgqc` prints the overlay count. Tested: AV shows its full map on Forever. Saved points carry the width as `[5]`; `RestorePosition` keeps the right edge when the spot was nearer the right side and the width differs (AB opened against the screen edge from AV's narrower spot). BaseDetector: a blank subzone without an `empty` area is "not at a base" (was "no data", which kept the last base); a manual pick clears when `current` changes from what it was at pick time (`manualFrom`). Skeide saw the old base stick while running between AB bases out of combat; fixed and tested.
- 0.8.4 (window spot, drag, flag line; 0.8.3 is everything before): window spot per battleground in `db.window.positions[viewKey]` (`w.point` = last dragged, fallback for a BG with none; `MapFrame.sessionPoints` when "Remember window position" is off). `UseView` calls `RestorePosition` on a BG switch. The window is moved by `MapFrame:StartMove/FollowCursor/StopMove` (cursor delta, own clamp), not `StartMoving`: the client re-anchored it at drag start and it jumped. DI first row matches AB (adds 4). Capture timers on their own child frame (overlay + 16) so teammate dots and names never cover them. FC right-click pings assist (`/ping ... 4`; ping ids 1 attack, 2 warning, 3 on my way, 4 assist, from OPie ActionBook), key `CLICK CallMapPingFC`.

## Reference addons (facts and ideas only)

Where they are: `BattlegroundMapForever_6.1.8.zip` and `REPorter-v3.1.1.zip` in Skeide's Downloads (Nedlastinger, `C:\Users\stian\Downloads`); Capping and OPie are installed in `_forever_\Interface\AddOns`. Unzip copies into the scratchpad for the normalized line diff, never into AddOns. 0.8.3-0.8.5 checked 2026-12-04: only generic one-liners match (`GetCursorPosition()`, `SetJustifyH("LEFT")`).

- REPorter 3.1.1: Alliance is the left score bar; guard for timers when joining late.
- Capping (BigWigs): widget IDs, AB tick table, AV 300 s, DI POI ids and bonus sizes.
- BattlegroundMapForever 6.1.8 (MIT, me0wg4ming): AV icon table, arena1/2 carriers, secure macro written at click time by mouse hit-test.

## Open or untested

- Tested in a DI match (0.8.3, 2026-12-04): DI first row 1 2 3 4 5+ HELP, timers drawn above teammates, EFC row with the attack ping, FC assist ping. In DI our carrier holds a friendly arena token (`[@arena1,help]`), so FC target and ping use it first. FC row shows our carrier with name, FC left-click targets them, EFC and FC pings work in combat (all tested). WSG EFC and FC buttons tested after the 0.8.3 changes. Window no longer jumps on drag start (own mover, tested). DI flag line is filled from the arena tokens when chat and marks say nothing (`Flags:FillFromTokens`, `neutral.fromToken`; token gone = line ends, not "dropped"), tested with our FC, and the line clears when the carrier loses the flag; per-BG window spots not yet confirmed. Still to check: map clicks in combat, AV icon table, DI flag timer, the score estimate.
- AB icon order inside each POIIcons block. Which side of the score display is Alliance (`Score.lua`).
- WSG subzone names (pick the area once from the title menu to learn an alias).
- Darkspear Islands map ID and flag announcement wording.
- Author name is **Skeide** (.toc, LICENSE, code comments). 
- Licence: MIT, "Copyright (c) 2026 Skeide", same file as Postmann and FlashCD (2026-12-04).
- CurseForge project id 1850433 (`## X-Curse-Project-ID` in the .toc). First upload: `v0.8.2-beta` on 2026-12-04; first full release `v1.0.0` the same day (a tag with `-beta` makes a CurseForge beta, `-alpha` an alpha, plain `vX.Y.Z` a release). `CURSEFORGE.md` and `branding/curseforge-summary.txt` are ready for the page.
- Tests: `python tests/test_options.py` (lupa, fake frames) compiles every file and works every settings control. `python tests/test_locales.py` checks the texts and every language file, and runs the addon in a made-up language. `tests/fake_wow.py` holds the fake frames. `python tests/test_demo.py` runs the whole addon with fake frames: the preview in each battleground, that every look setting changes what is drawn, opening and closing. A new look setting must show in the preview or go in its `NOT_DRAWN` list.

## Files

Locales\ (all text), Util, Config (defaults), MapData, MapConfig, Maps\ (one config per battleground), MapFrame, Units (teammates), Objectives (bases, towers, timers, rings), Flags, BGChat (announcements), BaseDetector, Callouts (secure buttons), Carriers (flag carrier row), MapClicks, Diagnostics, Score (estimate), QueuePop, Demo (the preview's made-up match), OptionsWidgets (own controls for the settings pages), Options (pages), OptionsWindow (the window), Core (events, slash). `branding/` holds the logo, banner, icons, SVG sources and the generator (`branding/src`, `node render.js`, needs Playwright).
