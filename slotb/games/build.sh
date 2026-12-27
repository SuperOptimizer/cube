#!/usr/bin/env bash
# build.sh : RetroArch (scripts/retroarch.sh, before this) with Alpine's emulators and our own (scripts/cores.sh), as an addition to the desktop of
# slotb/desktop. Makes $CUBE_WORK/games/games.tar and .xz. No games in it, but for two that are emulators' own (2048, Mr.Boom).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; . "$here/../../scripts/env.sh"
G="$CUBE_WORK/games"; T="$CUBE_WORK/ramroot"; D="$CUBE_WORK/desktop/root"; mkdir -p "$G/apk"; cd "$G/apk"
# 2048, Mr.Boom, NES, Game Boy, GBA (two), SNES, PlayStation, DS, Lynx, Neo Geo Pocket, WonderSwan, Virtual Boy, Atari 7800 and 2600, Pokemon mini, MSX
cores="2048 mrboom fceumm gambatte mgba gpsp beetle-bsnes beetle-psx melonds beetle-lynx beetle-ngp beetle-wswan beetle-vb prosystem stella2014 pokemini fmsx"
apk=("$T/tool/sbin/apk.static" --arch aarch64 --root "$D" --no-cache --keys-dir "$D/etc/apk/keys" --repositories-file "$D/etc/apk/repositories")
rm -rf root; mkdir root
for p in retroarch-assets libretro-core-info vulkan-loader $(printf 'libretro-%s ' $cores); do
    for i in 1 2 3 4; do ls $p-[0-9]*.apk > /dev/null 2>&1 && break; "${apk[@]}" fetch $p > fetch.log 2>&1 || true; done
    f="$(ls $p-[0-9]*.apk)" || { cat fetch.log; exit 1; }
    "${apk[@]}" extract --destination root "$f" > extract.log 2>&1 || { cat extract.log; exit 1; }
done
cd root; cp "$G"/cores/*.so usr/lib/libretro/ # Nintendo 64, PlayStation 2, GameCube and Wii
cp "$G"/cores/*.info usr/share/libretro/info/; cp "$G"/cores/lib/* usr/lib/; mkdir -p usr/share/openps2bios; cp "$G"/cores/bios/* usr/share/openps2bios/
cp -r "$G/cores/dolphin-emu" usr/share/
tar -xf "$CUBE_WORK/mesa/vk.tar" # Vulkan (scripts/mesa.sh)
a=usr/share/libretro/assets; mv $a assets; mkdir -p $a usr/share/libretro/autoconfig/udev usr/bin usr/local/bin etc
mv assets/ozone $a/; mkdir -p $a/xmb/monochrome; mv $a/ozone/png/icons $a/xmb/monochrome/png # where it looks for the large ones; these fit the panel better
rm -rf assets usr/share/{doc,licenses,man} $a/ozone/README.md
cd usr/share/libretro/info; mkdir ../keep; for f in /dev/null "$G"/apk/root/usr/lib/libretro/*.so; do n="$(basename "$f" .so).info"; [ ! -f "$n" ] || mv "$n" ../keep/; done; cd ..; rm -rf info; mv keep info; cd "$G/apk/root"
cp "$G/inst/usr/bin/retroarch" usr/bin/
tr -d '\r' < "$here/retrogame_joypad.cfg" > usr/share/libretro/autoconfig/udev/retrogame_joypad.cfg
tr -d '\r' < "$here/retroarch.cfg" > etc/retroarch.cfg
tr -d '\r' < "$here/games.sh" > usr/local/bin/games; chmod 0755 usr/local/bin/games
aarch64-linux-gnu-gcc -static -O2 -s -Wall "$here/quick.c" -o usr/local/bin/quick
ls usr/lib/libretro | tr '\n' ' '; ls usr/share/libretro/info | wc -l
for f in usr/bin/retroarch usr/lib/libretro/*.so usr/lib/*.so.*; do readelf -d "$f" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'; done | sort -u | while read -r l; do
    [ -e "$D/usr/lib/$l" ] || [ -e "$D/lib/$l" ] || [ -e "usr/lib/$l" ] || { echo "the desktop has no $l" >&2; exit 1; }; done
tar --owner 0 --group 0 -cf "$G/games.tar" usr etc
xz --check=crc32 --arm64 --lzma2=preset=9e,dict=64MiB -k -f "$G/games.tar"; ls -l "$G/games.tar" "$G/games.tar.xz"
