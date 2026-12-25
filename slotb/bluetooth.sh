#!/bin/sh
# bluetooth : start the chip's Bluetooth half; then use bluetoothctl. After rgslide-linux's rgslide-mainline-bt.
say() { echo "bluetooth: $*"; }
P=/usr/local/sbin; F=/lib/firmware
if [ ! -e /sys/class/bluetooth/hci0 ]; then
    $P/wifi -s || exit 1 # the same chip: its firmware, and its start
    grep -q '^sprdbt_tty ' /proc/modules || insmod /lib/modules/cube/sprdbt_tty.ko || exit 1
    i=0; while [ ! -e /dev/ttyBT0 ] && [ $i -lt 20 ]; do sleep 1; i=$((i + 1)); done
    [ -e /dev/ttyBT0 ] || { say "no /dev/ttyBT0"; exit 1; }
    for r in /sys/class/rfkill/rfkill*; do [ "$(cat $r/type 2>/dev/null)" != bluetooth ] || echo 1 > $r/state; done
    # an address of our own: the Wi-Fi's, marked as one that nobody was given
    a=$(cat /sys/class/net/wlan0/address); a=$(printf '%02x' $((0x${a%%:*} | 2))):${a#*:}
    timeout 30 $P/bt-init -d /dev/ttyBT0 -p $F/bt_configure_pskey.ini -r $F/bt_configure_rf.ini -a "$a" || { say "the chip did not take its settings"; exit 1; }
    setsid btattach -B /dev/ttyBT0 -P h4 > /run/btattach.log 2>&1 < /dev/null &
    i=0; while [ ! -e /sys/class/bluetooth/hci0 ] && [ $i -lt 20 ]; do sleep 1; i=$((i + 1)); done
    [ -e /sys/class/bluetooth/hci0 ] || { say "it did not start"; cat /run/btattach.log; exit 1; }
fi
for r in /sys/class/bluetooth/hci0/rfkill*/state; do echo 1 > $r; done # it comes switched off
rc-service -q dbus start 2>/dev/null
pidof bluetoothd > /dev/null || { rc-service -q bluetooth zap; rc-service -q bluetooth start; } 2>/dev/null
i=0; while [ $i -lt 10 ] && ! timeout 3 bluetoothctl show 2>/dev/null | grep -q ^Controller; do sleep 1; i=$((i + 1)); done
timeout 10 bluetoothctl power on > /dev/null && say "on. To pair: bluetoothctl, then \"scan on\", \"pair ADDRESS\", \"trust ADDRESS\", \"connect ADDRESS\""
