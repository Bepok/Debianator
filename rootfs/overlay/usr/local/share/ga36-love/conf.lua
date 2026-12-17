-- LÖVE wrapper of ga36-love, run as `love /usr/local/share/ga36-love GAME.love`. Loads the game's .love under this
-- directory's files and reads the game's conf.lua; main.lua then runs the game, scaled to the 640x480 screen.
-- LÖVE 11 mounts only paths inside its own directories, so the .love is read with io and mounted from memory.
-- A game error goes to the journal too (ga36-love runs under ES), then to LÖVE's own error screen, drawn on the real
-- screen: main.lua's scaling is undone first.
local screen = love.errorhandler or love.errhand
local game = {width = 800, height = 600, flags = {}}
package.loaded.ga36_game = game
function love.errorhandler(msg)
	print(debug.traceback("ga36-love: " .. tostring(msg), 2))
	if game.unscale then game.unscale() end
	return screen(msg)
end

-- arg is still the raw command line here: the game is the first argument after this directory.
local path = assert(love.arg.parseGameArguments(arg)[1], "usage: love /usr/local/share/ga36-love GAME.love")
-- Taken off the command line: the game's love.load gets the arguments after its path, as under plain LÖVE.
for i = 1, #arg do if arg[i] == path then table.remove(arg, i) break end end
local f = assert(io.open(path, "rb"))
local bytes = f:read("*a")
f:close()
local data = love.filesystem.newFileData(bytes, "game.love")
-- Appended, so this directory's conf.lua and main.lua win over the game's; a second mount keeps the game's own
-- conf.lua and main.lua readable under ga36_game/.
assert(love.filesystem.mount(data, "game.love", "/", true), "cannot mount " .. path)
assert(love.filesystem.mount(data, "game2.love", "ga36_game", true), "cannot mount " .. path)

function love.conf(t)
	t.identity = path:match("([^/]+)%.[^./]*$") or "game"
	-- Run as LÖVE runs it, so globals it sets are seen by the game's main.lua; it may define its own love.conf.
	if love.filesystem.getInfo("ga36_game/conf.lua") then
		love.conf = nil
		assert(love.filesystem.load("ga36_game/conf.lua"))()
		if love.conf then love.conf(t) end
	end
	-- t.window is false for a game that opens its window itself, in love.load: the window is opened anyway, and the
	-- game's setMode then only sets the size of its picture.
	local w = t.window or {}
	game.width, game.height = w.width or 800, w.height or 600
	game.flags = {resizable = w.resizable, fullscreen = w.fullscreen}
	game.title = w.title
	t.window = w
	w.width, w.height = 640, 480
	w.resizable, w.fullscreen = false, false
end
