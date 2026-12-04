# CallMap brand note

**Name:** CallMap - Battleground Map and Quick Calls (author: Skeide)

## Mark
A mint **C** ring around an amber **waypoint diamond**, with call arcs leaving through the C's opening.
It reads as: C for CallMap, a map objective in the middle, and a call going out to the team.

Chosen to stay clear of what other BG and map addons use (checked on CurseForge 2026-12-04):
no crossed swords (BGCallouts, BattleMap, ForeverCallToWar), no speech bubbles (BG Callouts, Arathi Lookout),
no flags or pins (Rally Point, Rallypoint), no horn (CallOut), no red/blue faction split (Warcall, BG Commander),
no parchment maps, no node graphs (Arathi Lookout, Rally Forever), no screenshots (BattlegroundMapForever, Capping).
Mint and amber on deep teal-slate is a palette none of them use.

## Colours
| Role | Hex |
|---|---|
| Deep background | `#0C1C21` |
| Background highlight | `#173A40` |
| Mint (primary, "Map", rings) | `#3DDCC4` |
| Amber (accent, waypoint) | `#FFB627` |
| Contour lines | `#2A6B70` |
| Light text ("Call") | `#EEF2F3` |
| Muted text (tagline) | `#9BB3B6` |

Amber sits close to the addon's existing gold title text, so the in-game UI does not need to change.
For WoW chat or UI colour codes: mint `|cff3ddcc4`, amber `|cffffb627`.

## Wordmark
"Call" in off-white, "Map" in mint, Inter Display ExtraBold, letter spacing -2%.
Tagline in Inter SemiBold, uppercase, +18% tracking: BATTLEGROUND MAP · QUICK CALLS.
(Inter is SIL Open Font License; the PNGs embed it as pixels, no font ships with the addon.)

## Files
- `callmap-logo-400.png`: CurseForge project logo (400x400). `callmap-logo-1024.png` for larger uses.
- `CallMap.tga`: in-game icon, 64x64 32-bit TGA with alpha, simplified for small sizes (thicker strokes, no contours, one arc). TOC: `## IconTexture: Interface\AddOns\CallMap\CallMap`
- `callmap-icon-64-preview.png`, `callmap-icon-256-small-variant.png`: PNG of the small variant.
- `callmap-banner-1600x400.png`: header image for the CurseForge description.
- `callmap-wordmark-dark.png`, `callmap-wordmark-transparent.png`: horizontal logo.
- `callmap-mark.svg`, `callmap-icon-small.svg`: vector sources. `src/` has the generator (`node render.js`).
- `preview/icon-sizes.png`: icon at 64/32/20/16 px on dark and light.

All artwork is original vector work. No Blizzard art or logos.
