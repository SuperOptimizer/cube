#!/bin/bash
# usage: decode_dt.sh <dt.tar from /sys/firmware/devicetree/base> <dir with dtboN.dtbo> <out dir>
# Unpacks on the Linux filesystem: DT node names contain ':' and differ only by case.
set -eu
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir -p "$3" "$t/base"
tar -xf "$1" -C "$t/base"
dtc -q -s -I fs -O dts -o "$t/live.dts" "$t/base"
# scrub per-unit identifiers
sed -E 's/(androidboot\.serialno=)[^ "]+/\1REDACTED/g; s/(serial-number = ")[^"]*/\1REDACTED/' "$t/live.dts" > "$3/live-merged.dts"
for f in "$2"/*.dtbo; do dtc -q -I dtb -O dts -o "$3/$(basename "${f%.dtbo}").dts" "$f"; done
wc -l "$3"/*.dts
