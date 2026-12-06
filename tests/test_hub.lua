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
windower = {windower_path = '/tmp/', register_event = function(...) local a = {...}; local f = a[#a]; for i = 1, #a - 1 do events[a[i]] = f end end,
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
-- check command, no reply
events['addon command']('check'); run_scheduled(); run_scheduled()
check(chat[#chat]:find('Could not read'), 'check reports when the list could not be read')
print(fails == 0 and 'ALL PASS' or fails .. ' FAILED')
