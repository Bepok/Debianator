# Terminal design

Date: 2026-12-17. Status: approved by the owner on 2026-12-17.
Parent design: [`2026-10-14-firmware-design.md`](2026-10-14-firmware-design.md).

## Why

Issue #2 (v1.1.1 feedback) asks for a terminal on the console. This is the last of its three requests (themes and
LÖVE games are done). Today a shell exists only over the USB console, which needs a PC: a root login with no password
on `ttyGS0`. A player holding just the console has no shell at all.

## Goals

1. A **Terminal** entry in ES opens a full-screen Debian shell on the console itself, usable with **no PC and no
   keyboard**: an on-screen keyboard driven by the pad.
2. A USB keyboard on the OTG port also types into it, alongside the pad: **best effort** (owner's call). Keyboards
   through OTG have never been tried on this console, and whether the port switches to host mode is unknown. One
   board check tries one; if it does not work, the README says so and making it work is separate work (device tree,
   kernel). The pad covers everything either way. While a keyboard holds the OTG port, the USB console is unavailable
   (same port).
3. **Root through sudo** (decided with the owner): `ga36` may run anything with `sudo`, with no password. The owner's
   reasoning: it is a single-user handheld.
4. Programs look right: colours, cursor movement and full-screen programs (`nano`, `less`, `top`).
5. An editor is on the image: `nano`.
6. README: how to open it, the buttons, and the USB console as the other way to a shell.

## Non-goals and anti-goals

- No copy and paste, tabs or split views.
- No network: installing packages waits for Wi-Fi (v1.2).
- No ES rebuild: the entry is a system in `es_systems.cfg`, not a menu item.
- **Anti-goal:** the terminal leaves the player stuck. FN+Start and `exit` always return to ES.
- **Accepted cost (owner's call):** every program `ga36` runs, games included, can use `sudo` too.

## Approaches

- **A. A LÖVE program (chosen by the owner).** Lua, run by Debian's `love` 11.5, which is on the image since the LÖVE
  games work. LuaJIT's FFI reaches Debian's `libvterm0` (escape codes, colours, cursor) and glibc's `forkpty` (the
  shell in a pseudo-terminal). LÖVE already handles the GPU, the gamepad, a USB keyboard's text input and TTF fonts
  on this board. Nothing is compiled. Cost: the Lua FFI declarations depend on libvterm's C structures, pinned by
  Debian trixie's 0.3.3.
- **B. A C program with SDL2 and libvterm**, built in the apps chroot like gptokeyb. Faster drawing, no tie to LÖVE;
  but more code, in C, with hand-written font and keyboard drawing, and every change waits on the ~1 hour emulated
  build.
- **Dropped:** `fbterm` (needs the fbdev interface and cannot draw a keyboard over itself), `kmscon` (not in trixie),
  `foot` and `st` (need a display server).

## Design

### Packages and files

- `rootfs/packages.list`: `libvterm0`, `fonts-dejavu-core` (DejaVu Sans Mono) and `nano`.
- `/usr/local/share/ga36-term/`: the LÖVE program (`conf.lua`, `main.lua`, and plain-Lua modules for what can be
  tested without LÖVE, at least the keyboard layout and key-to-bytes mapping).
- `/usr/local/share/ga36-tools/Terminal.sh` (0755): sets what `ga36-love` sets for SDL (`SDL_VIDEODRIVER=kmsdrm`, the
  gamepad mapping from `/usr/local/share/ga36/gamecontrollerdb.txt`) and `exec`s `love /usr/local/share/ga36-term`.
  No gptokeyb: the terminal reads the pad itself.
- `es_systems.cfg`: a **tools** system, full name **Tools**, path `/usr/local/share/ga36-tools`, extension `.sh`,
  command `%ROM%`, placed last. It is on the system partition, so it cannot be deleted with the games. Themes have no
  art for it and show the name.
- `/etc/sudoers.d/ga36`: `ga36 ALL=(ALL) NOPASSWD: ALL`. The four narrow rules stay; they are covered but harmless.

### Screen

- 640x480, black background, a monospace font (DejaVu Sans Mono) sized so the terminal is **80 columns**: 8 px per
  column, 16 px per row.
- **Keyboard shown:** the terminal is 80x20 (top 320 px), the keyboard is the bottom 160 px.
- **Keyboard hidden:** the terminal is 80x30. Showing or hiding the keyboard resizes the terminal (libvterm and the
  pty's window size), so full-screen programs redraw to fit.
- Full colour as libvterm reports it (the 16 ANSI colours, 256 colours, RGB), bold and reverse video; a visible block
  cursor. `TERM=xterm-256color`.

### Keyboard

Rows as sketched with the owner (the highlighted key shown in reverse):

```
Esc Tab Ctl Alt  |  ~  /  \  -  _  ←  ↓  ↑  →
 1   2   3   4   5   6   7   8   9   0   =
 q   w   e   r   t   y   u   i   o   p   [   ]
 a   s   d   f   g   h   j   k   l   ;   '   ⌫
 ⇧   z   x   c   v   b   n   m   ,   .   ⏎   space
```

- Every symbol in the sketch is a key, `|` included (builder check: my call, the pipe is too common to need
  Shift).
- Shift (L1, or the ⇧ key) gives capitals and the US layout's shifted symbols: `!@#$%^&*()+`, `{}`, `:"`, `<>`, `?`.
  Characters a US keyboard needs that are not on a key (for example `` ` ``) are reached with Shift on a neighbour or
  left out; the builder decides, and the README lists what Shift gives.
- Ctrl (R1, or the Ctl key) and Alt (the Alt key) apply to the next key typed, then release.
- Key labels change to the shifted symbols while Shift is on.

### Buttons (agreed with the owner)

| Button | Does |
|---|---|
| D-pad | move the highlight (repeats while held) |
| A | type the highlighted key |
| B | Backspace |
| X | Enter |
| Y | Space |
| L1 | Shift for the next key |
| R1 | Ctrl for the next key |
| Start | Tab |
| Left stick | arrow keys (repeat while held) |
| Select | hide or show the keyboard |
| L2 / R2 | scroll a page back / forward through the last 1000 lines (added on 2026-12-17 at the owner's request after the first board try; any key returns to the bottom; Shift+PageUp/PageDown on a USB keyboard) |
| FN+Start | quit to ES (the existing `ga36-quit` already stops `love`) |

With the keyboard hidden, A, B, X, Y, Start and the stick keep their meaning; the D-pad sends arrow keys.

### Shell

- `bash -l` as `ga36`, started with `forkpty` in `/home/ga36`, environment inherited plus `TERM`.
- Output from the pty is read without blocking each frame and fed to libvterm; bytes libvterm produces (key encodings,
  replies to queries) are written to the pty.
- When the shell exits (`exit`, Ctrl+D), the program quits back to ES. When the program is stopped (FN+Start), the
  shell gets SIGHUP from the pty closing, as on any terminal.
- The shell script the `forkpty` child runs closes every inherited file descriptor above 2 before `exec bash`, so a background process left
  by the shell cannot keep the DRM device or the input devices open after the terminal quits (builder check: my
  call).
- A USB keyboard's text and special keys (arrows, Enter, Backspace, Tab, Esc, Ctrl+letter) go through libvterm's
  keyboard functions, like the on-screen keys.

## Tests

- `tests/rootfs.sh`: the three packages; the files and modes; `Terminal.sh` passes `sh -n`; the tools system's
  fields; the sudoers line, and the whole file parsing with `cvtsudoers` (`visudo` will not run for the build container's user).
- A luajit test of the plain-Lua modules: the layout (rows, where the D-pad lands at row ends), Shift and Ctrl
  results (`c` with Ctrl is byte 3, Shift+`1` is `!`).
- A check that the FFI declarations match libvterm 0.3.3's headers (structure sizes and the field offsets the
  program reads), against the Debian package's headers (`libvterm-dev:armhf` in the build container).
- Existing `tests/rootfs.sh` checks that this changes on purpose are updated: the count of narrow sudo rules, the
  launchers every system command must use, and which system is last.
- On the board, with a fresh image: open Tools > Terminal; type `ls /roms` with the pad; `sudo nano /etc/hostname`,
  edit, save with Ctrl+O, quit with Ctrl+X; `top` fills the screen and quits with `q`; hide and show the keyboard
  while `nano` is open and it redraws; colours in `ls --color`; a USB keyboard types; `exit` and FN+Start both
  return to ES; memory use while open.

## Left to the builder

- Module split, FFI details, the exact font size within the 8x16 cell, drawing method (per cell, batched).
- Key repeat timings, highlight style, where the highlight starts.
- Characters left out of the keyboard and how Shift reaches the rest.
