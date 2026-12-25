#!/bin/sh
# fan [auto|off|full|0..255] : what the fan shall do. "fan run" is the one that does it, started once at boot.
# auto goes by the hottest of the chip's own sensors. Whatever was asked for, a hot chip gets the whole fan.
case ${1:-} in
auto|off|full|[0-9]|[0-9][0-9]|[0-9][0-9][0-9]) echo "$1" > /run/fan; exit 0;;
run) ;;
*)  echo "fan auto|off|full|0..255; now: $(cat /run/fan 2>/dev/null || echo auto), speed $(cat /run/fan.now 2>/dev/null)"; exit 0;;
esac
p=; for h in /sys/class/hwmon/hwmon*; do [ "$(cat $h/name)" = pwmfan ] && p=$h/pwm1; done
[ -n "$p" ] || { echo "cube-fan: no fan" > /dev/kmsg; while :; do sleep 3600; done; }
zones=; for z in /sys/class/thermal/thermal_zone*; do
    case "$(cat $z/type)" in lit*|mid*|big*|apcpu*|gpu*|ai*|mm*) zones="$zones $z/temp";; esac # (pa-thmzone's part is not fitted: 88 degrees always)
done
now=-1 want=0
while :; do
    hot=0; for z in $zones; do t=; read -r t < $z; [ "${t:-0}" -gt $hot ] && hot=$t; done 2>/dev/null
    # on at 55 degrees, off again under 48; the steps between have 4 degrees of slack
    if [ $hot -lt 1000 ] || [ $hot -ge 75000 ]; then want=255 # (no sensor answers: the whole fan)
    elif [ $hot -ge 65000 ]; then [ $want -ge 180 ] && [ $hot -ge 71000 ] || want=180
    elif [ $hot -ge 55000 ]; then [ $want -ge 180 ] && [ $hot -ge 61000 ] || want=110
    elif [ $hot -lt 48000 ]; then want=0
    elif [ $want -gt 110 ]; then want=110; fi
    m=auto; read -r m < /run/fan; s=$want
    if [ $hot -ge 1000 ] && [ $hot -lt 75000 ]; then case $m in off) s=0;; full) s=255;; [0-9]*) s=$m; [ $s -le 255 ] || s=255;; esac; fi
    if [ $s != $now ]; then
        [ $now -gt 0 ] || [ $s = 0 ] || { echo 255 > $p; sleep 1; } # to get it going
        echo $s > $p && { now=$s; echo "$s, $((hot / 1000)) degrees" > /run/fan.now; }
    fi
    sleep 4
done 2>/dev/null
