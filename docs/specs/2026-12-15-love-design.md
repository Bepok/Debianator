# LÖVE games design

Date: 2026-12-15. Status: approved by the owner on 2026-12-15.
Parent design: [`2026-10-14-firmware-design.md`](2026-10-14-firmware-design.md).

## Why

Issue #2 (v1.1.1 feedback) asks for a "Love game loader": the reporter has Lua games made with LÖVE (Love2D) that
should suit this hardware. This is the second of the three requests in #2 (themes, done; LÖVE; a terminal).

## What a board test found (2026-12-15, V1.0 board, dev image v1.1.0-10-g7f9282e)

Debian's `love` 11.5 and its missing libraries (2.6 MB of packages) were installed by hand and a probe game was run
from a transient unit on tty1 with `SDL_VIDEODRIVER=kmsdrm` and the gamepad mapping `ga36-vcmi.service` uses:

- **Graphics work:** OpenGL 2.1, Mesa 25.0.7, Mali400 (lima), on KMS with no display server.
- **The window is always 640x480.** The probe asked for LÖVE's default 800x600 and got `window 640x480 desktop
  640x480 graphics 640x480`. A game that draws at fixed positions for a larger size loses its right and bottom edge.
- **Gamepad works:** "GA36 Gamepad", `isGamepad() = true`, 4 axes, 17 buttons. Every button reaches the game both as
  a joystick button and as a named gamepad button; both sticks and L2/R2 (as trigger axes) report.
- Not tested: audio, a real game, gptokeyb.

## Goals

1. A **LÖVE** system in ES: `.love` files in `love2d` on the `ROMS` partition launch like any other game.
2. **Keyboard-only games are playable** (decided with the owner: gptokeyb, approach B below): while a game runs,
   gptokeyb turns the gamepad into keys and a mouse; a `<game>.gptk` beside `<game>.love` replaces it.
3. **Games made for a larger screen fit** (decided with the owner: scaling wrapper, approach A below): the game draws
   at the size it asks for and the picture is scaled to 640x480, letterboxed; games that size themselves to the window
   are left alone.
4. FN+Start quits to the game list; volume, brightness and the power key work as in other games.
5. README: where games go, the controls, the `.gptk` override, and the limits.

## Non-goals and anti-goals

- No games are shipped, and no download or store.
- No LÖVE versions other than Debian's 11.5 (games written for 0.10 or 12 may not run).
- Unpacked game folders: not supported; `.love` files only.
- No per-game settings UI on the device; `.gptk` files are written on a PC.
- **Anti-goal:** a game that hangs or crashes leaves the player on a black screen. FN+Start must always return to ES.
- **Anti-goal:** a broad sudo rule or running games as root. Games run as `ga36`.

## Approaches

### Controls (decided with the owner: B)

- **A. Gamepad games only.** No extra program; keyboard-only games start but cannot be played.
- **B. gptokeyb (chosen).** The gamepad-to-key program ArkOS and PortMaster use, GPL-2.0 like this project, needs only
  SDL2. Its `.gptk` config format is PortMaster's, so existing per-game configs work. Cost: a pinned app to build, and
  games that read the gamepad themselves also get keys, which a `.gptk` fixes per game. It is also the likely input
  base for the terminal (the third request).
- **C. Debian's xboxdrv.** Packaged, but old, awkward per game, and incompatible with PortMaster configs.

### Screen size (decided with the owner: A)

- **A. Scaling wrapper (chosen).** About a hundred lines of Lua that run the game and scale its picture. Risk: games
  that change their window mode while running.
- **B. No wrapper.** Only games that adapt to the window display correctly; many hobby games would look broken.

## Design

### Packages and builds

- `rootfs/packages.list` adds `love`; mmdebstrap pulls its libraries (LuaJIT, OpenAL, modplug, theora).
- gptokeyb is a pinned app: `versions.env` pins `GPTOKEYB_GIT=https://github.com/PortsMaster/gptokeyb` at
  `5b1284e1502548d476aa38e5979b0a8f48cb7b94` (master, 2026-02-28); `scripts/fetch-apps.sh` and `scripts/tree.sh`
  list it; `apps/build-in-chroot.sh` builds it with CMake (X11 off) into `/usr/local/bin/gptokeyb`.
  The ldd scan there adds its runtime libraries.
- `/dev/uinput` (kernel `CONFIG_INPUT_UINPUT=y`) is root-only by default: a udev rule in the overlay gives the `input`
  group, which `ga36` is in, read-write access.

### ES system

`es_systems.cfg` gains, before `heroes3`:

```xml
<system>
	<name>love2d</name>
	<fullname>LÖVE</fullname>
	<path>/roms/love2d</path>
	<extension>.love .LOVE</extension>
	<command>ga36-love %ROM%</command>
	<platform>love</platform>
	<theme>love</theme>
</system>
```

`ga36-roms-dirs` makes `love2d` from this entry, as for every system. carbon has `love` artwork; epicnoir does not
and shows the system name.

### Launcher: `ga36-love GAME.love`

`/usr/local/bin/ga36-love`, run by ES as `ga36`, in the shape of `ga36-retroarch`:

