-- Scaling maths of the LÖVE wrapper: no LÖVE calls, so tests/love-wrapper.sh runs it with plain LuaJIT.
local fit = {}

-- Whether a game asking for a w x h window needs its picture scaled to the 640x480 screen. A resizable or fullscreen
-- game sizes itself to the window it gets, so it is left alone.
function fit.wanted(w, h, flags)
	if flags.resizable or flags.fullscreen then return false end
	return not (w == 640 and h == 480)
end

-- The largest scale that fits a gw x gh picture into sw x sh, and the offset that centres it.
function fit.box(gw, gh, sw, sh)
	local scale = math.min(sw / gw, sh / gh)
	return scale, (sw - gw * scale) / 2, (sh - gh * scale) / 2
end

-- A screen position in game coordinates, clamped to the picture (a click on a black bar lands on its edge).
function fit.to_game(x, y, gw, gh, scale, ox, oy)
	local gx = math.max(0, math.min(gw, (x - ox) / scale))
	local gy = math.max(0, math.min(gh, (y - oy) / scale))
	return gx, gy
end

return fit
