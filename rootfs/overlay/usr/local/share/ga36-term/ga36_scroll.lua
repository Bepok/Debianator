-- The terminal's scrollback: the last lines libvterm pushed off the top, oldest first, and which line each screen row
-- shows when the view is scrolled back. Plain Lua, tested by tests/term.lua.
local scroll = {}

function scroll.new(max) return {max = max, first = 1, n = 0, lines = {}} end

function scroll.push(sb, line)
	if sb.n < sb.max then
		sb.n = sb.n + 1
	else
		sb.lines[sb.first] = nil
		sb.first = sb.first + 1
	end
	sb.lines[sb.first + sb.n - 1] = line
end

function scroll.count(sb) return sb.n end

-- i = 1 is the oldest kept line, count(sb) the newest.
function scroll.get(sb, i) return sb.lines[sb.first + i - 1] end

function scroll.clamp(sb, back) return math.max(0, math.min(back, sb.n)) end

-- Scrolled back by `back` lines, screen row r (0-based) shows scrollback line i ("back", i) or screen row i
-- ("screen", i).
function scroll.source(sb, r, back)
	if r < back then return "back", sb.n - back + r + 1 end
	return "screen", r - back
end

return scroll
