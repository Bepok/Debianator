-- The terminal: bash in a pty, its output interpreted by libvterm and drawn as 80 columns of 8x16 cells, typed on an
-- on-screen keyboard driven by the pad (ga36_osk) or on a USB keyboard. The program quits when the shell exits.
io.stdout:setvbuf("line")
local ffi = require("ffi")
local utf8 = require("utf8")
local osk = require("ga36_osk")
local scroll = require("ga36_scroll")
local V = require("ga36_vterm")
local lib = V.load()
local C = ffi.C
local lg = love.graphics
-- libvterm calls back into Lua (lines scrolled off the top) from inside vterm_input_write and vterm_set_size: LuaJIT
-- allows that only from interpreted code.
jit.off()

local COLS, CW, CH, KB_H = 80, 8, 16, 160
local SHELL = "/usr/local/share/ga36-term/shell"
local FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"

local vt, screen, state, master, pid, font, keyfont
local rows, shown = 20, true
local kb = osk.new()
local buf = ffi.new("char[4096]")
local cell, pos, color = ffi.new("VTermScreenCell"), ffi.new("VTermPos"), ffi.new("VTermColor")
local lines, dirty = {}, true
-- redraw: something on screen other than the terminal's text changed (the keyboard's highlight, the scroll position).
local redraw = true
-- Lines scrolled off the top (the last 1000), and how far the view is scrolled back into them (0: not at all). Their
-- cells are only copied into a ring of raw cells as they go (a flood of output pushes thousands a second) and turned
-- into drawable lines when scrolled back to.
local SB = 1000
local sb, back = scroll.new(SB), 0
local ring, ring_cols, ring_next, drawn = ffi.new("VTermScreenCell[?]", SB * COLS), {}, 0, {}
local callbacks, pushline, settermprop
-- reaped: the shell's exit was collected. cursor_on: the program shows the cursor (top and less hide it).
local reaped, cursor_on = false, true

