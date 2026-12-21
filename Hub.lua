--[[
Hub: a small "Hub" button that opens a list of your Windower addons, with Load, Reload and Unload
buttons for each one. Pin the ones you use most to the top, hide the ones you never use.

How it knows what's loaded: when you open the Hub (and right after you load, reload or unload
something), it quietly runs "lua list", reads the reply as it arrives, and keeps it out of your chat log.

Commands (//hub):
  //hub              open or close the Hub window
  //hub lock|unlock  stop the button from being dragged (click still opens the Hub)
  //hub button       show or hide the button
  //hub reset        put the button and window back to their starting spots
  //hub check        re-read what's loaded, and say whether it could read and hide the list
  //hub save         save what's loaded now as your startup list (scripts/init.txt)
  //hub restore      put back init.txt as it was before the last save (swaps with init.txt.bak)
  //hub pad          turn controller mode on or off (same as the Select button)
  //hub pad key <k>  which key switches it (default ctrl+shift+alt+home); see README for the Steam Input setup

Controller mode (PS5 / any controller, through Steam Input): tap Select and the Hub button lights up
with a gold ring and a small controller icon appears beside it (click the icon to leave). X opens it, the D-pad moves the ring, X clicks, O backs out one level (or closes the
window). Left/right on the buttons moves between Hub, SM and Warp. Tap Select again to give the
controller back to the game; windows you opened stay open. Only Select switches modes.

Startup list: the "A" box on each row adds or removes that addon's "lua load" line in
Windower/scripts/init.txt. "Startup order" shows those lines in order with up/down arrows.
Only "lua load" lines are touched; every other line stays as it is. Each save first copies
the old file to init.txt.bak, and the very first save also keeps init.txt.hub-original.

By Linktri @ Asura. MIT License.
]]

_addon.name = 'Hub'
_addon.author = 'Linktri'
_addon.version = '0.3.0'
_addon.commands = {'hub'}

local config = require('config')
local ui = require('linkui')

