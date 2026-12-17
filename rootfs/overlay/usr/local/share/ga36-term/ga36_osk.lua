-- The terminal's on-screen keyboard: its rows, the highlight and what a press types. Plain Lua, tested by
-- tests/term.lua. Shift, Ctrl and Alt apply to the next key, then release.
local osk = {}

-- US layout shifted symbols; letters shift to capitals.
local shifted = {
	["1"] = "!", ["2"] = "@", ["3"] = "#", ["4"] = "$", ["5"] = "%", ["6"] = "^", ["7"] = "&", ["8"] = "*",
	["9"] = "(", ["0"] = ")", ["="] = "+", ["["] = "{", ["]"] = "}", [";"] = ":", ["'"] = "\"", [","] = "<",
	["."] = ">", ["/"] = "?", ["-"] = "`",
}
local named = {
	Esc = "escape", Tab = "tab", ["⌫"] = "backspace", ["⏎"] = "enter",
	["←"] = "left", ["↓"] = "down", ["↑"] = "up", ["→"] = "right",
}
local mods = {Ctl = "ctrl", Alt = "alt", ["⇧"] = "shift"}

local function key(label)
	if named[label] then return {label = label, kind = "key", name = named[label]} end
	if mods[label] then return {label = label, kind = "mod", mod = mods[label]} end
	if label == "space" then return {label = label, kind = "char", text = " "} end
	return {label = label, kind = "char", text = label, shifted = shifted[label] or label:upper()}
end

osk.rows = {}
for r, line in ipairs({
	"Esc Tab Ctl Alt | ~ / \\ - _ ← ↓ ↑ →",
	"1 2 3 4 5 6 7 8 9 0 =",
	"q w e r t y u i o p [ ]",
	"a s d f g h j k l ; ' ⌫",
	"⇧ z x c v b n m , . ⏎ space",
}) do
	osk.rows[r] = {}
	for label in line:gmatch("%S+") do table.insert(osk.rows[r], key(label)) end
end

function osk.new()
	return {row = 3, col = 1, mods = {shift = false, ctrl = false, alt = false}}
end

-- Wraps within a row; between rows of different length the column is clamped to the shorter row.
function osk.move(s, dr, dc)
	if dr ~= 0 then
		s.row = (s.row - 1 + dr) % #osk.rows + 1
		s.col = math.min(s.col, #osk.rows[s.row])
	end
	if dc ~= 0 then
		local n = #osk.rows[s.row]
		s.col = (s.col - 1 + dc) % n + 1
	end
end

-- L1 and R1, and pressing a modifier key: on for the next key, or off again if already on.
function osk.hold(s, mod)
	s.mods[mod] = not s.mods[mod]
end

function osk.label(s, k)
	if s.mods.shift and k.shifted then return k.shifted end
	return k.label
end

function osk.press(s)
	local k = osk.rows[s.row][s.col]
	if k.kind == "mod" then osk.hold(s, k.mod); return nil end
	local m = s.mods
	local a
	if k.kind == "key" then
		a = {kind = "key", name = k.name, mods = {shift = m.shift, ctrl = m.ctrl, alt = m.alt}}
	else
		local text = m.shift and k.shifted or k.text
		a = {kind = "char", text = text, mods = {shift = false, ctrl = m.ctrl, alt = m.alt}}
	end
	s.mods = {shift = false, ctrl = false, alt = false}
	return a
end

return osk
