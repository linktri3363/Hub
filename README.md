# Hub

A small **Hub** button for Windower 4. Click it to open a list of every addon in your Windower
`addons` folder, with **L**oad, **R**eload and **U**nload buttons for each one.

- **Green** names are loaded right now.
- Click the little box at the left of a row to **pin** that addon to the top.
- Right-click a name to **hide** it. **Show hidden** brings hidden ones back.
- **GS: reload job** reloads your GearSwap job file (`//gs reload`).
- Scroll the list with the mouse wheel. Drag the window by its title bar.
- Works with a controller too: see **Controller mode** below.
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

## Controller mode (PS5 or any controller)

Run the Hub from your controller, no mouse needed.

| Button | What it does |
|---|---|
| **Select** (the small Create button on a PS5 pad) | Turn controller mode on. A gold ring goes around the **Hub** button. Press it again to give the controller back to the game |
| **D-pad** | Move the ring. On the buttons, left/right moves between **Hub**, **SM** and **Warp**. In the window, it moves between buttons, and the list scrolls when you go past the top or bottom |
| **X** | Click whatever the ring is on. On the Hub button, it opens the Hub |
| **O** | Back out one level: **Startup order** goes back to all addons, then the window closes and the ring goes back to the Hub button |

- Only **Select** switches modes. **O** never hands the controller back to the game.
- While controller mode is on, a small gold **controller icon** shows next to the Hub button.
- Windows you opened stay open when you go back to the game.
- While controller mode is on, **your keyboard doesn't reach the game** (the Hub turns on Windower's
  `keyboard_blockinput`). That is what stops the D-pad from also turning the camera. Your mouse still works.
- Ways out, any of them: press **Select** again, click the gold **controller icon**, type `//hub pad`
  in the Windower console, or leave it alone for 60 seconds and it turns itself off
  (`pad_idle` in the Hub's settings file; 0 = never). Unloading the Hub or logging out also turns it off.

### Quick setup: use the shared Steam layout

Linktri shared his Steam layout, so you can skip building one yourself.

1. **Add FFXI to Steam.** In Steam: *Games > Add a Non-Steam Game to My Library*, then pick `Windower.exe`.
   Keep the shortcut's name as **Windower** (Steam uses the name to find shared layouts).
2. Right-click **Windower** in your library: *Manage > Controller layout*.
3. Click your current layout, then **Community Layouts**, and pick
   **FFXI -LinkUI Hub Addon Controller Interface**. Apply it.
4. In FFXI's config tool (*FINAL FANTASY XI Config > Gamepad*), turn on **XInput**, then set your buttons.
5. Start FFXI by launching **Windower from Steam**, and load the Hub.
6. If you used an older Hub before, type `//hub pad key home ctrl+shift+alt` once.

Press **Select** in game: the gold ring and controller icon show up. Press it again to go back to the game.

Can't find the layout? Steam doesn't always list community layouts for non-Steam games. Build it yourself
with the steps below; it takes about 10 minutes.

### Setting it up with Steam Input (one time)

Windower addons can't read controller buttons, only keyboard keys. So Steam Input changes a few buttons
into keys while you are in the menus, and Select tells the Hub when that starts and stops.

1. **Add FFXI to Steam.** In Steam: *Games > Add a Non-Steam Game to My Library*, then pick `Windower.exe`.
2. **Open its controller layout.** Right-click it in your library: *Manage > Controller layout*.
   Start from the **Gamepad** template, so every button acts like a normal controller.
3. **Make a layer.** In the layout, go to *Action Sets*, add an **Action Layer**, and name it `UI Menus`.
4. **In the `UI Menus` layer**, set only these (leave the rest alone, so they still work as normal).
   Click a button, then pick its key from the tabs at the top of the picker:
   - D-pad up / down / left / right: the **arrow keys** (on the **Numpad** tab)
   - Cross (**X**): **Enter** (on the **Keyboard** tab)
   - Circle (**O**): **Esc** (on the **Keyboard** tab)
   - Create (**Select**): first **Remove Layer: UI Menus** (on the **Action Sets** tab). Then add four more
     commands to the same button: **Ctrl**, **Shift** and **Alt** (Keyboard tab) and **Home** (Numpad tab).
     See "More than one command on a button" below.
5. **In the main (default) set**, set Create (**Select**) to **Add Layer: UI Menus** (Action Sets tab),
   plus **Ctrl**, **Shift**, **Alt** (Keyboard tab) and **Home** (Numpad tab).
6. **In FFXI's config tool** (*FINAL FANTASY XI Config > Gamepad*), turn on **XInput** so the game reads
   Steam's controller, then set your buttons the way you like them. Steam shows your pad to the game as an
   Xbox-style controller, so you may need to redo your button setup once.
7. **Start FFXI from Steam** (launch the Windower shortcut you added), then load the Hub.

Now Select turns the layer on and presses Ctrl+Shift+Alt+Home (the Hub turns controller mode on).
Select again turns the layer off and presses it again (the Hub turns it off). Plain Home on your keyboard still works as normal.

**More than one command on a button:** after you set the first command on Create, go back to the button list.
Next to Create's command there is a small **+** (or open the gear icon next to it and pick
**Add extra command**). That adds an empty slot. Click it and pick the next key. Repeat until Create has the
layer command plus Ctrl, Shift, Alt and Home. Steam presses them all together.

**A different combo:** `//hub pad key <key> <mods>`, for example `//hub pad key pgup ctrl+alt`, or
`//hub pad key pgup none` for the key alone. Keys: `home`, `end`, `pgup`, `pgdn`, `delete`, `f9` to `f15`, or a DIK number.
Avoid Insert (opens the Windower console). Steam's key picker has no Scroll Lock or Pause.

**If the two ever get out of step** (for example, you reloaded the Hub while the layer was on), type
`//hub pad` once to flip just the Hub back in line.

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
| `//hub pad [on\|off]` | Turn controller mode on or off (Select normally does this). While it's on, keyboard input to the game is blocked |
| `//hub pad key <k> [mods]` | Which keys switch controller mode: default `home` with `ctrl+shift+alt`. Keys: `home`, `end`, `pgup`, `pgdn`, `delete`, `f9` to `f15`, or a DIK number |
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
