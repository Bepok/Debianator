-- Run by tests/term-ffi.sh; arg[1] is the terminal's directory. Prints a C file of static checks: everything
-- ga36_vterm.lua declares, as LuaJIT lays it out, against the real headers. Layouts are under LAYOUT: this LuaJIT
-- runs on the build host, so they are compared with the host compiler (same declaration text, same rules as on the
-- board's ARM, where pointers are 4 bytes); prototypes and the ARM constants go to the armhf compiler.
package.path = arg[1] .. "/?.lua;" .. package.path
local ffi = require("ffi")
local v = require("ga36_vterm")
ffi.cdef(v.types .. v.funcs)
local out = {
	"#define _GNU_SOURCE", "#include <stddef.h>", "#include <vterm.h>", "#include <pty.h>", "#include <unistd.h>",
	"#include <fcntl.h>", "#include <signal.h>", "#include <errno.h>", "#include <sys/ioctl.h>",
	"#include <sys/wait.h>",
	-- Each prototype again: a mismatch with the header is a conflicting-types error.
	v.funcs,
}
local function check(expr, value) out[#out + 1] = ("_Static_assert((%s) == %d, \"%s\");"):format(expr, value, expr) end
out[#out + 1] = "#ifdef LAYOUT"
for _, t in ipairs({"VTermPos", "VTermColor", "VTermScreenCellAttrs", "VTermScreenCell", "VTermScreenCallbacks",
	"struct winsize"}) do
	check("sizeof(" .. t .. ")", ffi.sizeof(t))
end
for _, f in ipairs({"chars", "width", "attrs", "fg", "bg"}) do
	check("offsetof(VTermScreenCell, " .. f .. ")", ffi.offsetof("VTermScreenCell", f))
end
for _, f in ipairs({"settermprop", "sb_pushline", "sb_popline", "sb_clear"}) do
	check("offsetof(VTermScreenCallbacks, " .. f .. ")", ffi.offsetof("VTermScreenCallbacks", f))
end
for _, f in ipairs({"rgb.red", "rgb.green", "rgb.blue", "indexed.idx"}) do
	local a, b = f:match("(%w+)%.(%w+)")
	check(("offsetof(VTermColor, %s.%s)"):format(a, b), ffi.offsetof(ffi.typeof("VTermColor"), a) +
		ffi.offsetof(ffi.typeof(ffi.new("VTermColor")[a]), b))
end
out[#out + 1] = "#endif"
for _, k in ipairs({"VTERM_KEY_ENTER", "VTERM_KEY_TAB", "VTERM_KEY_BACKSPACE", "VTERM_KEY_ESCAPE", "VTERM_KEY_UP",
	"VTERM_KEY_DOWN", "VTERM_KEY_LEFT", "VTERM_KEY_RIGHT", "VTERM_MOD_NONE", "VTERM_MOD_SHIFT", "VTERM_MOD_ALT",
	"VTERM_KEY_INS", "VTERM_KEY_DEL", "VTERM_KEY_HOME", "VTERM_KEY_END", "VTERM_KEY_PAGEUP", "VTERM_KEY_PAGEDOWN",
	"VTERM_MOD_CTRL", "VTERM_COLOR_RGB", "VTERM_COLOR_INDEXED", "VTERM_COLOR_DEFAULT_FG", "VTERM_COLOR_DEFAULT_BG", "VTERM_PROP_CURSORVISIBLE"}) do
	check(k, tonumber(ffi.C[k]))
end
for _, c in ipairs({"TIOCSWINSZ", "O_NONBLOCK", "F_GETFL", "F_SETFL", "WNOHANG", "SIGHUP", "EAGAIN"}) do
	check(c, v[c])
end
print(table.concat(out, "\n"))
