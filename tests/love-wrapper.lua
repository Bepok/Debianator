-- Run by tests/love-wrapper.sh; arg[1] is the wrapper directory.
package.path = arg[1] .. "/?.lua;" .. package.path
local fit = require("ga36_fit")
local fail = false
local function bad(s) print("FAIL: " .. s); fail = true end
local function eq(name, got, want)
	for i = 1, #want do
		if math.abs(got[i] - want[i]) > 1e-9 then
			bad(("%s: got %s, want %s"):format(name, table.concat(got, ","), table.concat(want, ",")))
			return
		end
	end
end
local function wanted(name, w, h, flags, want)
	if fit.wanted(w, h, flags) ~= want then bad(("wanted %s: not %s"):format(name, tostring(want))) end
end

wanted("800x600", 800, 600, {}, true)
wanted("640x480", 640, 480, {}, false)
wanted("resizable", 1280, 720, {resizable = true}, true)
wanted("resizable desktop size", 0, 0, {resizable = true}, false)
wanted("desktop size", 0, 0, {}, false)
wanted("fullscreen", 800, 600, {fullscreen = true}, false)
wanted("320x240", 320, 240, {}, true)

eq("box 800x600", {fit.box(800, 600, 640, 480)}, {0.8, 0, 0})
eq("box 1280x720", {fit.box(1280, 720, 640, 480)}, {0.5, 0, 60})
eq("box 320x240", {fit.box(320, 240, 640, 480)}, {2, 0, 0})
eq("box 400x400", {fit.box(400, 400, 640, 480)}, {1.2, 80, 0})

-- Whole pixels inside the picture, as LÖVE reports them: the far edge is 799, not 800.
eq("click corner", {fit.to_game(640, 480, 800, 600, 0.8, 0, 0)}, {799, 599})
eq("click whole", {fit.to_game(1, 1, 800, 600, 0.8, 0, 0)}, {1, 1})
eq("click top bar", {fit.to_game(320, 30, 1280, 720, 0.5, 0, 60)}, {640, 0})
eq("click origin", {fit.to_game(0, 0, 400, 400, 1.2, 80, 0)}, {0, 0})
eq("bottom bar", {fit.to_game(320, 470, 1280, 720, 0.5, 0, 60)}, {640, 719})

-- A game position on the screen, for love.mouse.setPosition.
eq("to screen", {fit.to_screen(400, 300, 0.8, 0, 0)}, {320, 240})
eq("to screen bars", {fit.to_screen(640, 0, 0.5, 0, 60)}, {320, 60})

if not fail then print("PASS") end
os.exit(fail and 1 or 0)
