#!/bin/sh
# desktop : a desktop on the panel (labwc, Wayland), as the user "cube". "desktop stop" ends it.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
if [ "$1" = stop ]; then killall labwc pad-mouse 2>/dev/null; exit 0; fi
pidof labwc > /dev/null && { echo "desktop: it is running"; exit 0; }
[ -e /dev/uinput ] || insmod /lib/modules/cube/uinput.ko
pidof udevd > /dev/null || { udevd --daemon; udevadm trigger; udevadm settle -t 10; } # what tells the desktop which device is what
chgrp input /dev/uinput /dev/input/event* 2>/dev/null; chmod 660 /dev/uinput /dev/input/event* 2>/dev/null
i=0; while [ ! -e /dev/dri/renderD128 ] && [ $i -lt 20 ]; do sleep 0.5; i=$((i + 1)); done # right after the start
chgrp video /dev/dri/card* /dev/dri/render*; chmod 660 /dev/dri/card* /dev/dri/render*
pidof seatd > /dev/null || { seatd -g seat > /var/log/seatd.log 2>&1 & sleep 1; }
[ -e /run/dbus/system_bus_socket ] || { mkdir -p /run/dbus; dbus-uuidgen --ensure; dbus-daemon --system 2>/dev/null; }
mkdir -p /run/user/1000 && chown cube:cube /run/user/1000 && chmod 700 /run/user/1000
[ -e /home/cube/.config ] || { mkdir -p /home/cube/.config; cp -r /etc/desktop/* /home/cube/.config/; chown -R cube:cube /home/cube; }
[ -e /usr/local/bin/games ] || sed -i '/"games"/d' /home/cube/.config/labwc/menu.xml
su -s /bin/sh cube -c '
    export HOME=/home/cube XDG_RUNTIME_DIR=/run/user/1000 XDG_CURRENT_DESKTOP=labwc:wlroots XDG_SESSION_TYPE=wayland LIBSEAT_BACKEND=seatd
    export WLR_DRM_DEVICES=/dev/dri/card0 WLR_NO_HARDWARE_CURSORS=1 GDK_BACKEND=wayland MOZ_ENABLE_WAYLAND=1 LANG=C.UTF-8
    export PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1
    cd; exec dbus-run-session labwc' > /var/log/desktop.log 2>&1 &
[ -p /run/pad-mouse ] || { mkfifo /run/pad-mouse; chgrp input /run/pad-mouse; chmod 620 /run/pad-mouse; } # games says there when it wants the pad
[ -p /run/power ] || { # "Shut down" and "Restart" in the menu (power)
    mkfifo /run/power; chgrp cube /run/power; chmod 620 /run/power
    (while :; do read -r w < /run/power; case $w in off) poweroff;; restart) reboot;; esac; done) < /dev/null > /dev/null 2>&1 &
}
pad-mouse > /var/log/pad-mouse.log 2>&1 &