local ws = windower.get_windower_settings and windower.get_windower_settings() or {}
local defaults = {
	button = {x = 110, y = math.max(100, (ws.ui_y_res or 1080) - 340)},   -- bottom-left, above the compass
	pos = {x = 300, y = 200},
	locked = false,
	show_button = true,
	show_help = true,
	show_hidden = false,
	pinned = 'none',
	hidden = 'none',
	font = 'Consolas',
	font_size = 10,
	-- Extra One-Touch Buttons for other people's addons: 'auto' = shown when that addon is in your
	-- addons folder, 'on' / 'off' = your choice (//hub sm on|off, //hub warp on|off)
	sm = 'auto',
	warp = 'auto',
	sm_button = {x = -9999, y = -9999},     -- -9999 = the starting spot, in the button row
	warp_button = {x = -9999, y = -9999},
	pad_key = 199,                          -- the key that turns controller mode on/off (199 = Home)
	pad_mods = 'ctrl+shift+alt',
	pad_idle = 60,                          -- controller mode turns itself off after this many seconds untouched (0 = never)            -- held with it, so plain Home still works ('none' = the key alone)
}
local settings = config.load(defaults)

local function msg(s) windower.add_to_chat(207, '[Hub] ' .. s) end
local function save() settings:save() end

--------------------------------------------------------------------------------------------------
-- Addons on disk
--------------------------------------------------------------------------------------------------
local ADDONS_DIR = windower.windower_path .. 'addons/'
local addons = {}          -- {folder =, name =, lname =}
local loaded = {}          -- lower-case display name -> true
local status_known = false -- true once a "lua list" reply was read

-- The name an addon gives itself (what "lua list" prints), e.g. folder QT2 -> "QuickTrade 2"
local function display_name(folder)
	for _, file in ipairs({folder .. '/' .. folder .. '.lua', folder .. '/' .. folder:lower() .. '.lua'}) do
		local f = io.open(ADDONS_DIR .. file, 'r')
		if f then
			local head = f:read(4096) or ''
			f:close()
			local name = head:match("_addon%.name%s*=%s*'([^']+)'") or head:match('_addon%.name%s*=%s*"([^"]+)"')
			return name or folder
		end
	end
	return nil   -- no main file: not an addon
end

local function scan()
	addons = {}
	for _, folder in ipairs(windower.get_dir(ADDONS_DIR) or {}) do
		if not folder:find('%.') and folder:lower() ~= 'libs' then
			local name = display_name(folder)
			if name then addons[#addons + 1] = {folder = folder, name = name, lname = name:lower()} end
		end
	end
	table.sort(addons, function(a, b) return a.name:lower() < b.name:lower() end)
end

local function is_self(a) return a.lname == 'hub' end
local function is_loaded(a) return loaded[a.lname] or loaded[a.folder:lower()] or false end

--------------------------------------------------------------------------------------------------
-- Reading "lua list" without showing it
--------------------------------------------------------------------------------------------------
local reading = nil   -- {until_time, header_seen, got, verbose}

local function plain(text)
	text = text:gsub('\31.', ''):gsub('\30.', ''):gsub('[%c]', '')
	-- drop timestamps like "[17:32:03]" that a timestamp plugin may have added
	text = text:gsub('^%s*%[%d+:%d+[:%d]*%]%s?', '')
	return text
end

local render   -- forward
local build_button   -- forward (the [Btn] toggle in the window calls it)

local function refresh_status(verbose)
	local r = {header_seen = false, got = {}, count = 0, verbose = verbose or (reading and reading.verbose)}
	reading = r
	windower.send_command('lua list')
	coroutine.schedule(function()
		if reading ~= r then return end   -- a newer check took over
		reading = nil
		if r.header_seen then
			loaded = r.got
			status_known = true
			if r.verbose then msg(('Read and hid "lua list": %d addons loaded.'):format(r.count)) end
		elseif r.verbose then
			msg('Could not read "lua list" here; statuses come from what you load in the Hub.')
		end
		if render then render() end
	end, 1.5)
end

windower.register_event('incoming text', function(original)
	if not reading or reading.done then return end
	local text = plain(original)
	if text:find('Currently loaded addons:', 1, true) then
		reading.header_seen = true
		return true
	end
	if reading.header_seen and not reading.done then
		local name = text:match('^%s+(.-)%s*$')
		if name and name ~= '' then
			reading.got[name:lower()] = true
			reading.count = reading.count + 1
			return true
		end
		reading.done = true   -- first line that isn't part of the list: stop hiding anything
	end
end)

--------------------------------------------------------------------------------------------------
-- Startup list: the "lua load" lines in Windower/scripts/init.txt
--------------------------------------------------------------------------------------------------
local INIT = windower.windower_path .. 'scripts/init.txt'
local init = {lines = {}, eol = '\r\n', trail = true, entries = {}}

local function trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end
local function split_segs(line)
	local segs = {}
	for seg in (line .. ';'):gmatch('(.-);') do segs[#segs + 1] = seg end
	return segs
end
-- "lua load x" / "lua l x" (any capitals, comment after it is fine) -> "x" in lower case
local function load_target(seg)
	local s = trim((seg:gsub('^\239\187\191', ''):gsub('//.*$', ''))):lower()
	local verb, name = s:match('^lua%s+(%a+)%s+(%S+)$')
	if verb == 'load' or verb == 'l' then return name end
end

-- init.entries: active "lua load" commands, in file order
-- init.off:     whole lines that are a commented-out "lua load" ("// lua load PartyBuffs")
-- init.waits:   "wait N" lines, shown as dividers in the startup order view
local function reparse()
	init.entries, init.off, init.waits = {}, {}, {}
	for i, line in ipairs(init.lines) do
		local off = line:match('^%s*//%s*(lua%s.*)$')
		if off then
			local name = load_target(off)
			if name and not init.off[name] then init.off[name] = i end
		else
			for j, seg in ipairs(split_segs(line)) do
				local name = load_target(seg)
				if name then init.entries[#init.entries + 1] = {line = i, seg = j, name = name} end
				local w = trim(seg:gsub('//.*$', '')):lower():match('^wait%s+([%d%.]+)$')
				if w then init.waits[#init.waits + 1] = {line = i, secs = w} end
			end
		end
	end
end

local function read_file(path)
	local f = io.open(path, 'rb')
	if not f then return nil end
	local c = f:read('*a')
	f:close()
	return c
end
local function write_file(path, content)
	local f = io.open(path, 'wb')
	if not f then return false end
	f:write(content)
	f:close()
	return true
end

local function read_init()
	local c = read_file(INIT) or ''
	init.eol = (c:find('\r\n', 1, true) or c == '') and '\r\n' or '\n'
	init.trail = c == '' or c:sub(-1) == '\n'
	local body = c:gsub('\r\n', '\n')
	if body:sub(-1) == '\n' then body = body:sub(1, -2) end
	init.lines = {}
	if body ~= '' or c ~= '' then
		for l in (body .. '\n'):gmatch('(.-)\n') do init.lines[#init.lines + 1] = l end
	end
	if #init.lines == 1 and init.lines[1] == '' then init.lines = {} end
	reparse()
end

local function write_init()
	local prev = read_file(INIT)
	if prev then
		write_file(INIT .. '.bak', prev)
		if not read_file(INIT .. '.hub-original') then write_file(INIT .. '.hub-original', prev) end
	end
	local content = table.concat(init.lines, init.eol)
	if #init.lines > 0 and init.trail then content = content .. init.eol end
	if not write_file(INIT, content) then msg('Could not write scripts/init.txt.'); return false end
	reparse()
	return true
end

local function matches(e, a) return e.name == a.folder:lower() or e.name == a.lname end
local function startup_entry(a)
	for k, e in ipairs(init.entries) do if matches(e, a) then return e, k end end
end
local function is_startup(a) return startup_entry(a) ~= nil end

-- Turn entries off. A line that holds only that command is commented out ("// lua load x"), so it
-- keeps its spot and turning it back on puts it right there again. A command sharing a line with
-- others (a;b) is taken out of the line. Last first, so earlier line numbers stay right.
local function remove_entries(list)
	table.sort(list, function(x, y) return x.line > y.line or (x.line == y.line and x.seg > y.seg) end)
	for _, e in ipairs(list) do
		local segs = split_segs(init.lines[e.line])
		local others = false
		for j, sg in ipairs(segs) do if j ~= e.seg and trim(sg) ~= '' then others = true end end
		if others then
			table.remove(segs, e.seg)
			init.lines[e.line] = table.concat(segs, ';')
		else
			init.lines[e.line] = init.lines[e.line]:gsub('^(%s*)', '%1// ', 1)
		end
	end
	reparse()
end

-- Turn an addon on: take the // off its commented line if it has one, otherwise add a new line
-- right after the last "lua load" line, so it loads last.
local function add_entry(a)
	local i = init.off[a.folder:lower()] or init.off[a.lname]
	if i then
		init.lines[i] = init.lines[i]:gsub('^(%s*)//%s*', '%1', 1)
	else
		local last = init.entries[#init.entries]
		table.insert(init.lines, last and last.line + 1 or #init.lines + 1, 'lua load ' .. a.folder)
	end
	reparse()
end

local function set_startup(a, on)
	read_init()
	if on then
		if is_startup(a) then return end
		add_entry(a)
	else
		if is_self(a) then msg('The Hub keeps its own startup line so the button always comes back.'); return end
		local list = {}
		for _, e in ipairs(init.entries) do if matches(e, a) then list[#list + 1] = e end end
		if #list == 0 then return end
		remove_entries(list)
	end
	if write_init() then msg(a.name .. (on and ' will load at startup.' or ' will no longer load at startup.')) end
end

local function seg_get(e) return split_segs(init.lines[e.line])[e.seg] end
local function seg_set(e, text)
	local segs = split_segs(init.lines[e.line])
	segs[e.seg] = text
	init.lines[e.line] = table.concat(segs, ';')
end

local function move_startup(a, dir)
	read_init()
	local e, k = startup_entry(a)
	local other = e and init.entries[k + dir]
	if not other then return end
	local t1, t2 = seg_get(e), seg_get(other)
	if e.line == other.line then
		local segs = split_segs(init.lines[e.line])
		segs[e.seg], segs[other.seg] = t2, t1
		init.lines[e.line] = table.concat(segs, ';')
	else
		seg_set(e, t2); seg_set(other, t1)
	end
	write_init()
end

local function save_loaded()
	if not status_known then
		msg('The Hub has not read what is loaded yet. Open it or use //hub check, then try again.')
		return
	end
	read_init()
	local by_key = {}
	for _, a in ipairs(addons) do by_key[a.folder:lower()] = a; by_key[a.lname] = by_key[a.lname] or a end
	local drop = {}
	for _, e in ipairs(init.entries) do
		local a = by_key[e.name]
		if a and not is_loaded(a) and not is_self(a) then drop[#drop + 1] = e end
	end
	local removed = #drop
	if removed > 0 then remove_entries(drop) end
	local added = 0
	for _, a in ipairs(addons) do
		if (is_loaded(a) or is_self(a)) and not is_startup(a) then add_entry(a); added = added + 1 end
	end
	if added + removed == 0 then msg('Your startup list already matches what is loaded.'); return end
	if write_init() then
		msg(('Startup list saved: %d added, %d removed. Old file kept as scripts/init.txt.bak.'):format(added, removed))
	end
end

local function restore_init()
	local bak = read_file(INIT .. '.bak')
	if not bak then msg('No scripts/init.txt.bak to restore yet.'); return end
	local cur = read_file(INIT) or ''
	if write_file(INIT, bak) and write_file(INIT .. '.bak', cur) then
		read_init()
		msg('init.txt put back as it was before the last save. Run //hub restore again to undo this.')
	end
end

--------------------------------------------------------------------------------------------------
-- Actions
--------------------------------------------------------------------------------------------------
local function act(a, verb)
	if verb == 'unload' and is_self(a) then return end
	windower.send_command('lua ' .. verb .. ' ' .. a.folder)
	if verb == 'unload' then loaded[a.lname] = nil; loaded[a.folder:lower()] = nil
	else loaded[a.lname] = true end
	if render then render() end
	coroutine.schedule(function() refresh_status(false) end, 2)
end

--------------------------------------------------------------------------------------------------
-- The Hub window
--------------------------------------------------------------------------------------------------
local PAD, GAP, ROW_H = 8, 3, 20
local W = 330
local BTN_W = 26                -- L / R / U buttons
local VISIBLE = 18
local Y_TOP = 26
local Y_TOP2 = Y_TOP + ROW_H + GAP
local Y_LIST = Y_TOP2 + ROW_H + GAP
local LIST_H = VISIBLE * (ROW_H + 1)
local Y_HELP = Y_LIST + LIST_H + GAP
local HELP_H = 92
local C = ui.palette({on = {255, 40, 92, 60}, pin = {255, 96, 78, 30}, auto = {255, 40, 70, 110}})

local pinned = ui.keyset_decode(settings.pinned)
local hidden = ui.keyset_decode(settings.hidden)
local rows = {}
local open = false
local order_view = false     -- true: show the startup list in init.txt order
local confirm_save = false   -- first click on "Save loaded" asks for a second click

local function window_h() return (settings.show_help and (Y_HELP + HELP_H) or Y_HELP) + PAD end

local wheel
local pad_on_nav   -- forward (controller: scroll the list when the ring runs off its top or bottom)
local win = ui.window{
	pos = function() return settings.pos end,
	save = save,
	width = W,
	height = window_h,
	font = function() return settings.font, settings.font_size end,
	title_h = ROW_H,
	render = function() render() end,
	on_wheel = function(x, y, delta) return wheel(x, y, delta) end,
	on_nav = function(dir, wdg) return pad_on_nav(dir, wdg) end,
}
local scroller = ui.scroller{count = function() return #rows end, visible = VISIBLE, step = 3}

local function build_rows()
	rows = {}
	if order_view then
		local by_key = {}
		for _, a in ipairs(addons) do by_key[a.folder:lower()] = a; by_key[a.lname] = by_key[a.lname] or a end
		local seen, w = {}, 1
		for _, e in ipairs(init.entries) do
			while init.waits[w] and init.waits[w].line < e.line do
				rows[#rows + 1] = {divider = true, folder = '', lname = '', name = 'wait ' .. init.waits[w].secs .. ' (the ones below load later)'}
				w = w + 1
			end
			if not seen[e.name] then
				seen[e.name] = true
				rows[#rows + 1] = by_key[e.name] or {folder = e.name, name = e.name .. ' (not found)', lname = e.name, missing = true}
			end
		end
		return
	end
	local pins, rest = {}, {}
	for _, a in ipairs(addons) do
		local key = a.folder:lower()
		if settings.show_hidden or not hidden[key] then
			if pinned[key] then pins[#pins + 1] = a else rest[#rest + 1] = a end
		end
	end
	for _, a in ipairs(pins) do rows[#rows + 1] = a end
	for _, a in ipairs(rest) do rows[#rows + 1] = a end
end

local function toggle_key(set, field, a)
	local key = a.folder:lower()
	set[key] = not set[key] or nil
	settings[field] = ui.keyset_encode(set)
	save()
	build_rows()
	render()
end

local built = false
local function build()
	if built then return end
	built = true
	win:add('bg', 0, 0, W, 10, {color = C.window, label = false})
	win:add('title', 0, 0, W, ROW_H, {color = C.bar, text = ui.GOLD .. 'Hub' .. ui.DIM .. '  your addons'})
	-- [Btn]: turns the Hub One-Touch Button on or off (same as //hub button)
	win:add('otbtn', W - 2 * (ROW_H + GAP) - GAP - GAP - 30, 1, 30, ROW_H - 2, {text = 'Btn', center = true,
		on_click = function() settings.show_button = not settings.show_button; save(); build_button(); render() end})
	win:add('helpbtn', W - 2 * (ROW_H + GAP) - GAP, 1, ROW_H, ROW_H - 2, {text = '?', text_dy = 1,
		on_click = function() settings.show_help = not settings.show_help; save(); render() end})
	win:add('close', W - ROW_H - GAP, 1, ROW_H, ROW_H - 2, {text = 'X', text_dy = 1, on_click = function() UI_close() end})
	win:add('gsjob', PAD, Y_TOP, 110, ROW_H, {text = 'GS: reload job', on_click = function()
		windower.send_command('gs reload'); msg('GearSwap job file reloaded.') end})
	win:add('showhidden', PAD + 114, Y_TOP, 100, ROW_H, {on_click = function()
		settings.show_hidden = not settings.show_hidden; save(); build_rows(); render() end})
	win:add('refresh', W - PAD - 96, Y_TOP, 96, ROW_H, {text = 'Refresh', on_click = function()
		scan(); read_init(); build_rows(); refresh_status(false) end})
	win:add('savestart', PAD, Y_TOP2, 168, ROW_H, {on_click = function()
		if not confirm_save then
			confirm_save = true
			render()
			coroutine.schedule(function() confirm_save = false; render() end, 4)
			return
		end
		confirm_save = false
		save_loaded(); build_rows(); render()
	end})
	win:add('order', PAD + 172, Y_TOP2, W - 2 * PAD - 172, ROW_H, {on_click = function()
		order_view = not order_view; read_init(); scroller:set(0); build_rows(); render() end})

	local x_btn = W - PAD - 6 - 3 * (BTN_W + 2)
	for i = 1, VISIBLE do
		local y = Y_LIST + (i - 1) * (ROW_H + 1)
		win:add('pin' .. i, PAD, y, 18, ROW_H, {color = C.slot, text = '', text_dy = 2, data = i,
			on_click = function(w) local a = rows[scroller:get() + w.data]; if a then toggle_key(pinned, 'pinned', a) end end,
			on_right = function(w) local a = rows[scroller:get() + w.data]; if a then toggle_key(hidden, 'hidden', a) end end})
		win:add('row' .. i, PAD + 20, y, x_btn - PAD - 46, ROW_H, {color = C.slot, text = '', text_dy = 2, data = i,
			on_right = function(w) local a = rows[scroller:get() + w.data]; if a and not order_view then toggle_key(hidden, 'hidden', a) end end})
		win:add('auto' .. i, x_btn - 24, y, 20, ROW_H, {text = '', text_dy = 2, data = i, on_click = function(w)
			local a = rows[scroller:get() + w.data]
			if a and not a.divider then set_startup(a, not is_startup(a)); build_rows(); render() end end})
		for k, verb in ipairs({'load', 'reload', 'unload'}) do
			win:add(verb .. i, x_btn + (k - 1) * (BTN_W + 2), y, BTN_W, ROW_H, {text = verb:sub(1, 1):upper(), text_dy = 2,
				data = i, on_click = function(w) local a = rows[scroller:get() + w.data]
					if a and not a.missing and not a.divider then act(a, verb) end end})
		end
		for k, dir in ipairs({-1, 1}) do
			win:add((dir < 0 and 'up' or 'down') .. i, x_btn + (k - 1) * (BTN_W + 2), y, BTN_W, ROW_H,
				{text = dir < 0 and '^' or 'v', text_dy = 2, data = i, on_click = function(w)
					local a = rows[scroller:get() + w.data]
					if a and not a.divider then move_startup(a, dir); build_rows(); render() end end})
		end
	end
	win:add('track', W - PAD - 4, Y_LIST, 4, LIST_H, {color = C.track, label = false})
	win:add('thumb', W - PAD - 4, Y_LIST, 4, 20, {color = C.thumb, label = false})
	win:add('help', PAD, Y_HELP, W - 2 * PAD, HELP_H, {color = C.help, size = settings.font_size - 1,
		visible = function() return settings.show_help end, text = ui.wrap(
		ui.DIM .. 'L / R / U: load, reload, unload. ' .. ui.GREEN .. 'Green' .. ui.DIM ..
		' names are loaded. Left box: click to pin to the top. Right-click a name to hide it. ' ..
		ui.BLUE .. 'A' .. ui.DIM .. ': load at startup (init.txt). Save loaded makes your startup list match ' ..
		'what is loaded now. Startup order: move lines up or down. Old file kept as init.txt.bak.',
		ui.chars(W - 2 * PAD, settings.font_size - 1), 6)})
end

render = function()
	if not open then return end
	local top = scroller:get()
	for i = 1, VISIBLE do
		local a = rows[top + i]
		local pin, row = win:get('pin' .. i), win:get('row' .. i)
		local vis = a ~= nil
		for _, id in ipairs({'pin', 'row', 'auto', 'load', 'reload', 'unload', 'up', 'down'}) do win:get(id .. i).visible = vis end
		if a and a.divider then
			for _, id in ipairs({'pin', 'auto', 'load', 'reload', 'unload', 'up', 'down'}) do win:get(id .. i).visible = false end
			row.label:text(ui.GOLD .. a.name)
			win:set_color(row, C.slot)
		elseif a then
			local key = a.folder:lower()
			local on = not a.missing and is_loaded(a)
			pin.label:text(order_view and '' or pinned[key] and (ui.GOLD .. '*') or (ui.DIM .. '.'))
			win:set_color(pin, (not order_view and pinned[key]) and C.pin or win:hover_color(pin, C.slot))
			local name = (hidden[key] and not order_view and ui.DIM .. '(hidden) ' or '')
				.. (a.missing and ui.RED or on and ui.GREEN or (status_known and ui.DIM or ui.WHITE)) .. a.name
			row.label:text(ui.short(name, 80))
			win:set_color(row, on and C.on or C.slot)
			local auto = win:get('auto' .. i)
			local st = is_startup(a)
			auto.label:text(st and (ui.WHITE .. 'A') or (ui.DIM .. 'a'))
			win:set_color(auto, st and C.auto or win:hover_color(auto, C.button))
			win:get('load' .. i).visible = not order_view and not on
			win:get('reload' .. i).visible = not order_view
			win:get('unload' .. i).visible = not order_view and on and not is_self(a)
			local _, k = startup_entry(a)
			win:get('up' .. i).visible = order_view and k ~= nil and k > 1
			win:get('down' .. i).visible = order_view and k ~= nil and k < #init.entries
			for _, verb in ipairs({'load', 'reload', 'unload', 'up', 'down'}) do
				local b = win:get(verb .. i)
				win:set_color(b, win:hover_color(b, C.button))
			end
		end
	end
	local sh = win:get('showhidden')
	sh.label:text(settings.show_hidden and 'Hide hidden' or 'Show hidden')
	sh.visible = not order_view
	win:get('savestart').label:text(confirm_save and (ui.GOLD .. 'Click again to save') or 'Save loaded as startup')
	win:get('order').label:text(order_view and 'All addons' or 'Startup order')
	win:get('title').label:text(ui.GOLD .. 'Hub' .. ui.DIM .. (order_view and '  startup order (init.txt)' or '  your addons'))
	for _, id in ipairs({'gsjob', 'showhidden', 'refresh', 'savestart', 'order', 'helpbtn', 'close', 'otbtn'}) do
		local w = win:get(id); win:set_color(w, win:hover_color(w, C.button))
	end
	-- [Btn]: gold when the One-Touch Button is on, dim when it's off
	win:set_text('otbtn', (settings.show_button and ui.GOLD or ui.DIM) .. 'Btn')
	local thumb = win:get('thumb')
	thumb.visible = #rows > VISIBLE
	if thumb.visible then
		local ty, h = scroller:thumb(LIST_H, 12)
		win:resize(thumb, 4, h)
		win:move(thumb, thumb.x, Y_LIST + ty)
	end
	local bg = win:get('bg')
	win:resize(bg, W, window_h())
	win:apply_visibility()
end

wheel = function(x, y, delta)
	local _, oy = win:origin()
	if y >= oy + Y_LIST and y < oy + Y_LIST + LIST_H then scroller:wheel(delta); render(); return true end
	return false
end

local function UI_open()
	scan()
	read_init()
	build()
	build_rows()
	open = true
	win:open()
	render()
	refresh_status(false)
end

function UI_close()
	open = false
	win:close()
end

local function toggle() if open then UI_close() else UI_open() end end

--------------------------------------------------------------------------------------------------
-- The "Hub" button: drag to move (unless locked), click to open. Same size, font and look as the
-- EB2, SB, Trust and DI buttons, and snaps to them when dropped nearby (LinkUI's button dock).
--------------------------------------------------------------------------------------------------
local BW, BH = ui.BUTTON_W, ui.BUTTON_H
local DOCK_NAME = 'Hub'
local press_pos
local button_hover = false   -- mouse over the button (see the mouse event)
local button
button = ui.window{
	pos = function() return settings.button end,
	width = BW, height = BH,
	font = function() return 'Consolas', 10 end,
	title_h = BH,
	render = function()
		local b = button:get('b')
		if b then button:set_color(b, button_hover and C.hover or C.bar) end
	end,
	on_moved = function()
		local p = settings.button
		if press_pos and math.abs(p.x - press_pos.x) < 3 and math.abs(p.y - press_pos.y) < 3 then
			p.x, p.y = press_pos.x, press_pos.y   -- a click, not a drag
			button:place()
			toggle()
		else
			p.x, p.y = ui.dock.snap(DOCK_NAME, p.x, p.y, BW, BH)
			button:place()
			ui.dock.set(DOCK_NAME, p.x, p.y, BW, BH)
			save()
		end
	end,
}

function build_button()   -- assigns the forward-declared local
	button:clear()
	button:add('b', 0, 0, BW, BH, {color = C.bar, text = ui.GOLD .. 'Hub', center = true,
		on_click = settings.locked and function() toggle() end or nil})
	if settings.show_button then
		button:open(); button:apply_visibility()
		ui.dock.set(DOCK_NAME, settings.button.x, settings.button.y, BW, BH)
	else
		button:close(); ui.dock.set(DOCK_NAME)
	end
end

--------------------------------------------------------------------------------------------------
-- Events and commands
--------------------------------------------------------------------------------------------------
--------------------------------------------------------------------------------------------------
-- SM and Warp: One-Touch Buttons that send commands to other addons (Silmaril, Warp/Superwarp).
-- SM: click alternates //sm start and //sm stop; right-click always sends //sm stop.
-- Warp: click sends //warp.
--------------------------------------------------------------------------------------------------
local function has_addon(...)
	for _, name in ipairs({...}) do
		if windower.dir_exists and windower.dir_exists(ADDONS_DIR .. name) then return true end
	end
	return false
end
local function extra_on(key, ...)
	local v = settings[key]
	if v == 'on' then return true elseif v == 'off' then return false end
	return has_addon(...)
end

local sm_running = false
local sm_otb = ui.launcher{
	name = 'SM', label = 'SM', default_x = 560,
	pos = function() return settings.sm_button end,
	set_pos = function(p) settings.sm_button = p end,
	enabled = function() return extra_on('sm', 'silmaril', 'Silmaril') end,
	on_click = function()
		sm_running = not sm_running
		windower.send_command(sm_running and 'sm start' or 'sm stop')
		msg('Silmaril: ' .. (sm_running and 'start' or 'stop') .. (sm_running and ' (click again or right-click to stop)' or ''))
	end,
	on_right = function()
		sm_running = false
		windower.send_command('sm stop')
		msg('Silmaril: stop')
	end,
	save = save,
}
local warp_otb = ui.launcher{
	name = 'Warp', label = 'Warp', default_x = 610,
	pos = function() return settings.warp_button end,
	set_pos = function(p) settings.warp_button = p end,
	enabled = function() return extra_on('warp', 'warp', 'Warp', 'superwarp') end,
	on_click = function() windower.send_command('warp') end,
	save = save,
}
local function refresh_extras() sm_otb:refresh(); warp_otb:refresh() end

--------------------------------------------------------------------------------------------------
-- Controller mode. Steam Input turns the D-pad into arrow keys, X into Enter and O into Escape while
-- its "UI Menus" layer is on, and Select turns that layer on/off and presses the switch key (End
-- by default). The Hub is the only addon that listens, so one press never clicks in two addons.
--------------------------------------------------------------------------------------------------
local DIK = {up = 200, down = 208, left = 203, right = 205, enter = 28, numenter = 156, esc = 1}
local KEY_NAMES = {['end'] = 207, home = 199, pgup = 201, pgdn = 209, delete = 211, scrolllock = 70, pause = 197, insert = 210, f9 = 67, f10 = 68, f11 = 87, f12 = 88,
	f13 = 100, f14 = 101, f15 = 102}
local pad = {on = false, where = 'button', spot = 1, last = nil}
local marker

local function pad_buttons()
	-- the launcher buttons the ring can sit on, left to right as they appear on screen
	local list = {}
	if button:is_open() then list[#list + 1] = {win = button, go = function() return 'open' end} end
	if sm_otb and sm_otb:is_shown() then list[#list + 1] = {win = sm_otb.win, go = function() sm_otb.o.on_click() end} end
	if warp_otb and warp_otb:is_shown() then list[#list + 1] = {win = warp_otb.win, go = function() warp_otb.o.on_click() end} end
	table.sort(list, function(a, b)
		local ax, ay = a.win:origin(); local bx, by = b.win:origin()
		return ay < by - 10 or (math.abs(ay - by) <= 10 and ax < bx)
	end)
	return list
end

local function clear_rings()
	button:nav_focus(nil)
	if sm_otb then sm_otb.win:nav_focus(nil) end
	if warp_otb then warp_otb.win:nav_focus(nil) end
	if win:nav_focused() then pad.last = win:nav_focused() end
	win:nav_focus(nil)
end

-- A small gold controller icon shows while controller mode is on: left of the Hub button (or above it
-- if there's no room), or above the Hub window when the button is hidden. Click it to leave controller mode.
local images = require('images')
local ICON_W, ICON_H = 30, 20
local function show_marker()
	if not marker then
		marker = images.new({pos = {x = 0, y = 0}, size = {width = ICON_W, height = ICON_H}, draggable = false,
			color = {alpha = 255, red = 255, green = 255, blue = 255},
			texture = {path = windower.addon_path .. 'icons/pad.png', fit = false}})
	end
	if not pad.on then marker:hide(); return end
	local x, y
	if button:is_open() then
		local bx, by = settings.button.x, settings.button.y
		if bx >= ICON_W + 4 then x, y = bx - ICON_W - 4, by
		else x, y = bx, by - ICON_H - 4 end
	else
		x, y = settings.pos.x, settings.pos.y - ICON_H - 4
	end
	marker:pos(math.max(0, x), math.max(0, y))
	marker:show()
end

local function focus_button(k)
	local list = pad_buttons()
	clear_rings()
	if #list == 0 then pad.where = 'none'; return end
	pad.spot = math.max(1, math.min(#list, k or pad.spot))
	pad.where = 'button'
	list[pad.spot].win:nav_focus('b')
end

local function focus_window()
	clear_rings()
	pad.where = 'window'
	local w = pad.last and win:get(pad.last)
	if w and win:nav_focusable(w) then win:nav_focus(pad.last) else win:nav_first() end
end

-- Windower can't stop one key from reaching the game (returning true from the keyboard event
-- doesn't block it), so while controller mode is on the Hub turns off keyboard input to the game
-- with keyboard_blockinput. Safety exits: the switch combo, //hub pad, clicking the controller icon, logout,
-- unloading the Hub, and pad_idle seconds with no menu key pressed.
local function pad_set(on)
	if on == pad.on then return end
	pad.on = on
	pad.touched = os.time()
	windower.send_command('keyboard_blockinput ' .. (on and '1' or '0'))
	if on then
		if open then focus_window()
		elseif button:is_open() then focus_button(1)
		else UI_open(); focus_window() end
	else
		clear_rings()   -- windows you opened stay open
	end
	show_marker()
end

pad_on_nav = function(dir, wdg)
	if not wdg.data then return false end   -- only the list rows scroll
	local top = scroller:get()
	if dir == 'up' and wdg.data == 1 and top > 0 then scroller:set(top - 1); render(); return true end
	if dir == 'down' and wdg.data == VISIBLE and top + VISIBLE < #rows then scroller:set(top + 1); render(); return true end
	return false
end

local function pad_key(dik)
	-- the window was closed with the mouse (or its X): back to the buttons
	if pad.where == 'window' and not open then focus_button() end
	if pad.where == 'none' then
		if button:is_open() then focus_button(1) else UI_open(); focus_window() end
		show_marker()
		return
	end
	local dir = (dik == DIK.up and 'up') or (dik == DIK.down and 'down') or (dik == DIK.left and 'left')
		or (dik == DIK.right and 'right')
	local press = dik == DIK.enter or dik == DIK.numenter
	local back = dik == DIK.esc

	if pad.where == 'button' then
		local list = pad_buttons()
		if dir == 'left' or dir == 'right' then
			focus_button(pad.spot + (dir == 'left' and -1 or 1))
		elseif press and list[pad.spot] then
			if list[pad.spot].go() == 'open' then
				if not open then UI_open() end
				focus_window()
			end
		end
		-- O on the buttons does nothing: only Select leaves controller mode
	else
		if dir then win:nav_move(dir)
		elseif press then
			win:nav_press()
			if not open then focus_button() end   -- that press closed the window
		elseif back then
			if order_view then
				order_view = false; read_init(); scroller:set(0); build_rows(); render()
			else
				pad.last = win:nav_focused()
				UI_close()
				focus_button()
			end
		end
	end
	show_marker()
end

-- The switch is a combo (Ctrl+Shift+Alt+Home by default). Steam presses all four at once, in no set
-- order, so it fires as soon as the key and every modifier are down together, once per press.
local MOD_DIKS = {ctrl = {29, 157}, shift = {42, 54}, alt = {56, 184}}
local held = {}
local combo = {key_down = false, fired = false}

local function mods_needed()
	local list = {}
	for m in tostring(settings.pad_mods or 'none'):lower():gmatch('%a+') do
		if MOD_DIKS[m] then list[#list + 1] = m end
	end
	return list
end
local function mods_held()
	for _, m in ipairs(mods_needed()) do
		local d = MOD_DIKS[m]
		if not (held[d[1]] or held[d[2]]) then return false end
	end
	return true
end

windower.register_event('keyboard', function(dik, down, flags, blocked)
	held[dik] = down or nil
	if blocked then return end
	if dik == settings.pad_key then combo.key_down = down; if not down then combo.fired = false end end
	if combo.key_down and not combo.fired and mods_held() then
		combo.fired = true
		pad_set(not pad.on)
		if dik == settings.pad_key then return true end
	end
	if dik == settings.pad_key and combo.fired then return true end   -- the rest of that press stays out of the game
	if not pad.on then return end
	if dik ~= DIK.up and dik ~= DIK.down and dik ~= DIK.left and dik ~= DIK.right
		and dik ~= DIK.enter and dik ~= DIK.numenter and dik ~= DIK.esc then return end
	local info = windower.ffxi.get_info()
	if info and info.chat_open then return end   -- typing in chat: leave the keys alone
	if down then pad.touched = os.time(); pad_key(dik) end
	return true
end)

local function pad_command(sub, val, ...)
	sub = (sub or ''):lower()
	if sub == 'key' then
		local k = val and (KEY_NAMES[val:lower()] or tonumber(val))
		if not k then
			local names = {}
			for n in pairs(KEY_NAMES) do names[#names + 1] = n end
			table.sort(names)
			msg('//hub pad key <' .. table.concat(names, '|') .. '|DIK number>  (now ' .. settings.pad_key .. ')')
			return
		end
		settings.pad_key = k
		local mods_arg = ...
		if mods_arg then settings.pad_mods = mods_arg:lower() end
		save()
		local mods = mods_needed()
		local name = (#mods > 0 and (table.concat(mods, '+') .. '+') or '') .. tostring(val)
		msg('Controller mode now switches with ' .. name .. '. Set Select to press the same keys in Steam Input.')
	elseif sub == 'mods' then
		settings.pad_mods = (val or 'none'):lower(); save()
		local mods = mods_needed()
		msg('Held with the switch key: ' .. (#mods > 0 and table.concat(mods, '+') or 'nothing (the key alone)') .. '.')
	elseif sub == 'on' or sub == 'off' then
		pad_set(sub == 'on'); msg('Controller mode ' .. sub .. '.')
	else
		pad_set(not pad.on); msg('Controller mode ' .. (pad.on and 'on: D-pad moves, X clicks, O backs out.' or 'off: controller back to the game.'))
	end
end

windower.register_event('prerender', function()
	if not pad.on then return end
	local idle = tonumber(settings.pad_idle) or 60
	if idle > 0 and os.time() - (pad.touched or os.time()) >= idle then
		pad_set(false)
		msg('Controller mode turned itself off (nothing pressed for ' .. idle .. ' seconds). Keyboard is back to the game.')
	end
end)

windower.register_event('mouse', function(kind, x, y, delta, blocked)
	-- clicking the gold controller icon leaves controller mode (a way out that never needs the keyboard)
	if pad.on and marker and kind == 1 and marker:hover(x, y) then
		pad_set(false); msg('Controller mode off.')
		return true
	end
	if blocked then return end
	if kind == 1 then press_pos = {x = settings.button.x, y = settings.button.y} end
	-- Hover highlight. LinkUI only tracks hover over widgets with a click action, and the unlocked
	-- button has none (dragging handles its click), so it never lit up. Check its area here instead.
	if kind == 0 then
		local over = button:is_open() and button:inside(x, y) or false
		if over ~= button_hover then
			button_hover = over
			local b = button:get('b')
			if b then button:set_color(b, over and C.hover or C.bar) end
		end
	end
	if button:mouse(kind, x, y, delta) then return true end
	if sm_otb:mouse(kind, x, y, delta) or warp_otb:mouse(kind, x, y, delta) then return true end
	return win:mouse(kind, x, y, delta)
end)


windower.register_event('load', 'login', function()
	if windower.ffxi.get_info().logged_in then build_button(); refresh_extras() end
end)
windower.register_event('logout', function() pad_set(false); button:close(); ui.dock.set(DOCK_NAME); UI_close() end)
windower.register_event('unload', function()
	if pad.on then windower.send_command('keyboard_blockinput 0') end
	ui.dock.set(DOCK_NAME)
end)

windower.register_event('addon command', function(cmd, ...)
	cmd = (cmd or ''):lower()
	if cmd == '' or cmd == 'toggle' or cmd == 'open' then toggle()
	elseif cmd == 'lock' or cmd == 'unlock' then
		settings.locked = cmd == 'lock'; save(); build_button()
		msg('Button ' .. (settings.locked and 'locked (click opens the Hub).' or 'unlocked (drag to move, click to open).'))
	elseif cmd == 'button' then
		settings.show_button = not settings.show_button; save(); build_button()
		msg('Button ' .. (settings.show_button and 'shown.' or 'hidden. //hub still opens the window; //hub button brings it back.'))
	elseif cmd == 'reset' then
		settings.button = {x = defaults.button.x, y = defaults.button.y}
		settings.pos = {x = defaults.pos.x, y = defaults.pos.y}
		save(); build_button(); win:place()
		msg('Button and window moved back to their starting spots.')
	elseif cmd == 'sm' or cmd == 'warp' then
		local v = (select(1, ...) or ''):lower()
		local otb = cmd == 'sm' and sm_otb or warp_otb
		local name = cmd == 'sm' and 'SM' or 'Warp'
		if v == 'reset' then otb:reset(); msg(name .. ' button moved back to its starting spot.')
		elseif v == 'on' or v == 'off' or v == 'auto' then
			settings[cmd] = v; save(); refresh_extras()
			msg(name .. ' button ' .. (v == 'auto' and 'shown when that addon is installed.' or v .. '.'))
		else
			-- no word: flip what you see now
			settings[cmd] = otb:is_shown() and 'off' or 'on'; save(); refresh_extras()
			msg(name .. ' button ' .. settings[cmd] .. '.')
		end
	elseif cmd == 'pad' then
		pad_command(...)
	elseif cmd == 'check' then
		refresh_status(true)
	elseif cmd == 'save' then
		scan(); save_loaded(); if open then build_rows(); render() end
	elseif cmd == 'restore' then
		restore_init(); if open then build_rows(); render() end
	else
		msg('//hub (open/close), //hub lock|unlock, //hub button, //hub reset, //hub check, //hub save, //hub restore')
		msg('//hub sm [on|off|auto|reset]: the SM button (click: //sm start / stop, right-click: stop)')
		msg('//hub warp [on|off|auto|reset]: the Warp button (click: //warp)')
		msg('//hub pad [on|off|key <k>]: controller mode (normally switched by Select through Steam Input)')
	end
end)

-- for tests
Hub = {scan = scan, open = UI_open, close = UI_close, rows = function() return rows end, loaded = function() return loaded end,
	win = win, button = button, build_button = build_button, settings = settings, refresh = refresh_status,
	act = act, is_open = function() return open end, init = init, read_init = read_init, set_startup = set_startup,
	move_startup = move_startup, save_loaded = save_loaded, restore = restore_init, INIT = INIT,
	order_view = function() return order_view end, sm = sm_otb, warp = warp_otb, refresh_extras = refresh_extras,
	pad = pad, pad_set = pad_set}
