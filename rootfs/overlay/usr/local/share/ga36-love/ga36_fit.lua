-- Scaling maths of the LÖVE wrapper: no LÖVE calls, so tests/love-wrapper.sh runs it with plain LuaJIT.
local fit = {}

-- Whether a game asking for a w x h window needs its picture scaled to the 640x480 screen. A fullscreen game, or one
-- asking for the desktop size (0), sizes itself to the screen, so it is left alone. A resizable game is scaled like any
-- other: the window is never resized here, and such a game may have read its size before asking for it.
function fit.wanted(w, h, flags)
	if flags.fullscreen or w == 0 or h == 0 then return false end
	return not (w == 640 and h == 480)
end

-- The largest scale that fits a gw x gh picture into sw x sh, and the offset that centres it.
function fit.box(gw, gh, sw, sh)
	local scale = math.min(sw / gw, sh / gh)
	return scale, (sw - gw * scale) / 2, (sh - gh * scale) / 2
end

-- A screen position in game coordinates: whole pixels, as LÖVE gives them, clamped to the picture (a click on a black
-- bar lands on its edge, the last pixel inside).
function fit.to_game(x, y, gw, gh, scale, ox, oy)
	local gx = math.max(0, math.min(gw - 1, math.floor((x - ox) / scale)))
	local gy = math.max(0, math.min(gh - 1, math.floor((y - oy) / scale)))
	return gx, gy
end

-- A game position on the screen.
function fit.to_screen(gx, gy, scale, ox, oy)
	return math.floor(gx * scale + ox), math.floor(gy * scale + oy)
end

return fit
