#!/bin/sh
# cube-install : puts this Linux, as it runs from memory, into the internal storage: into the partition "userdata", where
# Android has its apps and data. ALL OF THAT IS GONE THEN, and Android will want to erase it again before it works.
# No other partition is written. "cube-install --erase-userdata" does not ask.
say() { echo "cube-install: $*"; }
fail() { say "$*"; exit 1; }
[ "$(awk '$2 == "/" { t = $3 } END { print t }' /proc/mounts)" = tmpfs ] || fail "only from \"Linux in memory\""
d=; for s in /sys/class/block/sd*; do grep -qx PARTNAME=userdata $s/uevent && d=${s##*/}; done
[ -n "$d" ] && [ -e /sys/class/block/$d/partition ] || fail "there is no userdata here"
gb=$(( $(cat /sys/class/block/$d/size) / 2097152 )); [ $gb -ge 8 ] || fail "userdata has only $gb GB"
grep -q "^/dev/$d " /proc/mounts && fail "$d is in use"
if [ "$1" != --erase-userdata ]; then
    what="everything that Android has stored on this device"; [ "$(e2label /dev/$d 2>/dev/null)" != cube ] || what="THE LINUX THAT IS INSTALLED, with all its games and files"
    printf 'This erases %s (%s, %s GB). Type "erase": ' "$what" "$d" "$gb"; read -r a; [ "$a" = erase ] || fail "nothing was done"
fi
n=/mnt/new; o=/mnt/old; mkdir -p $n $o
say "making the file system"; mkfs.ext4 -q -F -L cube -m 1 /dev/$d || fail "no file system"
mount -t ext4 -o noatime /dev/$d $n || fail "it cannot be mounted"
mount --bind / $o || fail "bind" # without what is mounted in it
say "copying"
for f in $o/* $o/.[!.]*; do
    case ${f##*/} in tmp|mnt|'*'|'.[!.]*') continue;; esac
    cp -a "$f" $n/ || fail "copying ${f##*/} failed"
done
umount $o
mkdir -p $n/tmp $n/mnt $n/proc $n/sys $n/dev $n/run; chmod 1777 $n/tmp
# init has checked it and mounted it for writing (slotb/init), so there is no check here
printf 'LABEL=cube / ext4 rw,noatime 0 0\ntmpfs /tmp tmpfs nosuid,nodev,mode=1777 0 0\n' > $n/etc/fstab
for s in localmount seedrng; do [ ! -e $n/etc/init.d/$s ] || ln -sf /etc/init.d/$s $n/etc/runlevels/boot/$s; done
grep -q 'sbin/desktop auto' $n/etc/inittab || sed -i 's,^::ctrlaltdel:,::once:/usr/local/sbin/desktop auto\n&,' $n/etc/inittab # (it goes when the desktop is unpacked)
# the last thing before a restart: a game may still have a memory card to write; and openrc's own attempt comes too early, while the programs it stopped are still ending
cat > $n/usr/local/sbin/down <<'I'
#!/bin/sh
killall retroarch 2>/dev/null; i=0; while pidof retroarch > /dev/null && [ $i -lt 40 ]; do sleep 0.25; i=$((i + 1)); done
/sbin/openrc shutdown
i=0; until mount -o remount,ro / 2>/dev/null || [ $i -ge 20 ]; do sync; sleep 0.25; i=$((i + 1)); done
I
chmod 755 $n/usr/local/sbin/down; sed -i 's,^::shutdown:.*,::shutdown:/usr/local/sbin/down,' $n/etc/inittab
grep -q 'sbin/wifi -a' $n/etc/inittab || sed -i 's,^::ctrlaltdel:,::once:/usr/local/sbin/wifi -a\n&,' $n/etc/inittab
[ ! -e $n/usr/local/sbin/pad-mouse ] || : > $n/etc/desktop-now # the desktop starts by itself; without this file it is the text console
rm -f $n/usr/local/share/desktop.tar.xz
cat > $n/etc/motd <<'I'

Alpine Linux on the RG Cube, installed: what you do here stays. The power key, or
"reboot", goes back to the boot menu; "Linux in memory" there is for repairs.
"wifi" joins a network; "bluetooth", "sound", "fan" do what they say. "apk add" installs programs.
Only this partition, misc and boot_b can be written; the others hold the bootloader and calibration.

I
sync; df -h $n | tail -n 1; umount $n || fail "it is still in use"
e2fsck -fp /dev/$d || fail "the check found something"
say "done; restart and choose it in the boot menu"
