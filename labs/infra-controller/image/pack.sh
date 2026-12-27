#!/bin/sh
set -eu
# Makes scout.efi, scout.squashfs and qcow-imager.efi of the three trees.
kver=$(ls /loader/usr/lib/modules)
test "$kver" = "$(ls /scout/usr/lib/modules)"
test "$kver" = "$(ls /imager/usr/lib/modules)"

for t in /loader /scout /imager; do
    rm -rf "${t:?}"/boot/* $t/initrd.img* $t/vmlinuz* $t/var/lib/apt/lists/* $t/var/cache/apt/* $t/usr/sbin/policy-rc.d \
        $t/usr/local/sbin/update-initramfs $t/.dockerenv $t/tmp/* "${t:?}"/run/* $t/var/log/*.log $t/var/log/apt \
        $t/usr/share/locale/* $t/etc/resolv.conf $t/etc/hosts
    ln -s ../run/systemd/resolve/stub-resolv.conf $t/etc/resolv.conf
    echo scout > $t/etc/hostname
    printf '127.0.0.1 localhost\n127.0.1.1 scout\n::1 localhost\n' > $t/etc/hosts
    : > $t/etc/machine-id
done

mkdir -p /out /work
# uki TREE NAME: a tree that is the whole system in memory; without drivers that neither boot nor disks need.
uki() {
    cd "$1/usr/lib/modules/$kver" || exit
    rm -rf kernel/sound kernel/drivers/gpu kernel/drivers/media kernel/drivers/net/wireless kernel/drivers/staging \
        kernel/drivers/infiniband kernel/drivers/iio kernel/drivers/hid kernel/net/wireless kernel/net/mac80211 \
        kernel/net/bluetooth kernel/drivers/bluetooth kernel/drivers/isdn kernel/drivers/comedi kernel/fs/btrfs \
        kernel/fs/ocfs2 kernel/fs/nfs kernel/fs/ceph kernel/fs/smb
    rm -rf "$1"/usr/share/zoneinfo "$1"/usr/lib/udev/hwdb.bin
    depmod -b "$1" "$kver"
    ln -sf usr/lib/systemd/systemd "$1/init"
    (cd "$1" && find . -xdev -print0 | cpio -0 -o -H newc --quiet) | zstd -T4 -12 -q > "/work/$2.initrd"
    ukify build --linux="/boot/vmlinuz-$kver" --initrd="/work/$2.initrd" --uname="$kver" --os-release=@"$1/etc/os-release" \
        --cmdline="console=ttyS0,115200 console=tty0" --output="/out/$2.efi"
}
uki /loader scout
uki /imager qcow-imager
mksquashfs /scout /out/scout.squashfs -comp zstd -Xcompression-level 15 -b 1M -noappend -no-progress -quiet -processors 5
for t in loader scout imager; do
    dpkg-query --admindir=/$t/var/lib/dpkg -W -f '${Package} ${Version} ${source:Package}\n' > /out/$t.packages
done
ls -l /out
