#!/bin/sh
# A network over the USB cable, next to the serial port: the Cube is fe80::cb:e0ff:fe00:1 on it (from its
# address below), with ssh.
g=/sys/kernel/config/usb_gadget/cube
[ -d /sys/kernel/config/usb_gadget ] || mount -t configfs configfs /sys/kernel/config
[ -d $g ] || exit 1
if [ ! -d $g/functions/ncm.usb0 ]; then
    udc=$(cat $g/UDC); [ -n "$udc" ] || udc=$(ls /sys/class/udc | head -n 1)
    echo > $g/UDC
    echo 0xef > $g/bDeviceClass; echo 2 > $g/bDeviceSubClass; echo 1 > $g/bDeviceProtocol
    mkdir -p $g/functions/ncm.usb0
    # always the same, so that the computer knows it again; from the range for local use
    echo 02:cb:e0:00:00:01 > $g/functions/ncm.usb0/dev_addr
    echo 02:cb:e0:00:00:02 > $g/functions/ncm.usb0/host_addr
    ln -s $g/functions/ncm.usb0 $g/configs/c.1/
    echo "$udc" > $g/UDC
fi
i=$(cat $g/functions/ncm.usb0/ifname)
ip link set "$i" up
# no password, as on the serial port; on this cable only
mkdir -p /etc/dropbear
pidof dropbear >/dev/null || dropbear -R -B -l "$i"
