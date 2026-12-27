#!/bin/sh
# games [ARGUMENTS OF retroarch] : RetroArch. The pad is its own until it ends (or until Home is held for a second).
export PATH=$PATH:/usr/local/bin
export PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 # Mesa wants to be asked for a driver that nobody has certified (docs/slot-b.md)
pad() { [ ! -p /run/pad-mouse ] || timeout 1 sh -c "echo $1 > /run/pad-mouse"; }
c=$HOME/.config/retroarch; [ -e "$c/retroarch.cfg" ] || { mkdir -p "$c" "$HOME/games/saves" "$HOME/games/pictures"; cp /etc/retroarch.cfg "$c/"; }
# PlayStation 2: the free BIOS, for as long as there is none of a console in this directory
b=$HOME/games/system/pcsx2/bios; f=/usr/share/openps2bios/OpenPS2BIOS.bin
if [ -e $f ]; then mkdir -p "$b"; if ls "$b" | grep -qvE '^OpenPS2BIOS|\.(nvm|mec|NVM|MEC)$'; then rm -f "$b/OpenPS2BIOS.bin"; else ln -sfn $f "$b/OpenPS2BIOS.bin"; fi; fi
# GameCube and Wii: Dolphin's own data
d=$HOME/games/system/dolphin-emu; if [ -d /usr/share/dolphin-emu/Sys ] && [ ! -d "$d/Sys" ]; then mkdir -p "$d"; ln -sfn /usr/share/dolphin-emu/Sys "$d/Sys"; fi
pad game; trap 'pad mouse' EXIT
quick ${QUICK:-771} retroarch "$@" # 771: 2.0 GHz
