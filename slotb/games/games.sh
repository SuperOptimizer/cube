#!/bin/sh
# games [ARGUMENTS OF retroarch] : RetroArch. The pad is its own until it ends (or until Home is pressed).
export PATH=$PATH:/usr/local/bin
pad() { [ ! -p /run/pad-mouse ] || timeout 1 sh -c "echo $1 > /run/pad-mouse"; }
c=$HOME/.config/retroarch; [ -e "$c/retroarch.cfg" ] || { mkdir -p "$c" "$HOME/games/saves" "$HOME/games/pictures"; cp /etc/retroarch.cfg "$c/"; }
pad game; trap 'pad mouse' EXIT
retroarch "$@"
