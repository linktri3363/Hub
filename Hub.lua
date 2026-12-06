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

By Linktri @ Asura. MIT License.
]]

_addon.name = 'Hub'
_addon.author = 'Linktri'
_addon.version = '0.1.0'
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
local Y_LIST = Y_TOP + ROW_H + GAP
local LIST_H = VISIBLE * (ROW_H + 1)
local Y_HELP = Y_LIST + LIST_H + GAP
local HELP_H = 66
local C = ui.palette({on = {255, 40, 92, 60}, pin = {255, 96, 78, 30}})

local pinned = ui.keyset_decode(settings.pinned)
local hidden = ui.keyset_decode(settings.hidden)
local rows = {}
local open = false

local function window_h() return (settings.show_help and (Y_HELP + HELP_H) or Y_HELP) + PAD end

local wheel
local win = ui.window{
	pos = function() return settings.pos end,
	save = save,
	width = W,
	height = window_h,
	font = function() return settings.font, settings.font_size end,
	title_h = ROW_H,
	render = function() render() end,
	on_wheel = function(x, y, delta) return wheel(x, y, delta) end,
}
local scroller = ui.scroller{count = function() return #rows end, visible = VISIBLE, step = 3}

local function build_rows()
	rows = {}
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
	win:add('helpbtn', W - 2 * (ROW_H + GAP) - GAP, 1, ROW_H, ROW_H - 2, {text = '?', text_dy = 1,
		on_click = function() settings.show_help = not settings.show_help; save(); render() end})
	win:add('close', W - ROW_H - GAP, 1, ROW_H, ROW_H - 2, {text = 'X', text_dy = 1, on_click = function() UI_close() end})
	win:add('gsjob', PAD, Y_TOP, 110, ROW_H, {text = 'GS: reload job', on_click = function()
		windower.send_command('gs reload'); msg('GearSwap job file reloaded.') end})
	win:add('showhidden', PAD + 114, Y_TOP, 100, ROW_H, {on_click = function()
		settings.show_hidden = not settings.show_hidden; save(); build_rows(); render() end})
	win:add('refresh', W - PAD - 96, Y_TOP, 96, ROW_H, {text = 'Refresh', on_click = function() refresh_status(false) end})

	local x_btn = W - PAD - 6 - 3 * (BTN_W + 2)
	for i = 1, VISIBLE do
		local y = Y_LIST + (i - 1) * (ROW_H + 1)
		win:add('pin' .. i, PAD, y, 18, ROW_H, {color = C.slot, text = '', text_dy = 2, data = i,
			on_click = function(w) local a = rows[scroller:get() + w.data]; if a then toggle_key(pinned, 'pinned', a) end end,
			on_right = function(w) local a = rows[scroller:get() + w.data]; if a then toggle_key(hidden, 'hidden', a) end end})
		win:add('row' .. i, PAD + 20, y, x_btn - PAD - 22, ROW_H, {color = C.slot, text = '', text_dy = 2, data = i,
			on_right = function(w) local a = rows[scroller:get() + w.data]; if a then toggle_key(hidden, 'hidden', a) end end})
		for k, verb in ipairs({'load', 'reload', 'unload'}) do
			win:add(verb .. i, x_btn + (k - 1) * (BTN_W + 2), y, BTN_W, ROW_H, {text = verb:sub(1, 1):upper(), text_dy = 2,
				data = i, on_click = function(w) local a = rows[scroller:get() + w.data]; if a then act(a, verb) end end})
		end
	end
	win:add('track', W - PAD - 4, Y_LIST, 4, LIST_H, {color = C.track, label = false})
	win:add('thumb', W - PAD - 4, Y_LIST, 4, 20, {color = C.thumb, label = false})
	win:add('help', PAD, Y_HELP, W - 2 * PAD, HELP_H, {color = C.help, size = settings.font_size - 1,
		visible = function() return settings.show_help end, text = ui.wrap(
		ui.DIM .. 'L / R / U: load, reload, unload. ' .. ui.GREEN .. 'Green' .. ui.DIM ..
		' names are loaded. Left box: click to pin to the top. Right-click a name to hide it ' ..
		'(Show hidden brings them back). Drag the title bar to move.', ui.chars(W - 2 * PAD, settings.font_size - 1), 4)})
end

render = function()
	if not open then return end
	local top = scroller:get()
	for i = 1, VISIBLE do
		local a = rows[top + i]
		local pin, row = win:get('pin' .. i), win:get('row' .. i)
		local vis = a ~= nil
		for _, id in ipairs({'pin', 'row', 'load', 'reload', 'unload'}) do win:get(id .. i).visible = vis end
		if a then
			local key = a.folder:lower()
			local on = is_loaded(a)
			pin.label:text(pinned[key] and (ui.GOLD .. '*') or (ui.DIM .. '.'))
			win:set_color(pin, pinned[key] and C.pin or win:hover_color(pin, C.slot))
			local name = (hidden[key] and ui.DIM .. '(hidden) ' or '') .. (on and ui.GREEN or (status_known and ui.DIM or ui.WHITE))
				.. a.name
			row.label:text(ui.short(name, 80))
			win:set_color(row, on and C.on or C.slot)
			win:get('load' .. i).visible = not on
			win:get('unload' .. i).visible = on and not is_self(a)
			for _, verb in ipairs({'load', 'reload', 'unload'}) do
				local b = win:get(verb .. i)
				win:set_color(b, win:hover_color(b, C.button))
			end
		end
	end
	local sh = win:get('showhidden')
	sh.label:text(settings.show_hidden and 'Hide hidden' or 'Show hidden')
	for _, id in ipairs({'gsjob', 'showhidden', 'refresh', 'helpbtn', 'close'}) do
		local w = win:get(id); win:set_color(w, win:hover_color(w, C.button))
	end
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
-- The "Hub" button: drag to move (unless locked), click to open.
--------------------------------------------------------------------------------------------------
local BW, BH = 40, 20
local press_pos
local button
button = ui.window{
	pos = function() return settings.button end,
	width = BW, height = BH,
	font = function() return settings.font, settings.font_size end,
	title_h = BH,
	render = function()
		local b = button:get('b')
		if b then button:set_color(b, button.hovered and C.hover or C.bar) end
	end,
	on_moved = function()
		local p = settings.button
		if press_pos and math.abs(p.x - press_pos.x) < 3 and math.abs(p.y - press_pos.y) < 3 then
			p.x, p.y = press_pos.x, press_pos.y   -- a click, not a drag
			button:place()
			toggle()
		else
			save()
		end
	end,
}

local function build_button()
	button:clear()
	button:add('b', 0, 0, BW, BH, {color = C.bar, text = ui.GOLD .. 'Hub', text_dy = 2,
		on_click = settings.locked and function() toggle() end or nil})
	if settings.show_button then button:open(); button:apply_visibility() else button:close() end
end

--------------------------------------------------------------------------------------------------
-- Events and commands
--------------------------------------------------------------------------------------------------
windower.register_event('mouse', function(kind, x, y, delta, blocked)
	if blocked then return end
	if kind == 1 then press_pos = {x = settings.button.x, y = settings.button.y} end
	if button:mouse(kind, x, y, delta) then return true end
	return win:mouse(kind, x, y, delta)
end)

windower.register_event('load', 'login', function()
	if windower.ffxi.get_info().logged_in then build_button() end
end)
windower.register_event('logout', function() button:close(); UI_close() end)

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
	elseif cmd == 'check' then
		refresh_status(true)
	else
		msg('//hub (open/close), //hub lock|unlock, //hub button, //hub reset, //hub check')
	end
end)

-- for tests
Hub = {scan = scan, open = UI_open, close = UI_close, rows = function() return rows end, loaded = function() return loaded end,
	win = win, button = button, build_button = build_button, settings = settings, refresh = refresh_status,
	act = act, is_open = function() return open end}
