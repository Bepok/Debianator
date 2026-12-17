-- The terminal (Tools > Terminal): a LÖVE program, run by Terminal.sh as `love /usr/local/share/ga36-term`.
function love.conf(t)
	t.identity = "ga36-term"
	t.window.title = "Terminal"
	t.window.width, t.window.height = 640, 480
	-- No sound or video threads: the shell is started with forkpty from this process.
	t.modules.audio, t.modules.sound, t.modules.video, t.modules.physics = false, false, false, false
end
