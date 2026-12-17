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

if fail then os.exit(1) end
print("PASS")
