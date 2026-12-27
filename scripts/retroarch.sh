#!/usr/bin/env bash
# retroarch.sh : RetroArch for the desktop of slotb/desktop, as released and unchanged, with nothing in it but what the Cube uses:
# Wayland, OpenGL ES, Vulkan, ALSA, the pad. (Alpine's own wants Qt, FFmpeg and the whole of Mesa.) The emulators are Alpine's packages.
# After scripts/mesa.sh. Makes $CUBE_WORK/games/inst.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; . "$here/env.sh"
v=1.22.2; sum=59057d3fff3bec3bcb01143a270c3b9e74d148a2f1caa413d52f3533af94564576d2fce6f6273b5c79d11904ef670a6bf7c2c328fe3534a05d160e8a49b9daa1 # sha512, the one Alpine builds from
G="$CUBE_WORK/games"; M="$CUBE_WORK/mesa"; Y="$M/sysroot"; T="$CUBE_WORK/ramroot"; mkdir -p "$G"; cd "$G"
run() { local l="$G/$1"; shift; "$@" > "$l.log" 2>&1 || { tail -n 25 "$l.log"; echo "failed, see $l.log" >&2; exit 1; }; }
[ -s retroarch.tar.gz ] || curl -fsSL -o retroarch.tar.gz "https://github.com/libretro/RetroArch/archive/v$v.tar.gz"
echo "$sum  retroarch.tar.gz" | sha512sum -c --quiet
[ -e "$Y/usr/lib/pkgconfig/libudev.pc" ] || run apk "$T/tool/sbin/apk.static" --arch aarch64 --root "$Y" --usermode --no-scripts --no-cache \
    --keys-dir "$Y/etc/apk/keys" --repositories-file "$Y/etc/apk/repositories" add alsa-lib-dev eudev-dev libxkbcommon-dev freetype-dev
rm -rf "RetroArch-$v" pc inst; tar -xf retroarch.tar.gz
# pkg-config: Alpine's libraries, and our Mesa
mkdir pc; ln -sfn "$M/inst/usr" "$Y/mesa"; for p in egl glesv2 gbm; do sed "s#^prefix=.*#prefix=/mesa#" "$M/inst/usr/lib/pkgconfig/$p.pc" > pc/$p.pc; done
cat > pkg-config <<I
#!/bin/sh
export PKG_CONFIG_LIBDIR="$G/pc:$Y/usr/lib/pkgconfig:$Y/usr/share/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$Y" PKG_CONFIG_PATH=
exec /usr/bin/pkg-config "\$@"
I
chmod +x pkg-config
export PATH="$M/host/bin:$PATH" CC="$M/wrap/clang" CXX="$M/wrap/clang++" AR=llvm-ar STRIP=llvm-strip PKG_CONF_PATH="$G/pkg-config" \
    CFLAGS="-O2 -mcpu=cortex-a55 -I$M/inst/usr/include" CXXFLAGS="-O2 -mcpu=cortex-a55 -I$M/inst/usr/include" LDFLAGS="-L$M/inst/usr/lib"
cd "RetroArch-$v"
run configure ./configure --host=aarch64-alpine-linux-musl --prefix=/usr --sysconfdir=/etc \
    --enable-wayland --enable-egl --enable-opengles --enable-opengles3 --enable-alsa --enable-udev --enable-freetype --enable-dynamic \
    --disable-opengl --disable-opengl1 --enable-vulkan --disable-kms --disable-x11 --disable-qt --disable-sdl --disable-sdl2 --disable-ffmpeg \
    --disable-pulse --disable-pipewire --disable-jack --disable-oss --disable-vg --disable-videocore --disable-discord --disable-cheevos \
    --disable-libusb --disable-v4l2 --disable-ssl --disable-builtinmbedtls --disable-systemd --disable-caca --disable-sixel --disable-cdrom
grep -E 'HAVE_(WAYLAND|EGL|OPENGLES3?|ALSA|UDEV|FREETYPE|XKBCOMMON|OZONE|RGUI|MATERIALUI|XMB|NETWORKING|KMS|VULKAN|QT|FFMPEG|PULSE)[ =]' config.mk | tr '\n' ' '; echo
run make make -j"$(nproc)"
run install make install DESTDIR="$G/inst"
llvm-strip "$G/inst/usr/bin/retroarch"; ls -l "$G/inst/usr/bin/retroarch"
readelf -d "$G/inst/usr/bin/retroarch" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | tr '\n' ' '; echo
