-- The C side of the terminal for LuaJIT's FFI: libvterm 0.3.3 (Debian trixie's libvterm0) and the glibc calls that
-- run the shell in a pty. tests/term-ffi.sh checks every layout, constant and prototype here against the armhf
-- headers. Plain Lua: load() is the only part that touches the FFI.
local M = {}

M.types = [[
typedef struct VTerm VTerm;
typedef struct VTermState VTermState;
typedef struct VTermScreen VTermScreen;
typedef struct { int row; int col; } VTermPos;
typedef enum {
	VTERM_COLOR_RGB = 0x00, VTERM_COLOR_INDEXED = 0x01, VTERM_COLOR_TYPE_MASK = 0x01,
	VTERM_COLOR_DEFAULT_FG = 0x02, VTERM_COLOR_DEFAULT_BG = 0x04, VTERM_COLOR_DEFAULT_MASK = 0x06
} VTermColorType;
typedef union {
	uint8_t type;
	struct { uint8_t type; uint8_t red, green, blue; } rgb;
	struct { uint8_t type; uint8_t idx; } indexed;
} VTermColor;
typedef struct {
	unsigned int bold : 1;
	unsigned int underline : 2;
	unsigned int italic : 1;
	unsigned int blink : 1;
	unsigned int reverse : 1;
	unsigned int conceal : 1;
	unsigned int strike : 1;
	unsigned int font : 4;
	unsigned int dwl : 1;
	unsigned int dhl : 2;
	unsigned int small : 1;
	unsigned int baseline : 2;
} VTermScreenCellAttrs;
typedef struct {
	uint32_t chars[6];
	char width;
	VTermScreenCellAttrs attrs;
	VTermColor fg, bg;
} VTermScreenCell;
typedef enum {
	VTERM_MOD_NONE = 0x00, VTERM_MOD_SHIFT = 0x01, VTERM_MOD_ALT = 0x02, VTERM_MOD_CTRL = 0x04,
	VTERM_ALL_MODS_MASK = 0x07
} VTermModifier;
typedef enum {
	VTERM_KEY_NONE, VTERM_KEY_ENTER, VTERM_KEY_TAB, VTERM_KEY_BACKSPACE, VTERM_KEY_ESCAPE,
	VTERM_KEY_UP, VTERM_KEY_DOWN, VTERM_KEY_LEFT, VTERM_KEY_RIGHT,
	VTERM_KEY_INS, VTERM_KEY_DEL, VTERM_KEY_HOME, VTERM_KEY_END, VTERM_KEY_PAGEUP, VTERM_KEY_PAGEDOWN
} VTermKey;
// Only settermprop and sb_pushline are set; the others stay NULL (their struct-by-value arguments are not callable
// from LuaJIT). VTermValue is read only as the boolean of VTERM_PROP_CURSORVISIBLE.
typedef enum { VTERM_PROP_CURSORVISIBLE = 1 } VTermProp;
typedef union { int boolean; int number; } VTermValue;
typedef struct {
	void *damage, *moverect, *movecursor;
	int (*settermprop)(VTermProp prop, VTermValue *val, void *user);
	void *bell, *resize;
	int (*sb_pushline)(int cols, const VTermScreenCell *cells, void *user);
	void *sb_popline, *sb_clear;
} VTermScreenCallbacks;
struct termios;
struct winsize { unsigned short ws_row, ws_col, ws_xpixel, ws_ypixel; };
]]

M.funcs = [[
VTerm *vterm_new(int rows, int cols);
void vterm_free(VTerm *vt);
void vterm_set_size(VTerm *vt, int rows, int cols);
void vterm_set_utf8(VTerm *vt, int is_utf8);
size_t vterm_input_write(VTerm *vt, const char *bytes, size_t len);
size_t vterm_output_read(VTerm *vt, char *buffer, size_t len);
void vterm_keyboard_unichar(VTerm *vt, uint32_t c, VTermModifier mod);
void vterm_keyboard_key(VTerm *vt, VTermKey key, VTermModifier mod);
VTermState *vterm_obtain_state(VTerm *vt);
void vterm_state_get_cursorpos(const VTermState *state, VTermPos *cursorpos);
VTermScreen *vterm_obtain_screen(VTerm *vt);
void vterm_screen_enable_altscreen(VTermScreen *screen, int altscreen);
void vterm_screen_reset(VTermScreen *screen, int hard);
int vterm_screen_get_cell(const VTermScreen *screen, VTermPos pos, VTermScreenCell *cell);
void vterm_screen_convert_color_to_rgb(const VTermScreen *screen, VTermColor *col);
void vterm_screen_set_callbacks(VTermScreen *screen, const VTermScreenCallbacks *callbacks, void *user);
int forkpty(int *amaster, char *name, const struct termios *termp, const struct winsize *winp);
int execv(const char *path, char *const argv[]);
void _exit(int status);
ssize_t read(int fd, void *buf, size_t count);
ssize_t write(int fd, const void *buf, size_t count);
int close(int fd);
int ioctl(int fd, unsigned long request, ...);
int fcntl(int fd, int cmd, ...);
int waitpid(int pid, int *wstatus, int options);
int kill(int pid, int sig);
]]

-- ARM Linux values (checked against the headers by tests/term-ffi.sh).
M.TIOCSWINSZ, M.O_NONBLOCK, M.F_GETFL, M.F_SETFL = 0x5414, 2048, 3, 4
M.WNOHANG, M.SIGHUP, M.EAGAIN = 1, 1, 11

-- Declares everything once; returns libvterm. glibc's calls are in ffi.C.
local lib
function M.load()
	if not lib then
		local ffi = require("ffi")
		ffi.cdef(M.types .. M.funcs)
		lib = ffi.load("vterm.so.0")
	end
	return lib
end

-- What a cell holding code point ch draws: libvterm passes on what the program wrote, binary data included, and
-- LÖVE fails on anything outside Unicode scalar values.
function M.codepoint(ch)
	if ch > 0x10FFFF or (ch >= 0xD800 and ch <= 0xDFFF) then return 0xFFFD end
	return ch
end

local function utf8(cp)
	cp = M.codepoint(cp)
	local c = string.char
	if cp < 0x80 then return c(cp) end
	if cp < 0x800 then return c(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40) end
	if cp < 0x10000 then
		return c(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
	end
	return c(0xF0 + math.floor(cp / 0x40000), 0x80 + math.floor(cp / 0x1000) % 0x40,
		0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
end

-- A cell's chars (up to 6: a base character, then combining marks) as UTF-8: the base, and the marks apart (nil
-- without), to be drawn over the base. An empty cell is a space.
function M.cell_text(chars)
	local ch = tonumber(chars[0])
	if ch == 0 or ch == 0xFFFFFFFF then return " " end
	local marks = {}
	for i = 1, 5 do
		local m = tonumber(chars[i])
		if m == 0 then break end
		marks[#marks + 1] = utf8(m)
	end
	return utf8(ch), #marks > 0 and table.concat(marks) or nil
end

return M
