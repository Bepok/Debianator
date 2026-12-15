-- Runs the game conf.lua loaded. When the game wants another size than the 640x480 screen (ga36_fit.wanted), it
-- draws each frame into a canvas of its size, which is then drawn scaled to fit with black bars; the game is told its
-- own size and gets mouse and touch positions in it.
local fit = require("ga36_fit")
local game = require("ga36_game")
local lg, lw, lm = love.graphics, love.window, love.mouse
local real = {
	setMode = lw.setMode, updateMode = lw.updateMode, getMode = lw.getMode,
	getWidth = lg.getWidth, getHeight = lg.getHeight, getDimensions = lg.getDimensions,
	setCanvas = lg.setCanvas, getCanvas = lg.getCanvas,
	getPosition = lm.getPosition, getX = lm.getX, getY = lm.getY,
}

local scaled, canvas, scale, ox, oy, drawing
local function resize()
	scaled = fit.wanted(game.width, game.height, game.flags)
	if scaled then
		canvas = lg.newCanvas(game.width, game.height)
		canvas:setFilter("linear", "linear")
		scale, ox, oy = fit.box(game.width, game.height, real.getWidth(), real.getHeight())
	else
		canvas = nil
	end
end
resize()
if game.title then lw.setTitle(game.title) end

-- The window stays 640x480: a size change only changes the picture the game draws.
local function setMode(w, h, flags)
	game.width, game.height = w or game.width, h or game.height
	if flags then game.flags = {resizable = flags.resizable, fullscreen = flags.fullscreen} end
	resize()
	return true
end
lw.setMode = setMode
function lw.updateMode(w, h, flags) return setMode(w, h, flags) end
function lw.getMode()
	local w, h, flags = real.getMode()
	if not scaled then return w, h, flags end
	return game.width, game.height, flags
end
function lg.getWidth() if scaled then return game.width end return real.getWidth() end
function lg.getHeight() if scaled then return game.height end return real.getHeight() end
function lg.getDimensions() if scaled then return game.width, game.height end return real.getDimensions() end

-- Inside the game's draw, "back to the screen" means back to the game's canvas.
function lg.setCanvas(...)
	if drawing and scaled and (select("#", ...) == 0 or (...) == nil) then return real.setCanvas(canvas) end
	return real.setCanvas(...)
end
function lg.getCanvas(...)
	local c = real.getCanvas(...)
	if drawing and c == canvas then return nil end
	return c
end

local function to_game(x, y)
	if not scaled then return x, y end
	return fit.to_game(x, y, game.width, game.height, scale, ox, oy)
end
function lm.getPosition() return to_game(real.getPosition()) end
function lm.getX() return (to_game(real.getPosition())) end
function lm.getY() return select(2, to_game(real.getPosition())) end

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

-- LÖVE 11's default love.run, with the draw step sent through the canvas when scaled.
function love.run()
	if love.load then love.load(love.arg.parseGameArguments(arg), arg) end
	if love.timer then love.timer.step() end
	local dt = 0
	return function()
		if love.event then
			love.event.pump()
			for name, a, b, c, d, e, f in love.event.poll() do
				if name == "quit" then
					if not love.quit or not love.quit() then return a or 0 end
				end
				love.handlers[name](a, b, c, d, e, f)
			end
		end
		if love.timer then dt = love.timer.step() end
		if love.update then love.update(dt) end
		if lg and lg.isActive() then
			lg.origin()
			if scaled then real.setCanvas(canvas) end
			lg.clear(lg.getBackgroundColor())
			drawing = true
			if love.draw then love.draw() end
			drawing = false
			if scaled then
				real.setCanvas()
				lg.push("all")
				lg.origin()
				lg.clear(0, 0, 0)
				lg.setColor(1, 1, 1, 1)
				lg.setBlendMode("alpha", "premultiplied")
				lg.draw(canvas, ox, oy, 0, scale, scale)
				lg.pop()
			end
			lg.present()
		end
		if love.timer then love.timer.sleep(0.001) end
	end
end

-- The game's main.lua last: its own love.run, if it has one, replaces the one above.
assert(love.filesystem.load("ga36_game/main.lua"))()
