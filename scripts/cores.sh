#!/usr/bin/env bash
# cores.sh [NAME...] : emulators that Alpine has no package of, as released, for slotb/games (what is changed says so). After scripts/retroarch.sh.
# Makes $CUBE_WORK/games/cores/*.so. A version is a commit, so git itself checks what it gets.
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

n64() { # Mupen64Plus-Next: GLideN64 on OpenGL ES 3, or angrylion's exact renderer on the processors; both of the N64's processors translated
    get n64 8623e490a8773fcb6c10f424cebbdb0ac44e88ea https://github.com/libretro/mupen64plus-libretro-nx.git; cd "$d"; git reset -q --hard; git clean -fdxq
    for p in "$here"/../patches/games/mupen64plus-next-*.patch; do tr -d '\r' < "$p" | git apply; done
    sed -i "s/std::end(cmd), GBI_Unknown)/std::end(cmd), \&GBI_Unknown)/" GLideN64/src/GBI.cpp # its address: the C++ library of GCC 15 takes no function here
    run n64 make -j"$(nproc)" platform=unix ARCH=aarch64 WITH_DYNAREC=aarch64 FORCE_GLES3=1 LLE=1 HAVE_PARALLEL_RSP=1 HAVE_THR_AL=1 \
        CC="$CC" CXX="$CXX" STRINGS=llvm-strings CPUFLAGS="$cpu" GL_LIB="-L$M/inst/usr/lib -lGLESv2" EGL_LIB="-lEGL"
    llvm-strip -o "$G/cores/mupen64plus_next_libretro.so" mupen64plus_next_libretro.so
}
for c in ${*:-n64}; do (cd "$G"; $c); done
for f in "$G"/cores/*.so; do ls -l "$f"; readelf -d "$f" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' | tr '\n' ' '; echo; done
