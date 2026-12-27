#!/usr/bin/env bash
# cores.sh [NAME...] : emulators that Alpine has no package of, as released, for slotb/games (what is changed says so). After scripts/retroarch.sh.
# Makes $CUBE_WORK/games/cores/*. A version is a commit, so git itself checks what it gets.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; . "$here/env.sh"
G="$CUBE_WORK/games"; M="$CUBE_WORK/mesa"; mkdir -p "$G/cores" "$G/src"
run() { local l="$G/$1"; shift; "$@" > "$l.log" 2>&1 || { grep -m 12 -E 'error|undefined' "$l.log" || tail -n 20 "$l.log"; echo "failed, see $l.log" >&2; exit 1; }; }
get() { # NAME COMMIT URL
    d="$G/src/$1"; [ "$(git -C "$d" rev-parse HEAD 2>/dev/null)" = "$2" ] && return
    rm -rf "$d"; git init -q "$d"; git -C "$d" fetch -q --depth 1 "$3" "$2"; git -C "$d" -c advice.detachedHead=false checkout -q FETCH_HEAD
}
export CC="$M/wrap/clang" CXX="$M/wrap/clang++" AR=llvm-ar
cpu="-mcpu=cortex-a55 -mtune=cortex-a76 -I$M/inst/usr/include -Wno-everything" # what both kinds of core here understand

