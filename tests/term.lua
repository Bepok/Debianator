-- Run by tests/term.sh; arg[1] is the terminal's directory.
package.path = arg[1] .. "/?.lua;" .. package.path
local osk = require("ga36_osk")
local fail = false
local function bad(s) print("FAIL: " .. s); fail = true end
local function eq(name, got, want)
	if got ~= want then bad(("%s: got %s, want %s"):format(name, tostring(got), tostring(want))) end
end

local want = {
	{"Esc", "Tab", "Ctl", "Alt", "|", "~", "/", "\\", "-", "_", "←", "↓", "↑", "→"},
	{"1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "="},
	{"q", "w", "e", "r", "t", "y", "u", "i", "o", "p", "[", "]"},
	{"a", "s", "d", "f", "g", "h", "j", "k", "l", ";", "'", "⌫"},
	{"⇧", "z", "x", "c", "v", "b", "n", "m", ",", ".", "⏎", "space"},
}
eq("rows", #osk.rows, #want)
for r, row in ipairs(want) do
	local got = {}
	for c, k in ipairs(osk.rows[r] or {}) do got[c] = k.label end
	eq("row " .. r, table.concat(got, " "), table.concat(row, " "))
end

-- Puts the highlight on a key by its label.
local function on(s, label)
	for r, row in ipairs(osk.rows) do
		for c, k in ipairs(row) do
			if k.label == label then s.row, s.col = r, c; return s end
		end
	end
	error("no key " .. label)
end
local function at(s) return osk.rows[s.row][s.col].label end

local s = osk.new()
eq("start", at(s), "q")
osk.move(s, 0, -1); eq("wrap left from q", at(s), "]")
osk.move(s, 1, 0); eq("down from ]", at(s), "⌫")
on(s, "→"); osk.move(s, 1, 0); eq("down from →", at(s), "=")

local a
s = osk.new(); osk.hold(s, "ctrl"); on(s, "c"); a = osk.press(s)
eq("ctrl c kind", a and a.kind, "char"); eq("ctrl c text", a and a.text, "c"); eq("ctrl c mod", a and a.mods.ctrl, true)
a = osk.press(s); eq("ctrl released", a and a.mods.ctrl, false)

for _, t in ipairs({{"1", "!"}, {"q", "Q"}, {"-", "`"}, {"/", "?"}, {"=", "+"}, {"[", "{"}, {";", ":"}, {"'", "\""},
	{",", "<"}, {".", ">"}, {"\\", "\\"}, {"|", "|"}}) do
	s = osk.new(); osk.hold(s, "shift"); on(s, t[1]); a = osk.press(s)
	eq("shift " .. t[1], a and a.text, t[2])
end

s = osk.new(); on(s, "⇧"); eq("shift key returns", osk.press(s), nil)
on(s, "a"); a = osk.press(s); eq("shift key then a", a and a.text, "A")
a = osk.press(s); eq("shift released", a and a.text, "a")

s = osk.new(); on(s, "⌫"); a = osk.press(s)
eq("backspace kind", a and a.kind, "key"); eq("backspace name", a and a.name, "backspace")
on(s, "space"); a = osk.press(s); eq("space", a and a.text, " ")
on(s, "|"); a = osk.press(s); eq("pipe", a and a.text, "|")
on(s, "←"); a = osk.press(s); eq("left", a and a.name, "left")
on(s, "Esc"); a = osk.press(s); eq("esc", a and a.name, "escape")

s = osk.new(); osk.hold(s, "shift")
eq("label shifted", osk.label(s, osk.rows[2][1]), "!")
osk.hold(s, "shift"); eq("hold toggles off", osk.label(s, osk.rows[2][1]), "1")

-- Scrollback: the last lines pushed off the top, and which line each screen row shows when scrolled back.
local scroll = require("ga36_scroll")
local sb = scroll.new(3)
for i = 1, 5 do scroll.push(sb, "line" .. i) end
eq("kept", scroll.count(sb), 3)
eq("oldest kept", scroll.get(sb, 1), "line3")
eq("newest", scroll.get(sb, 3), "line5")
eq("clamp up", scroll.clamp(sb, 99), 3)
eq("clamp down", scroll.clamp(sb, -4), 0)
-- 20 screen rows scrolled back 2: rows 0 and 1 show the two newest pushed lines, row 2 shows screen row 0.
local kind, i = scroll.source(sb, 0, 2); eq("row 0 kind", kind, "back"); eq("row 0 line", scroll.get(sb, i), "line4")
kind, i = scroll.source(sb, 1, 2); eq("row 1 line", scroll.get(sb, i), "line5")
kind, i = scroll.source(sb, 2, 2); eq("row 2 kind", kind, "screen"); eq("row 2 screen row", i, 0)
kind, i = scroll.source(sb, 5, 0); eq("not scrolled", kind .. i, "screen5")

-- A cell's character as drawn: binary output gives libvterm code points LÖVE cannot encode (above U+10FFFF,
-- surrogates); those become U+FFFD instead of an error screen.
local vterm = require("ga36_vterm")
eq("plain", vterm.codepoint(0x61), 0x61)
eq("polish", vterm.codepoint(0x17C), 0x17C)
eq("last valid", vterm.codepoint(0x10FFFF), 0x10FFFF)
eq("above unicode", vterm.codepoint(0x110000), 0xFFFD)
eq("6-byte form", vterm.codepoint(0x7FFFFFFF), 0xFFFD)
eq("surrogate", vterm.codepoint(0xD800), 0xFFFD)

-- A cell's text: its base character, and apart from it any combining marks (drawn over the base: LÖVE gives a mark
-- a full column of its own), as UTF-8; an empty cell is a space with no marks.
local ffi = require("ffi")
-- Padded with zeros: LuaJIT repeats a lone initializer into every element.
local function cell(t)
	local c = ffi.new("uint32_t[6]")
	for i, v in ipairs(t) do c[i - 1] = v end
	return c
end
eq("empty", vterm.cell_text(cell({0})), " ")
eq("ascii", vterm.cell_text(cell({0x61})), "a")
eq("two bytes", vterm.cell_text(cell({0x17C})), "\197\188")
eq("e + acute", select(1, vterm.cell_text(cell({0x65, 0x301}))), "e")
eq("acute apart", select(2, vterm.cell_text(cell({0x65, 0x301}))), "\204\129")
eq("no marks", select(2, vterm.cell_text(cell({0x65}))), nil)
eq("four bytes", vterm.cell_text(cell({0x1F600})), "\240\159\152\128")
eq("invalid", vterm.cell_text(cell({0x110000})), "\239\191\189")
eq("all six", select(2, vterm.cell_text(cell({0x61, 0x301, 0x302, 0x303, 0x304, 0x305}))),
	"\204\129\204\130\204\131\204\132\204\133")

if fail then os.exit(1) end
print("PASS")
