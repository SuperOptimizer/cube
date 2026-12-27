#!/usr/bin/env bash
# [KEEP=1] ramroot.sh OUT_DIR : a small Alpine Linux for AArch64 that runs from memory. Needs no root: apk unpacks for another machine.
# KEEP=1 takes the packages that are there already.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$1"; out="$(cd "$1" && pwd)"; mirror=https://dl-cdn.alpinelinux.org/alpine; rel=latest-stable
mkdir -p "$out/tool"; cd "$out"
if [ -z "${KEEP:-}" ]; then
curl -fsSL -o tool/index.tgz "$mirror/$rel/main/x86_64/APKINDEX.tar.gz"; tar -xzf tool/index.tgz -C tool APKINDEX 2>/dev/null
ver() { awk -v p="$1" '/^P:/{n=substr($0,3)} /^V:/&&n==p{v=substr($0,3)} END{print v}' tool/APKINDEX; }
for p in apk-tools-static alpine-keys; do
    v=$(ver $p); curl -fsSL -o tool/p.apk "$mirror/$rel/main/x86_64/$p-$v.apk"; tar -xzf tool/p.apk -C tool 2>/dev/null
done
apk=$(ls tool/sbin/apk.static)
rm -rf root; mkdir -p root/etc/apk/keys
cp tool/usr/share/apk/keys/aarch64/* root/etc/apk/keys/ 2>/dev/null || cp tool/etc/apk/keys/* root/etc/apk/keys/
printf '%s\n' "$mirror/$rel/main" "$mirror/$rel/community" > root/etc/apk/repositories
"$apk" --arch aarch64 --root root --initdb --usermode --no-scripts --no-cache --keys-dir "$PWD/root/etc/apk/keys" \
    --repositories-file "$PWD/root/etc/apk/repositories" add alpine-base 2>&1 | tail -3 || true
fi
# scripts that could not run here are remembered as errors; what they do is done below
sed -i '/^f:s$/d' root/lib/apk/db/installed
# a download that broke off leaves its package out; the next time round gets it, or stops here
for i in 1 2 3 4; do
    tool/sbin/apk.static --arch aarch64 --root root --no-cache --keys-dir "$PWD/root/etc/apk/keys" --repositories-file "$PWD/root/etc/apk/repositories" \
        add --no-scripts alpine-base bash e2fsprogs dosfstools f2fs-tools util-linux evtest htop nano less file \
        dropbear wpa_supplicant iw alsa-utils curl bluez bluez-deprecated libdrm libstdc++ zlib xz wayland-libs-client wayland-libs-server 2>&1 | tail -3 && break
    [ $i -lt 4 ]
done
grep -q ^messagebus: root/etc/passwd || { echo 'messagebus:x:100:101:messagebus:/dev/null:/sbin/nologin' >> root/etc/passwd; echo 'messagebus:x:101:' >> root/etc/group; }

# What the packages' own scripts would have done; those need the other machine.
r="$PWD/root"
while read -r p; do p="/${p#/}"; [ -e "$r$p" ] || [ -L "$r$p" ] || { mkdir -p "$r${p%/*}"; ln -s /bin/busybox "$r$p"; }; done < <(cat "$r"/etc/busybox-paths.d/*)
level() { l=$1; shift; mkdir -p "$r/etc/runlevels/$l"; for s; do [ ! -e "$r/etc/init.d/$s" ] || ln -sf "/etc/init.d/$s" "$r/etc/runlevels/$l/$s"; done; }
level sysinit devfs dmesg mdev
level boot bootmisc hostname sysctl loopback
level shutdown killprocs mount-ro
echo cube > "$r/etc/hostname"
: > "$r/etc/fstab"
cat > "$r/etc/inittab" <<'I'
::sysinit:/sbin/openrc sysinit
::sysinit:/sbin/openrc boot
::wait:/sbin/openrc default
# the panel, and the USB cable; no password: whoever has either has the device
tty1::respawn:/bin/login -f root
ttyGS0::respawn:/usr/local/sbin/usb-shell
::respawn:/usr/local/sbin/power-key
::respawn:/usr/local/sbin/fan run
::once:/usr/local/sbin/usb-net
::once:/usr/local/sbin/gl-driver
::once:/usr/local/sbin/desktop auto
::once:/usr/local/sbin/wifi -a
::ctrlaltdel:/sbin/reboot
::shutdown:/sbin/openrc shutdown
I
mkdir -p "$r/usr/local/sbin"
cat > "$r/usr/local/sbin/usb-shell" <<'I'
#!/bin/sh
stty sane 2>/dev/null
exec /bin/login -f root
I
cat > "$r/usr/local/sbin/power-key" <<'I'
#!/bin/sh
# the power key restarts, back to the boot menu
for e in /sys/class/input/event*; do
    [ "$(cat $e/device/name)" = gpio-keys ] || continue
    while k=$(dd if=/dev/input/${e##*/} bs=24 count=1 2>/dev/null | hexdump -v -e '12/2 "%04x "') && [ -n "$k" ]; do
        case "$k" in *"0001 0074 0001 0000"*) exec reboot;; esac
    done
