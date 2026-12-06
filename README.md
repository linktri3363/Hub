# Hub

A small **Hub** button for Windower 4. Click it to open a list of every addon in your Windower
`addons` folder, with **L**oad, **R**eload and **U**nload buttons for each one.

- **Green** names are loaded right now.
- Click the little box at the left of a row to **pin** that addon to the top.
- Right-click a name to **hide** it. **Show hidden** brings hidden ones back.
- **GS: reload job** reloads your GearSwap job file (`//gs reload`).
- Scroll the list with the mouse wheel. Drag the window by its title bar.
- Drag the **Hub** button anywhere. Its spot is saved.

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
| `//hub button` | Show or hide the button (`//hub` still opens the window) |
| `//hub reset` | Move the button and window back to where they started |
| `//hub check` | Re-read what's loaded, and say whether the `lua list` reply could be read and hidden |

The Hub won't unload itself, so you can't lose the button by accident. It can reload itself.

## Tests

`linkui.lua` is a copy of the shared LinkUI window toolkit (also used by MacroBuilder, bluGuide,
AutoControl and Forge). Its version is at the top of the file.

`pip install lupa`, then from this folder: `python tests/run.py tests/test_hub.lua`

## License

MIT. By Linktri @ Asura.