1. CPU governor to `performance`, back to `schedutil` on exit.
2. Exports `SDL_VIDEODRIVER=kmsdrm` and `SDL_GAMECONTROLLERCONFIG` (the same mapping string as
   `ga36-vcmi.service`; builder's call where the single copy lives, e.g. a file both read).
3. Starts gptokeyb in the background with `GAME.gptk` if it exists beside the game, else with a shipped default
   config holding gptokeyb's standard layout (back = esc, start = enter, a = x, b = z, x = c, y = a, D-pad = arrows,
   left stick = WASD, right stick = mouse pointer, l3 = right click, r3 = left click, l1 = rightshift,
   r1 = leftshift, l2 = home, r2 = end). This is gptokeyb's standard layout except the right stick, which there
   gives End/Home/Left/Right; as a pointer it makes mouse-driven games playable (builder's call). No `-k` kill
   combo: quitting is FN+Start.
4. Exports `XDG_DATA_HOME=/roms/saves`, so LÖVE keeps each game's save in `/roms/saves/love/<identity>` on the
   `ROMS` partition (builder's call): kept across a `dd` update like every other save, and copied by OPTIONS > BACK UP
   SAVES, which already takes all of `/roms/saves`.
5. Runs `love` on the scaling wrapper with the game as its argument, waits for it, then stops gptokeyb.

ES stays running, as it does for RetroArch: LÖVE games are small, unlike Heroes 3.

### Quitting

triggerhappy (`ga36.conf`) adds `BTN_START+KEY_FN` → end `love`: SIGTERM first, so a game that saves in `love.quit`
keeps its save, then SIGKILL after 2 s if it is still running, so a hung game also goes (builder's call). This key combo
already ends Heroes 3, which keeps running in its own unit, so the two rules must not clash: the builder makes one
FN+Start rule end whichever of the two is running. The launcher then sees `love` exit, stops gptokeyb and restores
the governor, and ES redraws.

### Scaling wrapper

`/usr/local/share/ga36-love/` is a LÖVE game directory (`conf.lua`, `main.lua`) that `ga36-love` runs with the
`.love` path as an argument. It:

- mounts the game's `.love` and runs the game's own `conf.lua` to learn the size it wants (default 800x600, as LÖVE),
  then runs the game's `main.lua` with the game's identity, so saves go where the game would put them;
- decides per game (builder's call): the wanted size is the one from the game's `conf.lua` (default 800x600) and
  any later `love.window.setMode`/`updateMode` call, which the wrapper intercepts; a game that sets `fullscreen` or
  asks for the desktop size (0) is left alone, as it sizes itself to the screen; a `resizable` game is scaled like
  any other, since the window is never resized and such a game may read its size before asking for it (Phibonacci
  does); a game smaller than 640x480 is scaled up;
- when the wanted size differs from 640x480, draws each frame of the game into a canvas of the wanted size and draws
  that canvas scaled to 640x480 with black bars, keeping the aspect ratio; when it matches, does nothing;
- makes `love.graphics.getWidth/getHeight/getDimensions` and `love.window.getMode` report the wanted size to the
  game, and maps mouse and touch positions back into it.

LÖVE 11.5 may not allow mounting a `.love` from an arbitrary path (only from the save or source directory); if so,
the builder mounts it another way (for example from its contents as `FileData`) and says which in the plan. A link
in the save directory is not an option: saves are on exFAT, which has no links. **This is the part to prove first on the board.**

### README

A "LÖVE games" entry under Systems: put `.love` files in `love2d`; the default controls table; a `.gptk` beside the
game to change them (PortMaster format, with a one-line example); saves are in `saves/love`; FN+Start quits; games for LÖVE 11 only; bigger
games are scaled to fit; games that read the gamepad may react twice to a button until given a `.gptk`.

## Checks

- `tests/rootfs.sh`: `love` installed, `gptokeyb` present and executable, `ga36-love` root-owned 0755, the wrapper's
  `main.lua` present, the uinput udev rule present, the FN+Start rule covers `love`.
- `tests/roms-part.sh`: `love2d` is created.
- `ga36-love` sets `XDG_DATA_HOME=/roms/saves` (checked in `tests/rootfs.sh`).
- `tests/apps.sh` (or the app check that covers other built binaries): gptokeyb is an armhf ELF.
- On the board, with a fresh image: a free keyboard-only LÖVE game at 800x600 plays with the default layout, is
  scaled with bars and nothing cut off, and has sound; a gamepad-aware game plays; a `.gptk` changes a key; FN+Start
  quits back to ES from a game and from a hung game (an endless loop in a test `.love`); a game's save appears in
  `saves/love` and survives FN+Start; a game that calls `setMode` in `love.load` is scaled; ES is usable afterwards;
  Heroes 3 still quits with FN+Start.

## Left to the builder

- Where the shared gamepad mapping string lives.
- How the wrapper mounts the game (see above) and how it hooks the game's callbacks.
- The FN+Start rule shape that covers both LÖVE and Heroes 3.
- Which free LÖVE games are used for the board checks (licences allowing it; not shipped).
