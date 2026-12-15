-- LÖVE wrapper of ga36-love, run as `love /usr/local/share/ga36-love GAME.love`. Loads the game's .love under this
-- directory's files and reads the game's conf.lua; main.lua then runs the game, scaled to the 640x480 screen.
-- LÖVE 11 mounts only paths inside its own directories, so the .love is read with io and mounted from memory.
-- A game error goes to the journal too (ga36-love runs under ES), then to LÖVE's own error screen.
local screen = love.errorhandler or love.errhand
function love.errorhandler(msg)
	print(debug.traceback("ga36-love: " .. tostring(msg), 2))
	return screen(msg)
end

-- arg is still the raw command line here: the game is the first argument after this directory.
local path = assert(love.arg.parseGameArguments(arg)[1], "usage: love /usr/local/share/ga36-love GAME.love")
local f = assert(io.open(path, "rb"))
local bytes = f:read("*a")
f:close()
local data = love.filesystem.newFileData(bytes, "game.love")
-- Appended, so this directory's conf.lua and main.lua win over the game's; a second mount keeps the game's own
-- conf.lua and main.lua readable under ga36_game/.
assert(love.filesystem.mount(data, "game.love", "/", true), "cannot mount " .. path)
assert(love.filesystem.mount(data, "game2.love", "ga36_game", true), "cannot mount " .. path)

local game = {width = 800, height = 600, flags = {}}
package.loaded.ga36_game = game

function love.conf(t)
	t.identity = path:match("([^/]+)%.[^./]*$") or "game"
	if love.filesystem.getInfo("ga36_game/conf.lua") then
		local env = setmetatable({love = setmetatable({}, {__index = love})}, {__index = _G})
		local chunk = assert(love.filesystem.load("ga36_game/conf.lua"))
		setfenv(chunk, env)
		chunk()
		local conf = rawget(env.love, "conf")
		if conf then conf(t) end
	end
	-- t.window is false for a game that opens its window itself, in love.load.
	local w = t.window or {}
	game.width, game.height = w.width or 800, w.height or 600
	game.flags = {resizable = w.resizable, fullscreen = w.fullscreen}
	game.title = w.title
	if t.window then
		t.window.width, t.window.height = 640, 480
		t.window.resizable, t.window.fullscreen = false, false
	end
end
