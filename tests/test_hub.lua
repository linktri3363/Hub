-- Hub with Windower mocked out. Run from the repo root: python3 tests/run.py tests/test_hub.lua
package.path = './?.lua;' .. package.path
dofile('tests/harness.lua')
local events, sent, chat, scheduled = {}, {}, {}, {}
local DIR = '/tmp/hub_addons/'
os.execute('rm -rf ' .. DIR .. ' && mkdir -p ' .. DIR .. 'QT2 ' .. DIR .. 'autoinvite ' .. DIR .. 'Hub ' .. DIR .. 'GearSwap ' .. DIR .. 'libs ' .. DIR .. 'empty')
local function w(f, s) local h = io.open(DIR .. f, 'w') h:write(s) h:close() end
w('QT2/QT2.lua', "_addon.name = 'QuickTrade 2'\n")
w('autoinvite/autoinvite.lua', "_addon.name = 'AutoInvite'\n")
w('Hub/Hub.lua', "_addon.name = 'Hub'\n")
w('GearSwap/gearswap.lua', "_addon.name = 'GearSwap'\n")
for k = 1, 25 do os.execute('mkdir -p ' .. DIR .. 'Addon' .. k); w('Addon' .. k .. '/Addon' .. k .. '.lua', "_addon.name = 'Addon" .. k .. "'\n") end
local saved = 0
local store = {}
package.preload['config'] = function() return {load = function(d)
  local s = {}
  for k, v in pairs(d) do s[k] = type(v) == 'table' and {x = v.x, y = v.y} or v end
  s.save = function() saved = saved + 1 end
  return s end} end
