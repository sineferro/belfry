#!/bin/busybox sh
# The first program of the pushed system. It prepares what a program needs, runs the installer, and starts the computer again.
# If the system was not installed it stays, with a shell on the console
export PATH=/bin:/sbin
/bin/busybox --install -s /bin
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
exec < /dev/console > /dev/console 2>&1
for m in /lib/modules/*.ko; do insmod "$m"; done

if sh /install.sh; then
  sync
  reboot -f
fi
while :; do setsid cttyhack sh; sleep 1; done
