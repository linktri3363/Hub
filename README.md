# Hub

A small **Hub** button for Windower 4. Click it to open a list of every addon in your Windower
`addons` folder, with **L**oad, **R**eload and **U**nload buttons for each one.

- **Green** names are loaded right now.
- Click the little box at the left of a row to **pin** that addon to the top.
- Right-click a name to **hide** it. **Show hidden** brings hidden ones back.
- **GS: reload job** reloads your GearSwap job file (`//gs reload`).
- Scroll the list with the mouse wheel. Drag the window by its title bar.
- Hub also gives you two command buttons, **SM** (Silmaril start/stop) and **Warp** (`//warp`), in the same row; see the commands below.
- Drag the **Hub** button anywhere. Its spot is saved. Drop it next to the EB2, SB, Trust or DI button and it snaps flush beside, above or below it (all of them are the same size).

## Startup list (init.txt)

Windower loads addons at startup from the `lua load` lines in `Windower/scripts/init.txt`, top to
bottom. The Hub can change those lines for you.

- **A** box on each row: blue **A** means it loads at startup. Click to turn that on or off.
- **Save loaded as startup**: makes your startup list match what's loaded right now. Click it twice
  (the first click asks you to make sure).
- **Startup order**: shows only your startup addons, in the order they load, with **^** and **v**
  to move one up or down. A gold `wait` row shows where a `wait` line is: addons under it load
  that many seconds later.

What it changes, and what it doesn't:

- It only touches `lua load` and `lua l` lines. Binds, aliases, plugin loads, comments and
  everything else stay exactly as they are.
- Turning an addon off puts `// ` in front of its line instead of deleting it. Turning it back on
  takes the `//` off, so it keeps its old spot. A brand-new one is added after your last
  `lua load` line.
- Before every save, the old file is copied to `scripts/init.txt.bak`. The first time the Hub ever
  saves, it also keeps `scripts/init.txt.hub-original`, which it never changes again.
- `//hub restore` swaps `init.txt` and `init.txt.bak`, which undoes the last save. Run it again to
  redo the save.
- The Hub never turns off its own line, so the button always comes back.
- `init.txt` is the same for every character.

## How it knows what's loaded

When you open the Hub, and again a moment after you load, reload or unload something, it quietly
runs `lua list` and reads the reply. The reply never shows up in your chat log. If you load or unload
an addon by typing, open the Hub (or click **Refresh**) and it catches up.

## Install

1. Put the `Hub` folder in `Windower/addons/` (clone it with GitHub Desktop, or download it).
2. In game: `//lua load hub`
3. To load it every time, add `lua load hub` to `Windower/scripts/init.txt`.

## Commands

| Command | What it does |
|---|---|
| `//hub` | Open or close the Hub |
| `//hub lock` / `//hub unlock` | Stop the button from being dragged (a click still opens the Hub) |
| `//hub button` | Show or hide the button (`//hub` still opens the window). **[Btn]** in the Hub window's title bar does the same |
| `//hub reset` | Move the button and window back to where they started |
| `//hub sm [on\|off\|auto\|reset]` | The **SM** button: click sends `//sm start`, click again `//sm stop`; right-click always sends `//sm stop`. `auto` (the default) shows it when Silmaril is in your addons folder |
| `//hub warp [on\|off\|auto\|reset]` | The **Warp** button: click sends `//warp`. `auto` (the default) shows it when warp or superwarp is in your addons folder |
| `//hub check` | Re-read what's loaded, and say whether the `lua list` reply could be read and hidden |
| `//hub save` | Save what's loaded now as your startup list (same as the button, no second click) |
| `//hub restore` | Undo the last startup save (swaps `init.txt` with `init.txt.bak`) |

The Hub won't unload itself, so you can't lose the button by accident. It can reload itself.

## Tests

`linkui.lua` is a copy of the shared LinkUI window toolkit (also used by MacroBuilder, bluGuide,
AutoControl and Forge). Its version is at the top of the file.

`pip install lupa`, then from this folder: `python tests/run.py tests/test_hub.lua`

## License

MIT. By Linktri @ Asura.