done
sleep 60
I
cat > "$r/usr/local/sbin/gl-driver" <<'I'
#!/bin/sh
for m in gpu-sched panfrost; do [ ! -e /lib/modules/cube/$m.ko ] || insmod /lib/modules/cube/$m.ko; done
I
cat > "$r/usr/local/sbin/desktop" <<'I'
#!/bin/sh
# desktop : unpacks the desktop that came with the image (slotb/desktop) and starts it; its own script takes the place of this one.
# "auto", from inittab: only if the boot menu's "Linux desktop" was chosen.
f=/usr/local/share/desktop.tar.xz
[ "$1" != auto ] || [ -e /etc/desktop-now ] || exit 0
[ -e $f ] || { echo "desktop: it is not in this image"; exit 1; }
# (not busybox's xz: it does not know the filter)
/usr/bin/xz -dc $f | tar -xf - -C / && rm $f && exec /usr/local/sbin/desktop
echo "desktop: could not be unpacked"; exit 1
I
z="$(readlink -f /etc/localtime 2>/dev/null || true)" # the time of day is that of the PC this is made on
case "$z" in /usr/share/zoneinfo/*) install -D -m 0644 "$z" "$r$z"; ln -sf "$z" "$r/etc/localtime";; esac
[ ! -f "$out/../mesa/gl.tar" ] || tar -xf "$out/../mesa/gl.tar" --no-same-owner -C "$r" # scripts/mesa.sh
tr -d '\r' < "$here/usb-net.sh" > "$r/usr/local/sbin/usb-net"
for t in wifi sound bluetooth fan; do tr -d '\r' < "$here/$t.sh" > "$r/usr/local/sbin/$t"; done
tr -d '\r' < "$here/install.sh" > "$r/usr/local/sbin/cube-install"
f="$(ls "$out"/../rgslide-linux/third_party/mu300-linux/tools/bt-init/mu300-bt-init.c 2>/dev/null || true)" # writes the chip's Bluetooth settings
[ -z "$f" ] || aarch64-linux-gnu-gcc -static -O2 -s "$f" -o "$r/usr/local/sbin/bt-init"
cat > "$r/etc/asound.conf" <<'I'
# the sound hardware stalls with large periods
pcm.!default { type plug; slave.pcm "mix" }
pcm.mix { type dmix; ipc_key 1024; slave { pcm "hw:0,1"; format S16_LE; rate 48000; channels 2; period_size 1024; periods 4 } }
ctl.!default { type hw; card 0 }
I
aarch64-linux-gnu-gcc -static -O2 -s -Wall "$here/cube-lp.c" -o "$r/usr/local/sbin/cube-lp"
mkdir -p "$r/lib/modules/cube" # from scripts/build.sh, if it has run
find "$out/../out/modules" -name "*.ko" -exec cp {} "$r/lib/modules/cube/" \; 2>/dev/null || true
chmod 0755 "$r"/usr/local/sbin/*
cat > "$r/etc/motd" <<'I'

Alpine Linux on the RG Cube, running from memory: everything here is gone at the
next restart. The power key, or "reboot", goes back to the boot menu.
"wifi" joins a network; "bluetooth", "sound", "fan" do what they say. "glcube" is OpenGL.
Internal storage is /dev/sd*; nothing here mounts it. "cube-install" puts this system there, in
place of Android's apps and data.

I
grep PRETTY root/etc/os-release; du -sm root | cut -f1
chmod -R u+r root # some may only be run, and could not be packed
(cd root && find . -print0 | LC_ALL=C sort -z | cpio --null -o -H newc --owner 0:0 2>/dev/null) | xz -T0 -6e --check=crc32 > "$out/ramroot.cpio.xz"
ls -l "$out/ramroot.cpio.xz"
