#!/bin/sh
# wifi : join a network. The chip's firmware is the maker's and not ours to pass on: it is read from the Android on
# this device, read-only. Name and password stay in memory.
want=$1
say() { echo "wifi: $*"; }
part() { for d in /sys/class/block/sd*; do grep -qx "PARTNAME=$1" $d/uevent 2>/dev/null && echo /dev/${d##*/} && return; done; }
if [ ! -e /sys/class/net/wlan0 ]; then
    if [ ! -f /lib/firmware/wcnmodem.bin ]; then
        s=$(part super); [ -n "$s" ] || { say "no Android here to read the firmware from"; exit 1; }
        blockdev --setro "$s"
        for v in odm vendor; do
            set -- $(cube-lp "$s" | grep -E "^${v}_[ab] " | head -n 1); [ $# = 3 ] || continue
            l=$(losetup -f); losetup -r -o "$2" --sizelimit "$3" "$l" "$s"
            mkdir -p /run/android/$v; mount -t erofs -o ro "$l" /run/android/$v
        done
        mkdir -p /lib/firmware
        cp /run/android/odm/firmware/*.ini /run/android/odm/firmware/wcnmodem.bin /run/android/odm/firmware/gnssmodem.bin \
            /run/android/vendor/firmware/regulatory.db* /lib/firmware/ || exit 1
    fi
    say "starting the chip"
    for m in wcn_bsp sprd_wlan_combo; do grep -q "^$m " /proc/modules || insmod /lib/modules/cube/$m.ko || exit 1; [ $m != wcn_bsp ] || sleep 4; done
    i=0; while [ ! -e /sys/class/net/wlan0 ] && [ $i -lt 30 ]; do sleep 1; i=$((i + 1)); done
    [ -e /sys/class/net/wlan0 ] || { say "it did not start; dmesg may say why"; exit 1; }
    printf 'at+armlog=0\r' > /proc/mdbg/at_cmd 2>/dev/null
fi
ip link set wlan0 up; sleep 1
[ "$want" != -s ] || exit 0 # only start it
if [ -z "$want" ]; then
    iw dev wlan0 scan | sed -n 's/^\tSSID: \(..*\)/  \1/p' | sort -u
    printf 'network: '; read -r name
else
    name=$want
fi
[ -n "$name" ] || exit 1
printf 'password (empty: none): '; stty -echo 2>/dev/null; IFS= read -r pass; stty echo 2>/dev/null; echo
c=/run/wpa.conf; umask 077
if [ -z "$pass" ]; then printf 'network={\n\tssid="%s"\n\tkey_mgmt=NONE\n}\n' "$name" > $c
else printf '%s\n' "$pass" | wpa_passphrase "$name" | grep -v '#psk=' > $c || { say "not a possible password"; exit 1; }; fi
killall wpa_supplicant udhcpc 2>/dev/null; sleep 1
wpa_supplicant -B -i wlan0 -c $c > /dev/null || exit 1
i=0; while [ $i -lt 25 ] && ! iw dev wlan0 link | grep -q ^Connected; do sleep 1; i=$((i + 1)); done
iw dev wlan0 link | grep -q ^Connected || { say "could not join: wrong password, or too far?"; exit 1; }
udhcpc -i wlan0 -b -t 8 | tail -n 1
ntpd -nq -p pool.ntp.org > /dev/null 2>&1 & # the clock is not set at the start, and https needs it
say "$(iw dev wlan0 link | grep -E 'SSID|signal' | tr -s '\t\n' ' ')"
