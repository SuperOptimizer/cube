#!/usr/bin/env bash
# pack.sh OUT.img : the slot B image from the kernel and modules that scripts/build.sh made
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; . "$here/../scripts/env.sh"
o="$UPSTREAM/out/mainline"; s="$(mktemp -d)"; trap 'rm -rf "$s"' EXIT
mkdir -p "$s/r"/{bin,dev,proc,sys,tmp,run,config,mnt,lib/modules}
install -m 0755 "$UPSTREAM/third_party/busybox-aarch64/busybox" "$s/r/bin/busybox"
ln -s busybox "$s/r/bin/sh"
tr -d '\r' < "$here/init" > "$s/r/init"; chmod 0755 "$s/r/init"
tr -d '\r' < "$here/fan.sh" > "$s/r/bin/fan"; chmod 0755 "$s/r/bin/fan"
f="$o/src/linux-$KV/lib/fonts/font_ter16x32.c"
{ echo "static const unsigned char font[] = {"; grep -E '^\s*0x[0-9a-fA-F]{2},' "$f"; echo "};"; } > "$s/font.h"
for t in cube-menu cube-slot cube-kexec; do
    aarch64-linux-gnu-gcc -static -O2 -s -Wall -Wno-unused-result -I"$s" -I/usr/include "$here/$t.c" -o "$s/r/bin/$t"
done
[ ! -f "$CUBE_WORK/out/micros" ] || install -D -m 0644 "$CUBE_WORK/out/micros" "$s/r/boot/micros" # its Image, if there is one
[ ! -f "$CUBE_WORK/ramroot/ramroot.cpio.xz" ] || install -D -m 0644 "$CUBE_WORK/ramroot/ramroot.cpio.xz" "$s/r/boot/ramroot.cpio.xz" # ramroot.sh
[ ! -f "$CUBE_WORK/desktop/desktop.tar.xz" ] || install -D -m 0644 "$CUBE_WORK/desktop/desktop.tar.xz" "$s/r/boot/desktop.tar.xz" # desktop/build.sh
mods="font sysfillrect syscopyarea sysimgblt fb_sys_fops fb drm_kms_helper drm_client_lib drm_dma_helper drm_shmem_helper sprd-drm rgslide_joypad"
for m in $mods; do f="$(find "$CUBE_WORK/out/modules" -name "$m.ko" | head -1)"; [ -n "$f" ] || { echo "no module $m" >&2; exit 1; }; install -m 0644 "$f" "$s/r/lib/modules/"; done
echo $mods | tr ' ' '\n' > "$s/r/lib/modules/order"
(cd "$s/r" && find . -print0 | LC_ALL=C sort -z | cpio --null -o -H newc --owner 0:0 2>/dev/null) > "$s/i.cpio"
lz4 -l -9 -f -q "$s/i.cpio" "$s/i.lz4" # legacy format: LK joins it to vendor_boot's
python3 "$UPSTREAM/tools/mkbootimg.py" --header_version 4 --kernel "$o/Image.lk" --ramdisk "$s/i.lz4" \
    --cmdline "enforcing=0" --os_version 13.0.0 --os_patch_level 2023-08 -o "$1"
ls -l "$1"; [ "$(stat -c %s "$1")" -le $((64 << 20)) ] || { echo "too big for boot_b, 64 MiB" >&2; exit 1; }
