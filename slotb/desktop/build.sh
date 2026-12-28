#!/usr/bin/env bash
# build.sh : the desktop, as an addition to the Alpine of slotb/ramroot.sh (run that one, and scripts/mesa.sh, before).
# Makes $CUBE_WORK/desktop/desktop.tar (and .xz) : everything that is not in the small Alpine; unpack it over / and run "desktop".
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; . "$here/../../scripts/env.sh"
T="$CUBE_WORK/ramroot"; D="$CUBE_WORK/desktop"; W="$CUBE_WORK/mesa"; mkdir -p "$D"; cd "$D"
apk=("$T/tool/sbin/apk.static" --arch aarch64 --root "$D/root" --usermode --no-scripts --no-cache --keys-dir "$D/root/etc/apk/keys" --repositories-file "$D/root/etc/apk/repositories")
chmod -R u+rwX root 2>/dev/null || true; rm -rf root; cp -a "$T/root" root
# Alpine's Mesa and Xwayland would bring LLVM, 170 MB: a package that says our Mesa is there instead, and no X11
"$T/tool/sbin/apk.static" mkpkg --info name:cube-mesa --info version:26.3.2-r0 --info arch:aarch64 --info "description:Mesa with Panfrost only (scripts/mesa.sh)" \
    --info "provides:mesa=26.3.2-r0 mesa-egl=26.3.2-r0 mesa-gbm=26.3.2-r0 mesa-gles=26.3.2-r0 xwayland=99 so:libEGL.so.1=1.0.0 so:libgbm.so.1=1.0.0 so:libGLESv2.so.2=2.0.0" \
    --files "$W/inst-none" --output cube-mesa.apk
for i in 1 2 3 4; do
    "${apk[@]}" add --allow-untrusted ./cube-mesa.apk labwc foot waybar pcmanfm netsurf mousepad wvkbd swaybg grim wtype wlr-randr seatd eudev dbus \
        font-dejavu adwaita-icon-theme shared-mime-info > apk.log 2>&1 && break
    [ $i -lt 4 ] || { tail -n 12 apk.log; exit 1; }
done
tail -n 1 apk.log
r=root; chmod -R u+rwX $r
# what the packages' scripts would have done
line() { grep -q "^${2%%:*}:" "$r/etc/$1" || echo "$2" >> "$r/etc/$1"; }
line group seat:x:102:cube; line group cube:x:1000:; line passwd "cube:x:1000:1000:cube:/home/cube:/bin/sh"
for g in video input audio netdev; do sed -i -E "/^$g:/{/[:,]cube(,|\$)/!{s/:\$/:cube/;t;s/\$/,cube/}}" $r/etc/group; done
command -v glib-compile-schemas > /dev/null && glib-compile-schemas $r/usr/share/glib-2.0/schemas 2>/dev/null || true
command -v update-mime-database > /dev/null && update-mime-database $r/usr/share/mime > /dev/null 2>&1 || true
rm -rf $r/usr/share/{man,doc,gtk-doc,locale,help}
install -d $r/usr/local/sbin $r/usr/local/bin $r/etc/desktop $r/usr/share/themes
for f in desktop.sh:sbin/desktop desktop-keys:bin/desktop-keys labwc-menu:bin/labwc-menu power:bin/power; do tr -d '\r' < "$here/${f%%:*}" > "$r/usr/local/${f#*:}"; chmod 0755 "$r/usr/local/${f#*:}"; done
for d in labwc waybar foot; do cp -r "$here/$d" $r/etc/desktop/; done
aarch64-linux-gnu-gcc -static -O2 -s -Wall -Wno-unused-result "$here/pad-mouse.c" -o $r/usr/local/sbin/pad-mouse -lm
python3 "$here/trim.py" "$T/root" $r
# only what the small Alpine has not
python3 - "$T/root" $r desktop.tar <<'P'
import filecmp, os, sys, tarfile
a, b, out = sys.argv[1:]
def same(x, y):
    if os.path.islink(x) or os.path.islink(y): return os.path.islink(x) and os.path.islink(y) and os.readlink(x) == os.readlink(y)
    return os.path.isfile(x) and os.path.isfile(y) and filecmp.cmp(x, y, False)
def root(t): t.uid = t.gid = 0; t.uname = t.gname = "root"; return t
with tarfile.open(out, "w") as t:
    for d, ds, fs in os.walk(b):
        ds.sort()
        for n in sorted(fs + [x for x in ds if os.path.islink(os.path.join(d, x))]):
            p = os.path.join(d, n); q = os.path.relpath(p, b)
            if not os.access(p, os.R_OK) and not os.path.islink(p): continue
            if not same(os.path.join(a, q), p): t.add(p, q, recursive=False, filter=root)
P
# the filter for this processor's programs saves a tenth; busybox cannot undo it, Alpine's xz can
xz --check=crc32 --arm64 --lzma2=preset=9e,dict=64MiB -k -f desktop.tar; ls -l desktop.tar desktop.tar.xz
