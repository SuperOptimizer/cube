#!/usr/bin/env bash
# Build the RG Cube kernel, modules and boot images.
#   build.sh            everything
#   build.sh kernel     kernel and boot images only
# Output: $CUBE_WORK/out/{boot-rescue.img,boot.img,modules/}
set -euo pipefail
. "$(dirname "$0")/env.sh"
bash "$CUBE_ROOT/scripts/fetch-upstream.sh"
cd "$UPSTREAM"

# Reset tracked files, then apply the Cube delta on top of the pinned commit.
git checkout -q -- .
rm -f mainline/patches/common/01[0-9][0-9]-*.patch
for p in "$CUBE_ROOT"/patches/upstream/*.patch; do git apply "$p"; done
cp "$CUBE_ROOT"/patches/kernel/*.patch mainline/patches/common/
cat "$CUBE_ROOT/config/rgcube.config" >> mainline/config/rgslide-m0.config

out="$CUBE_WORK/out"; mkdir -p "$out"
# The kernel ignores the bootloader's command line (CMDLINE_FORCE), so the
# rescue variant needs its own Image. Rescue never touches userdata.
cp mainline/config/rgslide-m0.config "$CUBE_WORK/base.config"
sed -i 's/\(CONFIG_CMDLINE="[^"]*\)"/\1 cube.rescue=1"/' mainline/config/rgslide-m0.config
grep -q 'cube.rescue=1' mainline/config/rgslide-m0.config
bash mainline/scripts/build-kernel.sh
bash mainline/scripts/pack-boot.sh "$out/boot-rescue.img"
cp "$CUBE_WORK/base.config" mainline/config/rgslide-m0.config
bash mainline/scripts/build-kernel.sh
bash mainline/scripts/pack-boot.sh "$out/boot.img"
if [ "${1:-all}" != kernel ]; then
    bash mainline/scripts/build-modules.sh
    rm -rf "$out/modules"; cp -r out/mainline/modules "$out/modules"
fi
(cd "$out" && sha256sum boot*.img | tee SHA256SUMS)
