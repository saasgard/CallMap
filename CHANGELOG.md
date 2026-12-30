# CallMap 1.1.0

- CallMap can be translated. All its text is in `Locales/enUS.lua`, with the steps at the top of the file. The game's language decides which one you see, and anything not translated yet shows in English.
- Button texts and calls you have not changed follow the translation. The ones you wrote yourself stay.

# CallMap 1.0.4

- Arathi Basin: calls from inside the mine say "Gold Mine" again. The game names that building "Riverglades", and CallMap posted that name.

# CallMap 1.0.3

- CallMap has its own settings window. Open it with `/cm options`, or with the button under Esc > Options > AddOns > CallMap. The settings are sorted again: Battlegrounds, Window, Players, Bases and flags, Buttons, Chat. Yours are kept.
- The preview now has a made-up match in it: teammates (some dead or offline), bases under attack with timers, flag carriers and an estimated winner. It opens beside the settings window when you are on a page that changes how the map looks, so you see each change right away. Pick the battleground at the bottom of the window, or turn it off there.
- "Lock window" in the settings updates the L in the title bar and the resize corner at once.
- Button positions count only the buttons that exist. The settings for EFC and HELP FC are gone, because no battleground shows those two buttons any more. So is the capture time setting: every battleground uses its own.
- Fixed a Lua error from the game's health and mana bars ("attempt to compare a secret number value, execution tainted by 'CallMap'"). It came when you changed Status Text in the game's options after looking at CallMap's settings. CallMap's settings now use their own controls, so they look different.
- The Alterac Valley preview shows the full map instead of the bare base picture. So does a match on a character that has not explored the valley yet.
- Pressing a preview button again closes the preview. Before, it left the window open with "Not in a battleground".
- The short command is now `/cm`, and the help text uses it. `/callmap` and the old `/bgqc` still work.
- The search box in the game's options no longer finds single CallMap settings.

# CallMap 1.0.2

- New settings page **Battlegrounds** with a box for each battleground. Untick one and the map stays closed there. `/bgqc show` still opens it when you want it. "Open the map in battlegrounds" and "Hide outside battlegrounds" moved to this page too. The "Only in supported battlegrounds" option is gone: the map opens by itself only in the battlegrounds CallMap knows, and new ones will come with an update.

# CallMap 1.0.1

- New default window sizes and zoom for each battleground, from a layout that worked well in matches. Sizes you already set are kept.
- A fresh install now uses Arathi Basin's own default window instead of the general one.

# CallMap 1.0.0

First full release.

- Alterac Valley shows its full map instead of the bare, undiscovered-looking base picture.
- A battleground you have not placed the window in yet opens it where you last had it, keeping the same right edge when the window sits on the right side of the screen. Before, a wider window ran off the screen and got pushed against the edge.
- The place in the title no longer sticks to the last base while you run to the next one. A base you picked by hand now lets go once you move on.

# CallMap 0.8.4

- Each battleground remembers where you put the window, like it already did for size and zoom.
- The window no longer jumps when you start dragging it.
- The flag line at the top of the map stays on one line: EFC on the left, FC on the right, a long name is cut short so the timers always show.
- Darkspear Islands: the flag line shows who carries the flag even before CallMap knows the game's flag messages.

# CallMap 0.8.3

- Darkspear Islands has the same first row of buttons as Arathi Basin: 1 2 3 4 5+ HELP.
- Capture timers are always drawn on top, so players standing on a base no longer hide them.
- Right-click our flag carrier in the carrier row to ping him for the team (assist). There is a key binding for it too.
- Left-clicking our flag carrier targets him in Darkspear Islands even when his name is not known yet.
- Names in Cyrillic, Korean and Chinese show as letters instead of boxes.
- The window is easier to move: drag anywhere on the title bar, the window edge or the status line, or hold Alt and drag the map. Dragging a locked window tells you how to unlock it.

# CallMap 0.8.2

- The key bindings are under Keybindings > CallMap.
- The flag carrier row, the match clock and the res timer were rewritten from scratch.

# CallMap 0.8.1

- CallMap has its own icon in the addon list.

# CallMap 0.8.0

- BG QuickCall is now called CallMap. Your settings and key bindings carry over, and `/bgqc` still works next to the new `/callmap`.

# BG QuickCall 0.7.3

- The buttons under the map work when no base is detected. The call names the game's own area name for where you stand.
- Combat starting right after a call no longer leaves the buttons stuck on "wait (anti-spam)" until the fight ends.

# BG QuickCall 0.7.2

- Capture timers no longer print on top of each other or on other bases.
- Alterac Valley: teammate dots are 70 % of their normal size.
- The TIMER button in the base menu has its own row and shows the time it will post.

# BG QuickCall 0.7.1

- Timers survive a /reload again.
- The rows in the base menu fill its width.

# BG QuickCall 0.7.0

- Click a base on the map to open its menu, also in combat. In Warsong Gulch, click where the enemy flag carrier is to post it.
- A flag carrier row with health for Warsong Gulch and Darkspear Islands. Click the enemy carrier to target him, right-click to ping.
- Alterac Valley shows who is attacking a tower or graveyard from its icon.
- "Res in 0:17" while you are dead, and the expected final score in the estimate.