n64() { # Mupen64Plus-Next: GLideN64 on OpenGL ES 3, or an exact renderer: angrylion's on the processors, ParaLLEl-RDP on Vulkan; both of the N64's processors translated
    get n64 8623e490a8773fcb6c10f424cebbdb0ac44e88ea https://github.com/libretro/mupen64plus-libretro-nx.git; cd "$d"; git reset -q --hard; git clean -fdxq
    for p in "$here"/../patches/games/mupen64plus-next-*.patch; do tr -d '\r' < "$p" | git apply; done
    sed -i "s/std::end(cmd), GBI_Unknown)/std::end(cmd), \&GBI_Unknown)/" GLideN64/src/GBI.cpp # its address: the C++ library of GCC 15 takes no function here
    sed -i "1i #include <stdint.h>" mupen64plus-video-paraLLEl/parallel-rdp/util/aligned_alloc.cpp # as above
    run n64 make -j"$(nproc)" platform=unix ARCH=aarch64 WITH_DYNAREC=aarch64 FORCE_GLES3=1 LLE=1 HAVE_PARALLEL_RSP=1 HAVE_PARALLEL_RDP=1 HAVE_THR_AL=1 \
        CC="$CC" CXX="$CXX" STRINGS=llvm-strings CPUFLAGS="$cpu" GL_LIB="-L$M/inst/usr/lib -lGLESv2" EGL_LIB="-lEGL"
    llvm-strip -o "$G/cores/mupen64plus_next_libretro.so" mupen64plus_next_libretro.so
}
ps2() { # ARMSX2: PCSX2 with translators for ARM64, on Vulkan or OpenGL ES 3.1. And a free BIOS, to be of use without a console's.
    get ps2 af32b49a9bf2712fdc6c440a1a4bb9fa800b34fd https://github.com/ARMSX2/ARMSX2.git; cd "$d"; git reset -q --hard
    local p; for p in "$here"/../patches/games/armsx2-*.patch; do tr -d '\r' < "$p" | git apply; done
    # libraries of its own to build with, so that the other builds find what they found before
    local T="$CUBE_WORK/ramroot" Y="$G/ps2root" W="$G/ps2wrap"; mkdir -p "$W"
    local k="musl-dev gcc g++ linux-headers zlib-dev libpng-dev libjpeg-turbo-dev zstd-dev lz4-dev libwebp-dev sdl3-dev freetype-dev harfbuzz-dev
        curl-dev libpcap-dev fontconfig-dev dbus-dev eudev-dev alsa-lib-dev shaderc-dev"
    if [ "$(cat "$Y/.packages" 2>/dev/null)" != "$k" ]; then # (written when all of them are there)
        mkdir -p "$Y/etc/apk/keys"; cp "$T"/root/etc/apk/keys/* "$Y/etc/apk/keys/"; cp "$T/root/etc/apk/repositories" "$Y/etc/apk/"
        run ps2apk "$T/tool/sbin/apk.static" --arch aarch64 --root "$Y" --initdb --usermode --no-scripts --no-cache --keys-dir "$Y/etc/apk/keys" \
            --repositories-file "$Y/etc/apk/repositories" add $k
        echo "$k" > "$Y/.packages"
    fi
    for p in clang clang++; do sed "s#--sysroot=[^ ]*#--sysroot=$Y#" "$M/wrap/$p" > "$W/$p"; chmod +x "$W/$p"; done
    printf '#!/bin/sh\nexport PKG_CONFIG_LIBDIR="%s/usr/lib/pkgconfig:%s/usr/share/pkgconfig" PKG_CONFIG_SYSROOT_DIR="%s" PKG_CONFIG_PATH=\nexec /usr/bin/pkg-config "$@"\n' "$Y" "$Y" "$Y" > "$W/pkg-config"; chmod +x "$W/pkg-config"
    { printf 'set(CMAKE_SYSTEM_NAME Linux)\nset(CMAKE_SYSTEM_PROCESSOR aarch64)\nset(CMAKE_C_COMPILER %s/clang)\nset(CMAKE_CXX_COMPILER %s/clang++)\nset(PKG_CONFIG_EXECUTABLE %s/pkg-config)\n' "$W" "$W" "$W"
      for p in ar ranlib nm; do echo "set(CMAKE_${p^^} $(command -v llvm-$p))"; done; echo "set(CMAKE_FIND_ROOT_PATH $Y $G/ps2deps)"; echo "set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)"
      for p in LIBRARY INCLUDE PACKAGE; do echo "set(CMAKE_FIND_ROOT_PATH_MODE_$p ONLY)"; done; } > "$W/cube.cmake"
    # two small libraries that Alpine does not have, in the versions ARMSX2 wants
    local c="-G Ninja -DCMAKE_TOOLCHAIN_FILE=$W/cube.cmake -DCMAKE_BUILD_TYPE=Release"; rm -rf "$G/ps2deps"
    lib() { local n=$1 v=$2 s=$3; shift 3; cd "$G/src"; [ -s $n-$v.tar.gz ] || curl -fsSLo $n-$v.tar.gz "https://github.com/sammycage/$n/archive/v$v/$n-$v.tar.gz"
        echo "$s  $n-$v.tar.gz" | sha256sum -c --quiet; rm -rf $n-$v; tar -xf $n-$v.tar.gz; cd $n-$v
        run $n cmake -B build $c -DCMAKE_INSTALL_PREFIX="$G/ps2deps" -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_SHARED_LIBS=OFF "$@"; run $n ninja -C build install; }
    lib plutovg 1.3.2 7bd4e79ce18b1d47517e7e91fbb7cf19d4f01942804a519bc7c0bf32b6325dd5 -DPLUTOVG_BUILD_EXAMPLES=OFF
    lib plutosvg 0.0.7 78561b571ac224030cdc450ca2986b4de915c2ba7616004a6d71a379bffd15f3 -DPLUTOSVG_ENABLE_FREETYPE=ON -DPLUTOSVG_BUILD_EXAMPLES=OFF
    # (it fetches PCSX2's collection of game patches, always the newest)
    cd "$G/src/ps2"; rm -rf build
    run ps2 cmake -B build $c -DENABLE_LIBRETRO=ON -DUSE_VULKAN=ON -DUSE_GLES=ON -DENABLE_QT_UI=OFF -DENABLE_TESTS=OFF -DENABLE_RECOMPILER_TEST_HOOKS=OFF \
        -DENABLE_SETCAP=OFF -DUSE_BACKTRACE=OFF -DX11_API=OFF -DWAYLAND_API=OFF -DDISABLE_ADVANCE_SIMD=TRUE -DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON
    run ps2 ninja -C build pcsx2-libretro
    llvm-strip -o "$G/cores/armsx2_libretro.so" build/bin/armsx2_libretro.so
    grep -vE '^(notes|description|firmware1_|# )' armsx2_libretro.info | sed 's/^required_hw_api.*/required_hw_api = "Vulkan >= 1.1 | OpenGL ES >= 3.1"/; s/^firmware_count.*/firmware_count = 1/' > "$G/cores/armsx2_libretro.info"
    # what the desktop does not have; from shaderc on what turns its shaders into Vulkan's
    mkdir -p "$G/cores/lib"; for p in libSDL3.so.0 liblz4.so.1 libpcap.so.1 libshaderc_shared.so.1 libglslang.so.16 libSPIRV-Tools.so libSPIRV-Tools-opt.so; do cp -L "$Y/usr/lib/$p" "$G/cores/lib/"; done
    get ps2bios 828f71ecfa7943d630469b25d914393ccb4a63a0 https://github.com/TamaribaEmu/OpenPS2BIOS.git; cd "$d"; git reset -q --hard; git clean -fdxq
    run ps2bios make CC="$(command -v clang-23 || echo clang) -Wno-unknown-warning-option -Wno-error=unsequenced-volatile"
    mkdir -p "$G/cores/bios"; cp build/OpenPS2BIOS.bin LICENSE "$G/cores/bios/"
}
gc() { # Dolphin: GameCube and Wii, with its translator for ARM64, on Vulkan or OpenGL ES 3.1. No BIOS needed. "gc" is also the name of its directory.
    get gc 28d9a231d98ebafd5f75bb5c5842bc2ac1796f55 https://github.com/libretro/dolphin.git; cd "$d"; git reset -q --hard; git clean -fdq Source
    local p; for p in $(git config -f .gitmodules --get-regexp '\.path$' | cut -d' ' -f2 | grep -vE 'Externals/(Qt|FFmpeg-bin|libadrenotools|wil|gtest)$'); do
        [ -e "$p/.git" ] || run gcsub git submodule update --init --depth 1 -- "$p"; done
    for p in "$here"/../patches/games/dolphin-*.patch; do tr -d '\r' < "$p" | git apply; done
    sed -i 's/HAVE_ARCH_ARMV8 .*)/HAVE_ARCH_ARMV8 -mcpu=cortex-a55)/' CMakeLists.txt # its counters between threads: one instruction each instead of a call
    { printf 'set(CMAKE_SYSTEM_NAME Linux)\nset(CMAKE_SYSTEM_PROCESSOR aarch64)\nset(CMAKE_C_COMPILER %s/wrap/clang)\nset(CMAKE_CXX_COMPILER %s/wrap/clang++)\nset(PKG_CONFIG_EXECUTABLE %s/pkg-config)\n' "$M" "$M" "$G"
      for p in ar ranlib nm; do echo "set(CMAKE_${p^^} $(command -v llvm-$p))"; done; echo "set(CMAKE_FIND_ROOT_PATH $M/sysroot $M/inst)"; echo "set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)"
      for p in LIBRARY INCLUDE PACKAGE; do echo "set(CMAKE_FIND_ROOT_PATH_MODE_$p ONLY)"; done; } > "$G/gc.cmake"
    local f="-I$M/inst/usr/include -mtune=cortex-a76 -Wno-everything -DSKIP_KDSCHEDULER_TIMER_THREAD"; rm -rf build # (that: not calling the Wii's dead online service by itself)
    run gc cmake -B build -G Ninja -DCMAKE_TOOLCHAIN_FILE="$G/gc.cmake" -DCMAKE_BUILD_TYPE=Release -DLIBRETRO=ON -DUSE_SYSTEM_LIBS=OFF -DENABLE_VULKAN=ON \
        -DENABLE_X11=OFF -DUSE_MGBA=OFF -DENABLE_LTO=ON -DCMAKE_C_FLAGS="$f" -DCMAKE_CXX_FLAGS="$f"
    run gc ninja -C build dolphin_libretro
    llvm-strip -o "$G/cores/dolphin_libretro.so" build/dolphin_libretro.so
    # its own data: settings per game, fonts, and so on
    rm -rf "$G/cores/dolphin-emu"; mkdir -p "$G/cores/dolphin-emu"; tar -cf - -C Data --exclude='Sys/Themes' --exclude='Sys/wiitdb-[a-df-z]*' Sys | tar -xf - -C "$G/cores/dolphin-emu"; cp COPYING "$G/cores/dolphin-emu/"
}
for c in ${*:-n64 ps2 gc}; do (cd "$G"; $c); done
for f in "$G"/cores/*.so; do ls -l "$f"; readelf -d "$f" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | tr '\n' ' '; echo; done