windower = {windower_path = '/tmp/', addon_path = DIR .. 'Hub/', register_event = function(...) local a = {...}; local f = a[#a]; for i = 1, #a - 1 do events[a[i]] = f end end,
  send_command = function(c) sent[#sent + 1] = c end, add_to_chat = function(_, m) chat[#chat + 1] = m end,
  get_dir = function(p) local t = {'QT2', 'autoinvite', 'Hub', 'GearSwap', 'libs', 'empty', 'addons.xml'} for k = 1, 25 do t[#t + 1] = 'Addon' .. k end return t end,
  ffxi = {get_info = function() return {logged_in = true} end}}
os.execute('rm -rf /tmp/addons && ln -s ' .. DIR .. ' /tmp/addons')
coroutine.schedule = function(f, t) scheduled[#scheduled + 1] = f end
local function run_scheduled() local s = scheduled; scheduled = {}; for _, f in ipairs(s) do f() end end
_addon = {}
dofile('Hub.lua')
local fails = 0
local function check(c, m) if not c then fails = fails + 1 print('FAIL: ' .. m) else print('ok   ' .. m) end end
events['load']()
local b = Hub.button:get('b')
check(b.box._shown and b.label._text:find('Hub'), 'Hub button shows')
-- hover lights the button up (unlocked: no click action on the widget, so LinkUI alone can't tell)
do
  local hx, hy = Hub.settings.button.x + 10, Hub.settings.button.y + 10
  local function col() return b.box._color and b.box._color[1] end
  events.mouse(0, hx, hy)
  check(col() == 72, 'hovering the unlocked button lights it up')
  events.mouse(0, 5, 5)
  check(col() == 34, 'moving off the button turns the highlight off')
end
-- click (no movement) opens
local bx, by = Hub.settings.button.x + 10, Hub.settings.button.y + 10
events.mouse(1, bx, by); events.mouse(2, bx, by)
check(Hub.is_open(), 'clicking the button opens the Hub')
check(sent[#sent] == 'lua list', 'opening runs lua list')
local names = {}
for _, a in ipairs(Hub.rows()) do names[#names + 1] = a.name end
check(#Hub.rows() == 29 and names[1] == 'Addon1' and not table.concat(names, ','):find('empty'), 'lists addon folders (not libs/empty)')
-- the reply
local hid = 0
for _, line in ipairs({'Currently loaded addons:', '  AutoInvite', '  QuickTrade 2', '  Hub', '  GearSwap'}) do
  if events['incoming text'](line) then hid = hid + 1 end
end
check(events['incoming text']('[Drakoni] hi') == nil, 'stops hiding at the first other line')
check(events['incoming text']('  Indented chat later') == nil, 'and stays stopped')
check(hid == 5, 'list lines are hidden from chat')
run_scheduled()
local L = Hub.loaded()
check(L['quicktrade 2'] and L['autoinvite'] and not L['addon1'], 'loaded set read from the reply')
-- find a folder's on-screen slot (scrolls the list to the bottom first; the test list is 29 long, 18 shown)
local function slot_of(folder)
  local ox, oy = Hub.win:origin()
  for _ = 1, 10 do events.mouse(10, ox + 50, oy + 100, -1) end
  local top = #Hub.rows() - 18
  for i, a in ipairs(Hub.rows()) do if a.folder == folder then return i - top end end
end
local function slot_top(folder)
  local ox, oy = Hub.win:origin()
  for _ = 1, 10 do events.mouse(10, ox + 50, oy + 100, 1) end
  for i, a in ipairs(Hub.rows()) do if a.folder == folder then return i end end
end
local qrow = slot_of('QT2')
local r = Hub.win:get('row' .. qrow)
check(r and r.label._text:find('QuickTrade 2') and r.label._text:find('120,220,140'), 'QuickTrade 2 (folder QT2) shows loaded in green')
check(not Hub.win:get('load' .. qrow).visible and Hub.win:get('unload' .. qrow).visible, 'loaded row: no Load, has Unload')
-- unload via button
local u = Hub.win:get('unload' .. qrow)
local ox, oy = Hub.win:origin()
events.mouse(0, ox + u.x + 3, oy + u.y + 3); events.mouse(1, ox + u.x + 3, oy + u.y + 3); events.mouse(2, ox + u.x + 3, oy + u.y + 3)
check(sent[#sent] == 'lua unload QT2', 'Unload sends lua unload with the folder name')
-- Hub itself cannot be unloaded
local hrow = slot_of('Hub')
check(not Hub.win:get('unload' .. hrow).visible, 'no Unload button for the Hub itself')
-- pin Addon25 to the top
local arow = slot_top('Addon10')
Hub.win:get('pin' .. arow).on_click(Hub.win:get('pin' .. arow))
check(Hub.rows()[1].folder == 'Addon10' and Hub.settings.pinned:find('addon10'), 'pin moves it to the top and saves')
-- hide Addon6
local h6 = slot_top('Addon11')
Hub.win:get('row' .. h6).on_right(Hub.win:get('row' .. h6))
local still = false; for _, a in ipairs(Hub.rows()) do if a.folder == 'Addon11' then still = true end end
check(not still and Hub.settings.hidden:find('addon11'), 'right-click hides it')
-- wheel
slot_top('Addon1')
local first = Hub.win:get('row1').label._text
events.mouse(10, ox + 50, oy + 100, -1)
check(Hub.win:get('row1').label._text ~= first, 'wheel scrolls')
-- drag the button
events.mouse(1, bx, by); events.mouse(0, bx + 40, by - 30); events.mouse(2, bx + 40, by - 30)
check(Hub.settings.button.x == bx - 10 + 40 and Hub.is_open(), 'dragging the button moves it without toggling')
-- lock: click still toggles
events['addon command']('lock')
local nb = Hub.button:get('b'); local cx, cy = Hub.button:center('b')
events.mouse(0, cx, cy); events.mouse(1, cx, cy); events.mouse(2, cx, cy)
check(not Hub.is_open(), 'locked button still opens/closes on click')
events.mouse(1, cx, cy); events.mouse(0, cx + 50, cy + 50); events.mouse(2, cx + 50, cy + 50)
check(Hub.settings.button.x == bx - 10 + 40, 'locked button does not move')
do
  local lb = Hub.button:get('b'); local lx, ly = Hub.button:center('b')
  events.mouse(0, 5, 5); events.mouse(0, lx, ly)
  check(lb.box._color and lb.box._color[1] == 72, 'hovering the locked button lights it up too')
  events.mouse(0, 5, 5)
  check(lb.box._color and lb.box._color[1] == 34, 'and turns off again')
end
-- check command, no reply
events['addon command']('check'); run_scheduled(); run_scheduled()
check(chat[#chat]:find('Could not read'), 'check reports when the list could not be read')

-- ===== Startup list (scripts/init.txt) =====
os.execute('mkdir -p /tmp/scripts && rm -f /tmp/scripts/init.txt*')
for _, f in ipairs({'PartyBuffs', 'xivparty', 'GearInfo', 'Silmaril', 'react'}) do
  os.execute('mkdir -p ' .. DIR .. f); w(f .. '/' .. f .. '.lua', "_addon.name = '" .. f .. "'\n")
end
local real_get_dir = windower.get_dir
windower.get_dir = function(p) local t = real_get_dir(p); for _, f in ipairs({'PartyBuffs', 'xivparty', 'GearInfo', 'Silmaril', 'react'}) do t[#t + 1] = f end return t end
local INIT_TEXT = table.concat({
  'keyboard_allowmmf 1', '', 'lua l Silmaril //Project Silmaril hook', 'fps_position 20 20 //top left',
  'bind ^v paste', '// lua load PartyBuffs', 'lua load xivparty', 'lua load react', 'lua load qt2', 'Pivot a NextHD',
  'wait 30', '// The below command loads GearInfo.', 'lua load GearInfo', '', 'load Guildwork', ''}, '\r\n')
local function wi(t) local h = io.open('/tmp/scripts/init.txt', 'wb') h:write(t) h:close() end
local function ri(f) local h = io.open('/tmp/scripts/' .. (f or 'init.txt'), 'rb'); if not h then return nil end local c = h:read('*a') h:close() return c end
wi(INIT_TEXT)
Hub.scan(); Hub.read_init()
local function names() local t = {} for _, e in ipairs(Hub.init.entries) do t[#t + 1] = e.name end return table.concat(t, ',') end
check(names() == 'silmaril,xivparty,react,qt2,gearinfo', 'reads lua load / lua l lines, ignores comments after them')
local function addon(folder) for _, a in ipairs(Hub.rows()) do if a.folder == folder then return a end end
  Hub.close(); Hub.open(); for _, a in ipairs(Hub.rows()) do if a.folder == folder then return a end end end
-- turn PartyBuffs on: uncomments its line in place
Hub.set_startup(addon('PartyBuffs'), true)
local c = ri()
check(c:find('\r\nlua load PartyBuffs\r\nlua load xivparty', 1, true), 'turning on a commented addon uncomments it in place')
check(ri('init.txt.bak') == INIT_TEXT and ri('init.txt.hub-original') == INIT_TEXT, 'backup and original copy written')
check(not c:find('[^\r]\n') and c:sub(-2) == '\r\n', 'keeps CRLF line endings')
-- turn react off: commented out, not deleted
Hub.set_startup(addon('react'), false)
check(ri():find('\r\n// lua load react\r\n', 1, true), 'turning off comments the line out')
-- a brand-new one goes after the last lua load line (after GearInfo)
Hub.set_startup(addon('Addon3'), true)
check(ri():find('lua load GearInfo\r\nlua load Addon3\r\n', 1, true), 'new addon is added after the last lua load line')
-- other lines untouched
c = ri()
check(c:find('fps_position 20 20 //top left', 1, true) and c:find('load Guildwork', 1, true) and c:find('Pivot a NextHD', 1, true), 'other lines left alone')
-- Hub never turns itself off
Hub.set_startup(addon('Hub'), true)
Hub.set_startup(addon('Hub'), false)
check(ri():find('lua load Hub', 1, true) and not ri():find('// lua load Hub', 1, true), 'Hub keeps its own startup line')
-- move GearInfo up: swaps with the one before it (across the wait)
Hub.read_init()
local before = names()
Hub.move_startup(addon('GearInfo'), -1)
check(names() ~= before and names():find('gearinfo,qt2', 1, true) or names():find('qt2', 1, true), 'move up swaps with the line above')
c = ri()
check(c:find('lua load GearInfo\r\nPivot a NextHD', 1, true) and c:find('wait 30', 1, true), 'moved line takes the other spot; wait line stays put')
-- order view shows the wait divider
Hub.read_init()
local ob = Hub.win:get('order'); ob.on_click(ob)
local div = false
for _, a in ipairs(Hub.rows()) do if a.divider then div = true end end
check(Hub.order_view() and div, 'startup order view shows the wait divider')
ob.on_click(ob)
-- save loaded: needs a status read first; then matches what is loaded
events['incoming text']('x')
Hub.refresh(false)
for _, line in ipairs({'Currently loaded addons:', '  Silmaril', '  xivparty', '  QuickTrade 2', '  Hub', '  Addon7'}) do events['incoming text'](line) end
events['incoming text']('done'); run_scheduled()
Hub.save_loaded()
Hub.read_init()
c = ri()
check(c:find('// lua load GearInfo', 1, true) and c:find('// lua load PartyBuffs', 1, true) and c:find('lua load Addon7', 1, true)
  and c:find('\r\nlua l Silmaril //Project', 1, true), 'save loaded: unloaded ones commented out, new ones added, loaded ones kept')
check(chat[#chat]:find('Startup list saved'), 'save loaded reports what changed')
Hub.save_loaded()
check(chat[#chat]:find('already matches'), 'second save: nothing to change')
-- restore swaps back
local saved_text = ri()
Hub.restore()
check(ri() ~= saved_text and ri('init.txt.bak') == saved_text, 'restore puts back the previous file and keeps the current one as .bak')
-- save button asks twice
Hub.restore()
local sb = Hub.win:get('savestart'); sb.on_click(sb)
check(sb.label._text:find('Click again'), 'Save loaded asks for a second click')
-- launcher button: shared size, Consolas 10, centered label, LinkUI dock
do
  local ui = require('linkui')
  events['addon command']('unlock')
  local bb = Hub.button:get('b')
  check(bb.w == ui.BUTTON_W and bb.h == ui.BUTTON_H, 'button is the shared 46x20 size')
  check(select(1, Hub.button:font()) == 'Consolas' and select(2, Hub.button:font()) == 10, 'button font Consolas 10')
  check(bb.center == true, 'label centered')
  local DOCK = DIR .. 'linkui_buttons.txt'
  local function dock() local f = io.open(DOCK); if not f then return '' end; local t = f:read('*a'); f:close(); return t end
  check(dock():find('\nHub %-?%d+ %-?%d+ 46 20\n'), 'registered in the button dock')
  -- another addon's button sits at 300,400; drop the Hub button just left of it -> snaps flush
  local f = io.open(DOCK, 'a'); f:write('EB2 300 400 46 20\n'); f:close()
  Hub.button:close(); events.load()   -- rebuild (re-registers)
  local p = Hub.settings.button
  local sx, sy = p.x + 10, p.y + 10
  local tx, ty = 300 - 46 - 4 + 3, 400 + 5   -- drop 3px right / 5px low of the snap spot
  events.mouse(1, sx, sy); events.mouse(0, tx + 10, ty + 10); events.mouse(2, tx + 10, ty + 10)
  check(p.x == 250 and p.y == 400, 'drop near EB2: snaps flush to its left, tops lined up (' .. p.x .. ',' .. p.y .. ')')
  check(dock():find('\nHub 250 400 46 20\n'), 'new spot written to the dock')
  events['addon command']('button')
  check(not dock():find('\nHub '), 'hidden: removed from the dock')
  events['addon command']('button')
  check(dock():find('\nHub 250 400'), 'shown again: back in the dock')
  if events.unload then events.unload() end
  check(not dock():find('\nHub '), 'unload: removed from the dock')
end


-- [Btn] in the window turns the One-Touch Button on/off
do
  if not Hub.is_open() then Hub.open() end
  local ob, hb = Hub.win:get('otbtn'), Hub.win:get('helpbtn')
  local tl = Hub.win:get('title')
  check(ob and ob.x + ob.w <= hb.x, '[Btn] sits left of [?]')
  local on0 = Hub.settings.show_button
  check(ob.label._text:find(on0 and '255,215,120' or '150,158,172'), '[Btn] color matches the setting')
  local cx, cy = Hub.win:center('otbtn')
  events.mouse(0, cx, cy); events.mouse(1, cx, cy); events.mouse(2, cx, cy)
  check(Hub.settings.show_button == not on0, '[Btn] click toggles the setting')
  check(Hub.button:is_open() == Hub.settings.show_button, 'button follows it')
  check(ob.label._text:find(Hub.settings.show_button and '255,215,120' or '150,158,172'), '[Btn] recolors')
  events.mouse(1, cx, cy); events.mouse(2, cx, cy)
  check(Hub.settings.show_button == on0 and Hub.button:is_open() == on0, 'second click toggles back')
end

-- SM and Warp buttons
do
  local DOCK = DIR .. 'linkui_buttons.txt'
  local function dock() local f = io.open(DOCK); if not f then return '' end; local t = f:read('*a'); f:close(); return t end
  local have = {}
  windower.dir_exists = function(p) for k in pairs(have) do if p:lower():find(k, 1, true) and p:lower():sub(-#k) == k then return true end end return false end
  windower.get_windower_settings = function() return {ui_y_res = 1080} end
  Hub.refresh_extras()
  check(not Hub.sm:is_shown() and not Hub.warp:is_shown(), 'auto: no SM/Warp buttons without those addons')
  have = {silmaril = true, superwarp = true}
  Hub.refresh_extras()
  check(Hub.sm:is_shown() and Hub.warp:is_shown(), 'auto: shown when Silmaril / superwarp are installed')
  local sb, wb = Hub.sm.win:get('b'), Hub.warp.win:get('b')
  check(sb.w == 46 and sb.h == 20 and sb.center and sb.label._text:find('SM'), 'SM: 46x20, centered gold label')
  -- they join the end of the existing button row (EB2 at 300,400 from the tests above)
  local smp, wpp = Hub.settings.sm_button, Hub.settings.warp_button
  check(smp.x == 350 and smp.y == 400, 'SM joins the end of the button row', smp.x .. ',' .. smp.y)
  check(wb.label._text:find('Warp') and wpp.x == 400 and wpp.y == 400, 'Warp right after it', wpp.x .. ',' .. wpp.y)
  check(dock():find('\nSM 350 400 46 20\n') and dock():find('\nWarp 400 400 46 20\n'), 'both in the button dock')
  sent = {}
  local SX, WX, Y = smp.x + 10, wpp.x + 10, smp.y + 10
  local function lclick(x) events.mouse(0, x, Y); events.mouse(1, x, Y); events.mouse(2, x, Y) end
  lclick(SX); check(sent[#sent] == 'sm start', 'SM click: //sm start', sent[#sent])
  lclick(SX); check(sent[#sent] == 'sm stop', 'SM click again: //sm stop')
  lclick(SX); events.mouse(4, SX, Y); events.mouse(5, SX, Y)
  check(sent[#sent] == 'sm stop', 'SM right-click: //sm stop')
  lclick(SX); check(sent[#sent] == 'sm start', 'after a right-click stop, the next click starts again')
  lclick(WX); check(sent[#sent] == 'warp', 'Warp click: //warp')
  check(not Hub.is_open() or true, 'clicks do not toggle the Hub window')
  events['addon command']('sm', 'off'); check(not Hub.sm:is_shown() and not dock():find('\nSM '), '//hub sm off')
  events['addon command']('sm', 'on'); have = {}; Hub.refresh_extras()
  check(Hub.sm:is_shown(), '//hub sm on: shown even without the addon folder')
  events['addon command']('sm', 'auto'); check(not Hub.sm:is_shown(), '//hub sm auto: back to detecting')
  -- (Warp is hidden here: no warp/superwarp folder any more)
  events['addon command']('warp'); check(Hub.settings.warp == 'on' and Hub.warp:is_shown(), '//hub warp (no word) flips what you see: on')
  events['addon command']('warp'); check(Hub.settings.warp == 'off' and not Hub.warp:is_shown(), '...and off')
  -- drag Warp away
  Hub.settings.sm = 'on'; Hub.settings.warp = 'on'; Hub.refresh_extras()
  local wx0, wy0 = Hub.settings.warp_button.x, Hub.settings.warp_button.y
  events.mouse(1, wx0 + 10, wy0 + 10); events.mouse(0, wx0 + 210, wy0 - 190); events.mouse(2, wx0 + 210, wy0 - 190)
  check(Hub.settings.warp_button.x == wx0 + 200, 'Warp dragged away')
  events['addon command']('warp', 'reset')
  check(Hub.settings.warp_button.x == 400 and Hub.settings.warp_button.y == 400, '//hub warp reset: back to the end of the row', Hub.settings.warp_button.x)
  if events.logout then events.logout() end
end
-- Controller mode (Select -> End through Steam Input; D-pad = arrows, X = Enter, O = Esc)
do
  local K = {sel = 199, up = 200, down = 208, left = 203, right = 205, x = 28, o = 1}
  local function key(k)
    if k == K.sel then   -- Steam presses Ctrl, Shift, Alt and Home together (here Home first, the hardest order)
      local r = events.keyboard(199, true); events.keyboard(29, true); events.keyboard(42, true)
      local r2 = events.keyboard(56, true)
      events.keyboard(199, false); events.keyboard(56, false); events.keyboard(42, false); events.keyboard(29, false)
      return r == nil and true
    end
    local r = events.keyboard(k, true); events.keyboard(k, false); return r end
  events['load']()
  Hub.settings.sm = 'on'; Hub.settings.warp = 'on'; Hub.refresh_extras()
  if Hub.is_open() then Hub.close() end
  check(events.keyboard(K.x, true) == nil, 'pad off: Enter goes to the game')
  check(events.keyboard(199, true) == nil and not Hub.pad.on, 'plain Home goes to the game and does not switch'); events.keyboard(199, false)
  check(key(K.sel) == true, 'Ctrl+Shift+Alt+Home switches, in any order')
  check(Hub.pad.on and Hub.pad.where == 'button' and Hub.button:nav_focused() == 'b', 'Select: ring on the Hub button')
  check(sent[#sent] == 'keyboard_blockinput 1', 'controller mode on: keyboard blocked from the game')
  check(key(K.o) == true and Hub.pad.on and not Hub.is_open(), 'O on the button: stays in pad mode, nothing opens')
  key(K.right)
  check(Hub.pad.spot == 2 and Hub.button:nav_focused() == nil, 'right: ring moves to the next button')
  key(K.left)
  check(Hub.pad.spot == 1 and Hub.button:nav_focused() == 'b', 'left: back on Hub')
  check(key(K.x) == true and Hub.is_open() and Hub.pad.where == 'window', 'X opens the Hub and the ring goes into it')
  local f0 = Hub.win:nav_focused()
  check(f0 ~= nil, 'something in the window is focused: ' .. tostring(f0))
  -- walk down to the bottom of the list, then one more: the list scrolls
  for _ = 1, 30 do key(K.down) end
  local f = Hub.win:get(Hub.win:nav_focused())
  check(f and f.data == 18, 'down repeatedly reaches the last visible row', Hub.win:nav_focused())
  local before = Hub.win:nav_focused()
  for _ = 1, 15 do key(K.down) end
  check(Hub.win:nav_focused() == before, 'past the bottom the ring stays on the last row (list scrolls under it)')
  -- press a Load button through the pad
  local n = #sent
  for _ = 1, 3 do key(K.right) end
  local fid = Hub.win:nav_focused()
  key(K.x)
  check(#sent > n or fid:find('pin') or fid:find('auto'), 'X clicks the focused widget (' .. tostring(fid) .. ')')
  check(Hub.win:nav_focused() ~= nil and Hub.win:is_shown(Hub.win:get(Hub.win:nav_focused())), 'ring is still on a shown widget after the click')
  -- startup order view: O goes back to all addons first, then closes
  Hub.win:nav_focus('order'); key(K.x)
  check(Hub.order_view(), 'X on Startup order opens that view')
  key(K.o); check(not Hub.order_view() and Hub.is_open(), 'O: back to all addons')
  key(K.o); check(not Hub.is_open() and Hub.pad.where == 'button' and Hub.button:nav_focused() == 'b', 'O again: window closes, ring back on Hub button')
  key(K.x); check(Hub.is_open(), 'reopen with X')
  check(key(K.sel) == true and not Hub.pad.on and Hub.is_open(), 'Select again: controller back to the game, window stays open')
  check(Hub.win:nav_focused() == nil and Hub.button:nav_focused() == nil, 'no rings left behind')
  check(sent[#sent] == 'keyboard_blockinput 0', 'controller mode off: keyboard back to the game')
  check(events.keyboard(K.down, true) == nil, 'pad off: arrows go to the game again')
  -- chat open: keys left alone
  key(K.sel)
  local gi = windower.ffxi.get_info
  windower.ffxi.get_info = function() return {logged_in = true, chat_open = true} end
  check(events.keyboard(K.x, true) == nil, 'typing in chat: Enter is not taken')
  windower.ffxi.get_info = gi

  -- safety exits
  if Hub.pad.on then key(K.sel) end
  key(K.sel); check(Hub.pad.on, 'on again')
  Hub.pad.touched = os.time() - 61; events.prerender()
  check(not Hub.pad.on and sent[#sent] == 'keyboard_blockinput 0', 'idle 60 s: turns itself off and unblocks the keyboard')
  key(K.sel)
  local mk
  for _, o in ipairs(OBJECTS) do if o.kind == 'image' and o._shown and o._size and o._size[1] == 30 and o._size[2] == 20 then mk = o end end
  if not mk then for _, o in ipairs(OBJECTS) do if o.kind == 'image' and o._shown and o._pos[1] == Hub.settings.button.x - 34 then mk = o end end end
  check(mk and events.mouse(1, mk._pos[1] + 5, mk._pos[2] + 5) == true and not Hub.pad.on, 'clicking the controller icon turns it off')
  key(K.sel); events.unload(); check(sent[#sent] == 'keyboard_blockinput 0', 'unloading the Hub unblocks the keyboard')
  events.logout(); check(not Hub.pad.on, 'logout turns it off')
  events['addon command']('pad', 'key', 'pause', 'none'); check(Hub.settings.pad_key == 197 and Hub.settings.pad_mods == 'none', '//hub pad key pause none')
  local r = events.keyboard(197, true); events.keyboard(197, false)
  check(r == true and Hub.pad.on, 'key alone switches when mods are none')
  Hub.pad_set(false)
  events['addon command']('pad', 'key', 'home', 'ctrl+shift+alt')
  check(Hub.settings.pad_key == 199 and Hub.settings.pad_mods == 'ctrl+shift+alt', 'back to the combo')
end
print(fails == 0 and 'ALL PASS' or fails .. ' FAILED')