-- Keys and libvterm's replies for the shell; what a full pty does not take now waits for the next frame.
local pending = ""
local function flush()
	while true do
		local n = tonumber(lib.vterm_output_read(vt, buf, 4096))
		if n == 0 then break end
		pending = pending .. ffi.string(buf, n)
	end
	while #pending > 0 do
		local n = tonumber(C.write(master, pending, #pending))
		if n <= 0 then return end
		pending = pending:sub(n + 1)
	end
end

local function set_rows(r)
	rows = r
	lib.vterm_set_size(vt, rows, COLS)
	C.ioctl(master, V.TIOCSWINSZ, ffi.new("struct winsize", {rows, COLS, COLS * CW, rows * CH}))
	dirty = true
end

-- Only execv and _exit run in the child: the argv is built and both functions are looked up before the fork.
local function spawn()
	local execv, exit = C.execv, C._exit
	local path = ffi.new("char[?]", #SHELL + 1, SHELL)
	-- Set one by one: a one-element table initializer would fill both slots with path.
	local argv = ffi.new("char *[2]")
	argv[0], argv[1] = path, nil
	local m = ffi.new("int[1]")
	local p = C.forkpty(m, nil, nil, ffi.new("struct winsize", {rows, COLS, COLS * CW, rows * CH}))
	if p == 0 then
		execv(path, argv)
		exit(127)
	end
	assert(p > 0, "forkpty failed")
	master, pid = m[0], p
	local flags = C.fcntl(master, V.F_GETFL)
	C.fcntl(master, V.F_SETFL, ffi.cast("int", bit.bor(flags, V.O_NONBLOCK)))
end

function love.load()
	love.keyboard.setKeyRepeat(true)
	-- LÖVE reads only its own directories: the system font is read with io and passed as data.
	local f = assert(io.open(FONT, "rb"))
	local data = love.filesystem.newFileData(f:read("*a"), "DejaVuSansMono.ttf")
	f:close()
	-- The largest size whose glyphs fit the 8 px column.
	for size = 14, 10, -1 do
		font = lg.newFont(data, size)
		if font:getWidth("M") <= CW then break end
	end
	keyfont = lg.newFont(data, 14)
	vt = lib.vterm_new(rows, COLS)
	lib.vterm_set_utf8(vt, 1)
	screen = lib.vterm_obtain_screen(vt)
	state = lib.vterm_obtain_state(vt)
	lib.vterm_screen_enable_altscreen(screen, 1)
	callbacks = ffi.new("VTermScreenCallbacks")
	callbacks.sb_pushline = pushline
	callbacks.settermprop = settermprop
	lib.vterm_screen_set_callbacks(screen, callbacks, nil)
	lib.vterm_screen_reset(screen, 1)
	spawn()
end

-- Sending keys -------------------------------------------------------------------------------------------------------

local MODS = {shift = lib.VTERM_MOD_SHIFT, alt = lib.VTERM_MOD_ALT, ctrl = lib.VTERM_MOD_CTRL}
local function modbits(m)
	local b = 0
	for k, v in pairs(MODS) do if m and m[k] then b = b + v end end
	return b
end
local KEYS = {
	enter = lib.VTERM_KEY_ENTER, tab = lib.VTERM_KEY_TAB, backspace = lib.VTERM_KEY_BACKSPACE,
	escape = lib.VTERM_KEY_ESCAPE, up = lib.VTERM_KEY_UP, down = lib.VTERM_KEY_DOWN, left = lib.VTERM_KEY_LEFT,
	right = lib.VTERM_KEY_RIGHT, home = lib.VTERM_KEY_HOME, ["end"] = lib.VTERM_KEY_END, delete = lib.VTERM_KEY_DEL,
	pageup = lib.VTERM_KEY_PAGEUP, pagedown = lib.VTERM_KEY_PAGEDOWN, insert = lib.VTERM_KEY_INS,
}

local function send(a)
	if not a then return end
	back = 0
	if a.kind == "key" then
		lib.vterm_keyboard_key(vt, KEYS[a.name], modbits(a.mods))
	else
		for _, cp in utf8.codes(a.text) do lib.vterm_keyboard_unichar(vt, cp, modbits(a.mods)) end
	end
	flush()
end

-- A button standing for a key takes the pending Shift/Ctrl/Alt (L1, R1, the keyboard's modifier keys) with it.
local function button_key(name)
	local m = kb.mods
	kb.mods = {shift = false, ctrl = false, alt = false}
	if name == " " then return send({kind = "char", text = " ", mods = {ctrl = m.ctrl, alt = m.alt}}) end
	send({kind = "key", name = name, mods = m})
end

-- D-pad and left stick: one step at once, then repeated while held.
local held = {}
local function step(dir)
	if shown and held[dir].dpad then
		local d = {up = {-1, 0}, down = {1, 0}, left = {0, -1}, right = {0, 1}}
		osk.move(kb, d[dir][1], d[dir][2])
	else
		button_key(dir)
	end
end
local function press(dir, dpad)
	held[dir] = {t = 0, next = 0.4, dpad = dpad}
	step(dir)
end

local DPAD = {dpup = "up", dpdown = "down", dpleft = "left", dpright = "right"}
function love.gamepadpressed(_, b)
	if DPAD[b] then return press(DPAD[b], true) end
	if b == "a" then return send(osk.press(kb)) end
	if b == "b" then return button_key("backspace") end
	if b == "x" then return button_key("enter") end
	if b == "y" then return button_key(" ") end
	if b == "start" then return button_key("tab") end
	if b == "leftshoulder" then return osk.hold(kb, "shift") end
	if b == "rightshoulder" then return osk.hold(kb, "ctrl") end
	if b == "back" then
		shown = not shown
		set_rows(shown and 20 or 30)
	end
end
function love.gamepadreleased(_, b)
	if DPAD[b] then held[DPAD[b]] = nil end
end

-- L2 and R2 (trigger axes): a page back into the scrollback, or towards the bottom.
local function page(dir)
	back = scroll.clamp(sb, back + dir * (rows - 1))
end
local stick = {x = nil, y = nil, triggerleft = false, triggerright = false}
function love.gamepadaxis(_, axis, v)
	if axis == "triggerleft" or axis == "triggerright" then
		local on = v > 0.5
		if on and not stick[axis] then page(axis == "triggerleft" and 1 or -1); redraw = true end
		stick[axis] = on
		return
	end
	local k, neg, posd
	if axis == "leftx" then k, neg, posd = "x", "left", "right"
	elseif axis == "lefty" then k, neg, posd = "y", "up", "down"
	else return end
	local dir = v < -0.5 and neg or v > 0.5 and posd or nil
	if dir == stick[k] then return end
	if stick[k] then held[stick[k]] = nil end
	stick[k] = dir
	if dir then press(dir, false); redraw = true end
end

-- USB keyboard.
function love.textinput(t)
	send({kind = "char", text = t, mods = {}})
end
local LOVE_KEYS = {
	["return"] = "enter", kpenter = "enter", backspace = "backspace", tab = "tab", escape = "escape", up = "up",
	down = "down", left = "left", right = "right", home = "home", ["end"] = "end", delete = "delete",
	pageup = "pageup", pagedown = "pagedown", insert = "insert",
}
function love.keypressed(key)
	local isDown = love.keyboard.isDown
	local m = {shift = isDown("lshift", "rshift"), ctrl = isDown("lctrl", "rctrl"), alt = isDown("lalt", "ralt")}
	if m.shift and (key == "pageup" or key == "pagedown") then return page(key == "pageup" and 1 or -1) end
	if LOVE_KEYS[key] then return send({kind = "key", name = LOVE_KEYS[key], mods = m}) end
	-- Ctrl and Alt combinations give no text input: send them here.
	if (m.ctrl or m.alt) and #key == 1 then send({kind = "char", text = key, mods = {ctrl = m.ctrl, alt = m.alt}}) end
end

-- The shell ------------------------------------------------------------------------------------------------------------

function love.update(dt)
	local total = 0
	while total < 65536 do
		local n = tonumber(C.read(master, buf, 4096))
		if n > 0 then
			lib.vterm_input_write(vt, buf, n)
			total, dirty = total + n, true
		elseif n == 0 or ffi.errno() ~= V.EAGAIN then
			-- Nothing holds the pty any more (EIO), though the shell may still run: `exec prog >/dev/null ...`.
			-- No blocking wait here, or the screen freezes; love.quit sends the shell SIGHUP.
			print(("ga36-term: the shell's pty closed (read %d, errno %d)"):format(n, ffi.errno()))
			return love.event.quit()
		else
			break
		end
	end
	flush()
	if C.waitpid(pid, nil, V.WNOHANG) == pid then
		print("ga36-term: the shell exited")
		reaped = true
		return love.event.quit()
	end
	for dir, h in pairs(held) do
		h.t = h.t + dt
		if h.t >= h.next then
			h.next = h.next + 0.08
			step(dir)
			redraw = true
		end
	end
end

function love.quit()
	-- A reaped pid may already belong to another process.
	if not reaped then C.kill(pid, V.SIGHUP) end
	C.close(master)
	return false
end

-- Drawing --------------------------------------------------------------------------------------------------------------

-- bright: bold text in one of the 8 basic colours uses its bright version, as terminals do (ls and the prompt
-- show folders in bold blue, unreadable on black otherwise); bold in the default colour is white.
local function rgb(c, bright)
	ffi.copy(color, c, ffi.sizeof(color))
	if bright and bit.band(color.type, lib.VTERM_COLOR_DEFAULT_FG) ~= 0 then return {1, 1, 1} end
	if bright and bit.band(color.type, 0x07) == lib.VTERM_COLOR_INDEXED and color.indexed.idx < 8 then
		color.indexed.idx = color.indexed.idx + 8
	end
	lib.vterm_screen_convert_color_to_rgb(screen, color)
	return {color.rgb.red / 255, color.rgb.green / 255, color.rgb.blue / 255}
end

-- A row as LÖVE coloured text plus its non-default backgrounds; get(c) puts column c's cell in `cell`.
local function make_line(cols, get)
	local text, bgs, marks = {}, {}, {}
	local c = 0
	while c < cols do
		get(c)
		local fg, bg = cell.fg, cell.bg
		local fgc, bgc = rgb(fg, cell.attrs.bold == 1), nil
		if bit.band(bg.type, lib.VTERM_COLOR_DEFAULT_BG) == 0 then bgc = rgb(bg) end
		if cell.attrs.reverse == 1 then fgc, bgc = bgc or {0, 0, 0}, fgc end
		local s, mk = V.cell_text(cell.chars)
		if mk then marks[#marks + 1] = {c, fgc, mk} end
		local w = math.max(1, cell.width)
		-- A double-width glyph takes 8 px of the font's advance: a space keeps the next columns in place.
		if w == 2 then s = s .. " " end
		text[#text + 1], text[#text + 2] = fgc, s
		if bgc then bgs[#bgs + 1] = {c, w, bgc} end
		c = c + w
	end
	return {text = text, bgs = bgs, marks = marks}
end

-- Screen rows are rebuilt only after the screen changed.
local function rebuild()
	for r = 0, rows - 1 do
		pos.row = r
		lines[r] = make_line(COLS, function(c)
			pos.col = c
			lib.vterm_screen_get_cell(screen, pos, cell)
		end)
	end
	dirty = false
end

-- libvterm hands over each line scrolled off the top; a view scrolled back stays on the same lines.
pushline = ffi.cast("int (*)(int, const VTermScreenCell *, void *)", function(cols, cells)
	local slot = ring_next
	ring_next = (ring_next + 1) % SB
	cols = math.min(cols, COLS)
	ffi.copy(ring + slot * COLS, cells, cols * ffi.sizeof("VTermScreenCell"))
	ring_cols[slot], drawn[slot] = cols, nil
	scroll.push(sb, slot)
	if back > 0 then back = scroll.clamp(sb, back + 1) end
	return 1
end)

settermprop = ffi.cast("int (*)(VTermProp, VTermValue *, void *)", function(prop, val)
	if prop == lib.VTERM_PROP_CURSORVISIBLE then cursor_on, dirty = val.boolean ~= 0, true end
	return 1
end)

local function back_line(slot)
	if not drawn[slot] then
		drawn[slot] = make_line(ring_cols[slot], function(c) ffi.copy(cell, ring + slot * COLS + c, ffi.sizeof(cell)) end)
	end
	return drawn[slot]
end

local function draw_keyboard()
	local top = 480 - KB_H
	lg.setColor(0.12, 0.12, 0.14)
	lg.rectangle("fill", 0, top, 640, KB_H)
	lg.setFont(keyfont)
	local fallback = {["⌫"] = "Bksp", ["⏎"] = "Enter", ["⇧"] = "Shift"}
	for r, row in ipairs(osk.rows) do
		local w = 640 / #row
		for c, k in ipairs(row) do
			local x, y = (c - 1) * w, top + (r - 1) * 32
			local on = r == kb.row and c == kb.col
			local lit = k.kind == "mod" and kb.mods[k.mod]
			lg.setColor(on and {1, 1, 1} or lit and {0.3, 0.5, 0.8} or {0.25, 0.25, 0.28})
			lg.rectangle("fill", x + 2, y + 2, w - 4, 28, 4)
			local label = osk.label(kb, k)
			if not keyfont:hasGlyphs(label) then label = fallback[label] or label end
			lg.setColor(on and {0, 0, 0} or {1, 1, 1})
			lg.printf(label, x, y + 16 - keyfont:getHeight() / 2, w, "center")
		end
	end
end

function love.draw()
	if dirty then rebuild() end
	lg.setFont(font)
	local dy = math.floor((CH - font:getHeight()) / 2)
	for r = 0, rows - 1 do
		local kind, i = scroll.source(sb, r, back)
		local l = kind == "back" and back_line(scroll.get(sb, i)) or lines[i]
		if l then
			for _, b in ipairs(l.bgs) do
				lg.setColor(b[3])
				lg.rectangle("fill", b[1] * CW, r * CH, b[2] * CW, CH)
			end
			lg.setColor(1, 1, 1)
			lg.print(l.text, 0, r * CH + dy)
			for _, m in ipairs(l.marks) do
				lg.setColor(m[2])
				lg.print(m[3], m[1] * CW, r * CH + dy)
			end
		end
	end
	if back == 0 and cursor_on then
		lib.vterm_state_get_cursorpos(state, pos)
		lg.setColor(1, 1, 1, 0.6)
		lg.rectangle("fill", pos.col * CW, pos.row * CH, CW, CH)
	elseif back > 0 then
		local label = ("scrolled back %d of %d lines"):format(back, scroll.count(sb))
		lg.setColor(0.3, 0.5, 0.8)
		lg.rectangle("fill", 640 - #label * CW - 8, 0, #label * CW + 8, CH)
		lg.setColor(1, 1, 1)
		lg.print(label, 640 - #label * CW - 4, dy)
	end
	if shown then draw_keyboard() end
end

-- LÖVE's own loop, except that it draws only after input or new output: redrawing an unchanged screen 60 times a
-- second kept one of the four cores busy at an idle prompt.
function love.run()
	love.load()
	love.timer.step()
	return function()
		love.event.pump()
		for name, a, b, c, d, e, f in love.event.poll() do
			if name == "quit" and not (love.quit and love.quit()) then return a or 0 end
			love.handlers[name](a, b, c, d, e, f)
			-- Stick and trigger events come all the time; gamepadaxis sets redraw itself when one changed something.
			if name ~= "gamepadaxis" and name ~= "joystickaxis" then redraw = true end
		end
		love.update(love.timer.step())
		if (dirty or redraw) and lg.isActive() then
			redraw = false
			lg.origin()
			lg.clear(0, 0, 0)
			love.draw()
			lg.present()
		end
		love.timer.sleep(0.01)
	end
end
