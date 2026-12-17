-- Run by tests/love-wrapper.sh; arg[1] is the wrapper directory, arg[2] a scratch file to stand in for a .love.
-- Boots conf.lua and main.lua against a stand-in `love` table that records what they ask of LÖVE, with small test
-- games for the patterns ordinary LÖVE 11 games use: globals in conf.lua, t.window = false, love.graphics.stencil
-- and their own love.run.
local dir, scratch = arg[1], arg[2]
package.path = dir .. "/?.lua;" .. package.path
local fail = false
local function bad(s) print("FAIL: " .. s); fail = true end

local SCREEN = {}
local function boot(name, files)
	package.loaded.ga36_game, package.loaded.ga36_fit = nil, nil
	local log, bound = {}, SCREEN
	local canvases = 0
	local function newCanvas(w, h)
		canvases = canvases + 1
		return {w = w, h = h, setFilter = function() end}
	end
	local lg = {
		getWidth = function() return 640 end, getHeight = function() return 480 end,
		getDimensions = function() return 640, 480 end,
		newCanvas = newCanvas,
		setCanvas = function(c)
			if c == nil then bound = SCREEN; log[#log + 1] = {"setCanvas"}; return end
			if type(c) == "table" and c[1] then
				bound = c[1]; log[#log + 1] = {"setCanvas", c[1], c.stencil}
			else
				bound = c; log[#log + 1] = {"setCanvas", c}
			end
		end,
		getCanvas = function() if bound == SCREEN then return nil end return bound end,
		present = function() log[#log + 1] = {"present", bound} end,
		draw = function(d, x, y, r, sx) log[#log + 1] = {"draw", d, bound, x, y, sx} end,
		stencil = function() log[#log + 1] = {"stencil", bound} end,
		isActive = function() return true end,
		getBackgroundColor = function() return 0, 0, 0, 1 end,
	}
	-- As in LÖVE, reset also goes back to the screen.
	lg.reset = function() bound = SCREEN; log[#log + 1] = {"reset"} end
	for _, f in ipairs({"origin", "clear", "push", "pop", "setColor", "setBlendMode", "print"}) do
		lg[f] = function() end
	end
	-- As in LÖVE, these refuse to run while a canvas is active.
	local function screen_only(name)
		return function() if bound ~= SCREEN then error(name .. " cannot be called while a Canvas is active") end end
	end
	local default_handler_width
	love = {
		graphics = lg,
		window = {
			setMode = function() return true end, updateMode = function() return true end,
			getMode = function() return 640, 480, {} end, setTitle = function() end,
			setFullscreen = screen_only("setFullscreen"),
		},
		mouse = {getPosition = function() return 0, 0 end, getX = function() return 0 end,
			getY = function() return 0 end,
			setPosition = function(x, y) log[#log + 1] = {"setPosition", x, y} end},
		handlers = {},
		-- As in LÖVE 11: arg[0] is the wrapper's directory, the arguments after it are the game's.
		arg = {parseGameArguments = function(a) return {unpack(a, 1)} end},
		timer = {step = function() return 0 end, sleep = function() end},
		event = {pump = screen_only("pump"), wait = screen_only("wait"), poll = function() return function() end end},
		errhand = function() default_handler_width = love.graphics.getWidth() end,
		filesystem = {
			newFileData = function() return {} end,
			mount = function() return true end,
			getInfo = function(p) if files[p:gsub("^ga36_game/", "")] then return {} end end,
			load = function(p)
				local src = files[p:gsub("^ga36_game/", "")]
				if not src then return nil, "no " .. p end
				return assert(loadstring(src, p))
			end,
		},
	}
	for _, n in ipairs({"mousepressed", "mousereleased", "mousemoved", "touchpressed", "touchreleased",
		"touchmoved"}) do love.handlers[n] = function() end end
	-- LÖVE 11's own default love.run, which boot uses when no file replaces it.
	function love.run()
		if love.load then love.load(love.arg.parseGameArguments(arg), arg) end
		return function()
			love.event.pump()
			if love.update then love.update(0) end
			lg.origin()
			lg.clear(lg.getBackgroundColor())
			if love.draw then love.draw() end
			lg.present()
		end
	end
	arg = {[0] = dir, scratch}
	dofile(dir .. "/conf.lua")
	local t = {window = {width = 800, height = 600}}
	love.conf(t)
	local ok, err = pcall(dofile, dir .. "/main.lua")
	if not ok then bad(name .. ": main.lua: " .. tostring(err)); return nil end
	local frame = love.run()
	ok, err = pcall(frame)
	if not ok then bad(name .. ": frame: " .. tostring(err)); return nil end
	return {log = log, t = t, handler_width = function() return default_handler_width end}
end

-- The frame reached the screen scaled: the last present shows the screen, after the game's canvas was drawn on it
-- at 640/800.
local function letterboxed(name, r)
	local last_present, drew
	for i, e in ipairs(r.log) do if e[1] == "present" then last_present = i end end
	if not last_present or r.log[last_present][2] ~= SCREEN then bad(name .. ": present not on the screen"); return end
	for i = last_present - 1, 1, -1 do
		local e = r.log[i]
		if e[1] == "draw" and e[3] == SCREEN and type(e[2]) == "table" and e[2].w == 800 then drew = e; break end
	end
	if not drew or math.abs(drew[6] - 0.8) > 1e-9 then bad(name .. ": the game's 800x600 picture was not scaled") end
end

-- A global set in the game's conf.lua is seen by its main.lua.
local r = boot("conf global", {
	["conf.lua"] = "GAME_W = 800\nfunction love.conf(t) t.window.width = GAME_W end",
	["main.lua"] = "assert(GAME_W == 800, 'GAME_W is ' .. tostring(GAME_W))",
})
if r then letterboxed("conf global", r) end
GAME_W = nil

-- t.window = false: the wrapper still opens the 640x480 window, the game's later setMode is scaled.
r = boot("window false", {
	["conf.lua"] = "function love.conf(t) t.window = false end",
	["main.lua"] = "function love.load() love.window.setMode(800, 600) end\nfunction love.draw() end",
})
if r then
	local w = r.t.window
	if type(w) ~= "table" or w.width ~= 640 or w.height ~= 480 then bad("window false: no 640x480 window") end
	letterboxed("window false", r)
end

-- love.graphics.stencil while drawing to "the screen" needs a stencil buffer on the game's canvas.
r = boot("stencil", {
	["main.lua"] = "function love.draw() love.graphics.setCanvas() love.graphics.stencil(function() end) end",
})
if r then
	local seen
	for _, e in ipairs(r.log) do
		if e[1] == "setCanvas" and type(e[2]) == "table" and e[2].w == 800 then
			seen = true
			if not e[3] then bad("stencil: the game's canvas was bound without stencil=true") break end
		end
	end
	if not seen then bad("stencil: the game's canvas was never bound") end
end

-- love.graphics.reset while drawing keeps drawing on the game's canvas.
r = boot("reset", {
	["main.lua"] = "function love.draw() love.graphics.reset() love.graphics.stencil(function() end) end",
})
if r then
	for _, e in ipairs(r.log) do
		if e[1] == "stencil" and e[2] == SCREEN then bad("reset: the game drew on the real screen") end
	end
end

-- A game with its own love.run is still scaled.
r = boot("own run", {
	["main.lua"] = [[
function love.run()
	return function()
		love.event.pump()
		love.window.setFullscreen(false)
		love.graphics.origin()
		love.graphics.clear(0, 0, 0)
		love.graphics.print("hi")
		love.graphics.present()
	end
end]],
})
if r then letterboxed("own run", r) end

-- love.load gets the game's own arguments, as under plain LÖVE: none here, not the wrapper's .love path.
r = boot("args", {["main.lua"] = "function love.load(a) LOAD_ARGS = #a end\nfunction love.draw() end"})
if r and LOAD_ARGS ~= 0 then bad("args: love.load got " .. tostring(LOAD_ARGS) .. " arguments") end
LOAD_ARGS = nil

-- As in LÖVE, setMode without flags drops an earlier fullscreen (the game is scaled again) ...
r = boot("setMode resets", {["main.lua"] = [[
function love.load()
	love.window.setMode(800, 600, {fullscreen = true})
	love.window.setMode(800, 600)
end
function love.draw() end]]})
if r then letterboxed("setMode resets", r) end
-- ... and updateMode keeps the flags it is not given (still fullscreen: not scaled).
r = boot("updateMode keeps", {["main.lua"] = [[
function love.load()
	love.window.setMode(800, 600, {fullscreen = true})
	love.window.updateMode(800, 600, {resizable = true})
end
function love.draw() end]]})
if r then
	for _, e in ipairs(r.log) do
		if e[1] == "draw" and type(e[2]) == "table" and e[2].w == 800 then bad("updateMode keeps: scaled") break end
	end
end

-- love.mouse.setPosition takes game coordinates: 400,300 of 800x600 is the middle of the screen.
r = boot("setPosition", {["main.lua"] = "function love.load() love.mouse.setPosition(400, 300) end\nfunction love.draw() end"})
if r then
	local seen
	for _, e in ipairs(r.log) do if e[1] == "setPosition" then seen = e end end
	if not seen or seen[2] ~= 320 or seen[3] ~= 240 then
		bad("setPosition: the screen got " .. (seen and (seen[2] .. "," .. seen[3]) or "nothing"))
	end
end

-- A game error is shown on the real 640x480 screen, not on the game's hidden canvas.
r = boot("error", {["main.lua"] = "function love.draw() end"})
if r then
	love.errorhandler("boom")
	if r.handler_width() ~= 640 then bad("error: the error screen is laid out for " .. tostring(r.handler_width())) end
end

if fail then os.exit(1) end
print("PASS")
