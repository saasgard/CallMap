![CallMap banner](BANNER_IMAGE_URL)

CallMap is a battleground map for WoW Forever (1.60.1) with buttons that post callouts to battleground chat. Click "2" while standing at the Blacksmith and your team sees "[Blacksmith] 2 INC".

It supports Arathi Basin, Warsong Gulch, Alterac Valley and Battle for the Darkspear Islands.

## Callouts

- The buttons under the map post for the base you're standing at. Arathi Basin and Darkspear Islands have 1, 2, 3, 4, 5+ and HELP, with SAFE and LOST on a second row. Alterac Valley uses 2, 5+ and 10+ since the groups are bigger. Warsong Gulch has just HELP and SAFE.
- The addon works out which base you're at and follows you as you move between them. You can also pick it by hand from the title bar. If you aren't near one, the call uses the game's area name instead ("[Icewing Pass] 2 INC").
- The buttons are secure macro buttons, so a click works like a macro on your action bar. That's why they keep working in combat, and also why the addon never posts anything you didn't click.
- Left-click a base on the map to get a call menu for that base, in combat as well.
- A base that's being captured gets a TIMER button in its menu. It posts something like "[Farm] Horde caps in 0:42".
- You can relabel, recolour, hide or keybind every button, and change the message format, channel and cooldown.

## Map

- Teammates show as class dots, class icons or portraits. Names can be always on, on mouseover, or off.
- Bases, towers and graveyards are coloured by owner. When one is being taken, a ring fills up in the attacker's colour and a capture timer counts down beside it. Timers are drawn on top, so players standing on a base don't hide them.
- Capture timers you saw start are kept through a /reload in the same match.
- Base names only show when you hover a base, so they don't cover the map.
- Window size, zoom and position are saved separately for each battleground. Drag the title bar or the window edge to move it, or hold Alt and drag the map.
- Player names show in any alphabet, including Cyrillic, Korean and Chinese.

## Score and timers

- In Arathi Basin and Darkspear Islands the title shows who's on track to win and when ("Win ~3:40"), based on the current scoring rate. Hover it for both scores and the expected final score, or click it to post the estimate to your team.
- A "Gates open in 0:45" countdown before the start, and "Res in 0:17" while you're dead.
- When the queue pops, a countdown under the join popup shows how long you have left to enter.

## Flag carriers

- In Warsong Gulch the flags are drawn on the map. A line at the top shows who has each flag and for how long, and after a capture it counts down until the flags are back. Long names are shortened so the timers always fit.
- A carrier row shows EFC and FC health. Left-click either one to target them. Right-click the EFC to ping them for an attack, or your own FC to ping them for help. The pings have key bindings and work in combat.
- You can click the map where the EFC is to post "[Enemy base] EFC", "[Mid] EFC" or "[Our base] EFC". This works in combat too.
- In Darkspear Islands the middle flag is on the map with its respawn timer, and the line at the top shows who carries it.

## Getting started

Install it, enable it on the character screen, and join a battleground. The map opens on its own. To look at it outside a battleground, type `/callmap preview` (or `preview wsg`, `preview av`, `preview di`).

Don't want the map in every battleground? Untick the ones you don't play with it on the Battlegrounds page of the settings. `/callmap show` still opens it there when you need it.

Settings open in their own window with `/callmap options`, or from Esc > Options > AddOns > CallMap. A preview with a made-up match shows what each setting does to the map. Key bindings are under Esc > Options > Keybindings > CallMap. `/callmap help` lists the slash commands.

If you find a bug or have an idea, leave a comment.
