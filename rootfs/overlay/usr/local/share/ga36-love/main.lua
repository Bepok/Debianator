-- Runs the game conf.lua loaded. When the game wants another size than the 640x480 screen (ga36_fit.wanted), "the
-- screen" it draws on is a canvas of its size, which each present draws scaled to fit with black bars; the game is told
-- its own size and gets mouse and touch positions in it. Hooking present, not love.run, keeps a game's own love.run
-- scaled too.
local fit = require("ga36_fit")
local game = require("ga36_game")
local lg, lw, lm = love.graphics, love.window, love.mouse
local real = {
	setMode = lw.setMode, updateMode = lw.updateMode, getMode = lw.getMode,
	getWidth = lg.getWidth, getHeight = lg.getHeight, getDimensions = lg.getDimensions,
	setCanvas = lg.setCanvas, getCanvas = lg.getCanvas, present = lg.present, reset = lg.reset,
	getPosition = lm.getPosition, getX = lm.getX, getY = lm.getY, setPosition = lm.setPosition,
}

local scaled, canvas, scale, ox, oy
-- With a stencil buffer, as the real screen has one: love.graphics.stencil needs it.
local function bind() real.setCanvas({canvas, stencil = true}) end
local function resize()
	local was = scaled
	scaled = fit.wanted(game.width, game.height, game.flags)
	if scaled then
		canvas = lg.newCanvas(game.width, game.height)
		canvas:setFilter("linear", "linear")
		scale, ox, oy = fit.box(game.width, game.height, real.getWidth(), real.getHeight())
		bind()
	else
		canvas = nil
		if was then real.setCanvas() end
	end
end
resize()
if game.title then lw.setTitle(game.title) end

-- The window stays 640x480: a size change only changes the picture the game draws. As in LÖVE, setMode sets every
-- flag (left out: the default), updateMode only those it is given.
function lw.setMode(w, h, flags)
	flags = flags or {}
	game.width, game.height = w, h
	game.flags = {resizable = flags.resizable, fullscreen = flags.fullscreen}
	resize()
	return true
end
function lw.updateMode(w, h, flags)
	flags = flags or {}
	game.width, game.height = w or game.width, h or game.height
	for _, k in ipairs({"resizable", "fullscreen"}) do
		if flags[k] ~= nil then game.flags[k] = flags[k] end
	end
	resize()
	return true
end
function lw.getMode()
	local w, h, flags = real.getMode()
	if not scaled then return w, h, flags end
	return game.width, game.height, flags
end
function lg.getWidth() if scaled then return game.width end return real.getWidth() end
function lg.getHeight() if scaled then return game.height end return real.getHeight() end
function lg.getDimensions() if scaled then return game.width, game.height end return real.getDimensions() end

-- "Back to the screen" means back to the game's canvas.
function lg.setCanvas(...)
	if scaled and (select("#", ...) == 0 or (...) == nil) then return bind() end
	return real.setCanvas(...)
end
function lg.getCanvas(...)
	local c = real.getCanvas(...)
	if scaled and c == canvas then return nil end
	return c
end
function lg.reset()
	real.reset()
	if scaled then bind() end
end

-- LÖVE refuses these while a canvas is active: the game's canvas is set aside for them.
local function unbound(t, name)
	local f = t[name]
	t[name] = function(...)
		if not scaled or real.getCanvas() ~= canvas then return f(...) end
		real.setCanvas()
		local r = {f(...)}
		bind()
		return unpack(r)
	end
end
unbound(love.event, "pump")
unbound(love.event, "wait")
unbound(lw, "setFullscreen")

function lg.present()
	if not scaled then return real.present() end
	real.setCanvas()
	lg.push("all")
	real.reset()
	lg.clear(0, 0, 0)
	lg.setBlendMode("alpha", "premultiplied")
	lg.draw(canvas, ox, oy, 0, scale, scale)
	lg.pop()
	real.present()
	bind()
end

-- For the error handler (conf.lua): the error screen is drawn on the real screen at its real size.
function game.unscale()
	scaled = false
	for k, f in pairs({setMode = real.setMode, updateMode = real.updateMode, getMode = real.getMode}) do lw[k] = f end
	for _, k in ipairs({"getWidth", "getHeight", "getDimensions", "setCanvas", "getCanvas", "present", "reset"}) do
		lg[k] = real[k]
	end
end

local function to_game(x, y)
	if not scaled then return x, y end
	return fit.to_game(x, y, game.width, game.height, scale, ox, oy)
end
function lm.getPosition() return to_game(real.getPosition()) end
function lm.getX() return (to_game(real.getPosition())) end
function lm.getY() return select(2, to_game(real.getPosition())) end
function lm.setPosition(x, y)
	if not scaled then return real.setPosition(x, y) end
	return real.setPosition(fit.to_screen(x, y, scale, ox, oy))
end

local h = love.handlers
local function positional(name, moves)
	local orig = h[name]
	h[name] = function(a, b, c, d, e, f)
		if name:find("^touch") then
			local x, y = to_game(b, c)
			if scaled and moves then d, e = d / scale, e / scale end
			return orig(a, x, y, d, e, f)
		end
		local x, y = to_game(a, b)
		if scaled and moves then c, d = c / scale, d / scale end
		return orig(x, y, c, d, e, f)
	end
end
positional("mousepressed")
positional("mousereleased")
positional("mousemoved", true)
positional("touchpressed", true)
positional("touchreleased", true)
positional("touchmoved", true)

-- The game's main.lua last.
assert(love.filesystem.load("ga36_game/main.lua"))()
