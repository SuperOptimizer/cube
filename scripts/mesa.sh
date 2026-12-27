#!/usr/bin/env bash
# mesa.sh : OpenGL ES and Vulkan for the Alpine of slotb/ramroot.sh: Mesa as released, with nothing in it but the drivers for
# Mali (3 MB packed; Alpine's own needs LLVM and 50), and patches/mesa, which make the first faster and the second possible.
# Run slotb/ramroot.sh once before this one, for its apk, and once after it. Makes $CUBE_WORK/mesa/gl.tar, and vk.tar for
# slotb/games. On Ubuntu 26.04 it wants:
#   clang lld llvm meson ninja-build glslang-tools python3-mako python3-yaml bison flex pkg-config libexpat1-dev
#   llvm-21-dev libclang-21-dev libclc-21-dev libllvmspirvlib-21-dev spirv-tools-dev
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; . "$here/env.sh"
v=26.3.2; sum=a517285df253e605b5f5cb3ed600c2b2d44540e32ce46aa118d244bec89b103d # its signature was checked once
W="$CUBE_WORK/mesa"; M="$W/mesa-$v"; Y="$W/sysroot"; T="$CUBE_WORK/ramroot"; mkdir -p "$W"; cd "$W"
[ -s mesa.tar.xz ] || curl -fsSL -o mesa.tar.xz "https://archive.mesa3d.org/mesa-$v.tar.xz"
echo "$sum  mesa.tar.xz" | sha256sum -c --quiet
# the source, with our patches; anew when they are not the ones it has
p="$(cat "$here"/../patches/mesa/mesa-*.patch | tr -d '\r' | sha256sum)"
if [ "$(cat "$M/.patches" 2>/dev/null)" != "$p" ]; then
    rm -rf "$M"; tar -xf mesa.tar.xz; for f in "$here"/../patches/mesa/mesa-*.patch; do tr -d '\r' < "$f" | patch -s -p1 -d "$M"; done; echo "$p" > "$M/.patches"
fi
run() { local l=$1; shift; "$@" > "$l.log" 2>&1 || { tail -n 15 "$l.log"; echo "failed, see $W/$l.log" >&2; exit 1; }; }
none="-Dbuildtype=release -Dglx=disabled -Dgles1=disabled -Dvideo-codecs="
# what compiles the driver's own shaders, for this machine
if [ ! -x host/bin/panfrost_compile ]; then
    printf "[binaries]\nllvm-config = '/usr/bin/llvm-config-21'\n" > native.ini; rm -rf bh
    run bh meson setup bh "$M" --native-file native.ini --prefix "$W/host" $none -Dvulkan-drivers= -Dplatforms= -Dgallium-drivers= -Degl=disabled -Dgbm=disabled \
        -Dopengl=false -Dgles2=disabled -Dllvm=enabled -Dmesa-clc=enabled -Dinstall-mesa-clc=true -Dprecomp-compiler=enabled \
        -Dinstall-precomp-compiler=true -Dtools=panfrost
    run bhn ninja -C bh install
fi
# this one has to be as new as Alpine's library
wv=1.26.0; wsum=64176eaa46e4969903e286f8e5ef8331affc17fdf03ac9b58381d2b23162b7a3
if [ ! -x host/bin/wayland-scanner ]; then
    [ -s wayland.tar.xz ] || curl -fsSL -o wayland.tar.xz "https://gitlab.freedesktop.org/wayland/wayland/-/releases/$wv/downloads/wayland-$wv.tar.xz"
    echo "$wsum  wayland.tar.xz" | sha256sum -c --quiet; tar -xf wayland.tar.xz; rm -rf bw
    run bw meson setup bw "wayland-$wv" --prefix "$W/host" --libdir lib -Dlibraries=false -Dtests=false -Ddocumentation=false -Ddtd_validation=false
    run bwn ninja -C bw install
fi
# Alpine's headers and libraries, for the Cube
if [ ! -e "$Y/usr/lib/pkgconfig/wayland-client.pc" ]; then
    mkdir -p "$Y/etc/apk/keys"; cp "$T"/root/etc/apk/keys/* "$Y/etc/apk/keys/"; cp "$T/root/etc/apk/repositories" "$Y/etc/apk/"
    run apk "$T/tool/sbin/apk.static" --arch aarch64 --root "$Y" --initdb --usermode --no-scripts --no-cache --keys-dir "$Y/etc/apk/keys" \
        --repositories-file "$Y/etc/apk/repositories" add musl-dev gcc g++ libdrm-dev zlib-dev linux-headers wayland-dev wayland-protocols
fi
mkdir -p wrap; for t in clang clang++; do
    printf '#!/bin/sh\nexec /usr/bin/%s --target=aarch64-alpine-linux-musl --sysroot=%s -fuse-ld=lld -Qunused-arguments "$@"\n' $t "$Y" > wrap/$t; chmod +x wrap/$t
done
cat > cross.ini <<I
[binaries]
c = '$W/wrap/clang'
cpp = '$W/wrap/clang++'
ar = 'llvm-ar'
strip = 'llvm-strip'
pkg-config = 'pkg-config'
[properties]
sys_root = '$Y'
pkg_config_libdir = '$Y/usr/lib/pkgconfig:$Y/usr/share/pkgconfig'
needs_exe_wrapper = true
[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
I
export PATH="$W/host/bin:$PATH" PKG_CONFIG_PATH="$W/host/lib/pkgconfig"; rm -rf bc inst
run bc meson setup bc "$M" --cross-file cross.ini --prefix /usr --libdir lib $none -Dvulkan-drivers=panfrost -Dplatforms=wayland -Db_ndebug=true -Dgallium-drivers=panfrost -Degl=enabled \
    -Dgbm=enabled -Dopengl=true -Dgles2=enabled -Dglvnd=disabled -Dllvm=disabled -Dmesa-clc=system -Dprecomp-compiler=system \
    -Dxmlconfig=disabled -Dzstd=disabled -Dlibunwind=disabled -Dvalgrind=disabled -Dlmsensors=disabled
run bcn ninja -C bc
DESTDIR="$W/inst" run bci meson install -C bc --strip
cd inst; mkdir -p usr/local/bin
"$W/wrap/clang" -O2 -Wall -s -I"$Y/usr/include/libdrm" -Iusr/include "$here/../slotb/glcube.c" -Lusr/lib -lEGL -lGLESv2 -lgbm -ldrm -lm -o usr/local/bin/glcube
tar --owner 0 --group 0 -cf ../gl.tar $(find usr/lib -maxdepth 1 -name 'lib*.so.*' ! -name 'libexpat*') usr/lib/libgallium-$v.so usr/lib/gbm usr/local/bin/glcube
tar --owner 0 --group 0 -cf ../vk.tar usr/lib/libvulkan_panfrost.so usr/share/vulkan/icd.d
ls -l ../gl.tar ../vk.tar
