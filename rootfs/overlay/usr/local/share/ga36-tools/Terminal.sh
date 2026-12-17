#!/bin/sh
# Tools > Terminal, run by ES as ga36: a shell on the console, typed on the pad
# (docs/specs/2026-12-17-terminal-design.md). FN+Start (ga36-quit) or `exit` returns to ES.
db=/usr/local/share/ga36/gamecontrollerdb.txt
export SDL_VIDEODRIVER=kmsdrm SDL_GAMECONTROLLERCONFIG_FILE=$db TERM=xterm-256color
SDL_GAMECONTROLLERCONFIG=$(cat "$db")
export SDL_GAMECONTROLLERCONFIG
exec love /usr/local/share/ga36-term
