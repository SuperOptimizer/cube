# Shared settings. Work happens on the Linux filesystem: the kernel tree has
# names that differ only by case, which breaks on NTFS (/mnt/c).
CUBE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CUBE_WORK="${CUBE_WORK:-$HOME/cube-work}"
UPSTREAM_URL="https://github.com/crisazas/rgslide-linux.git"
UPSTREAM_SHA="0521a94e46629e6772e5abe38fb5ec1b6ccc710a"
UPSTREAM="$CUBE_WORK/rgslide-linux"
KV="6.18.60"
# do not put who built it, and where, into the image
export KBUILD_BUILD_USER=cube KBUILD_BUILD_HOST=cube
