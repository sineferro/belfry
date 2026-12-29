#!/usr/bin/env bash
# Has a virtual machine install itself from the BFB at $1, or local/belfry.bfb, and logs in to what came of it. No card is there
# and nothing is pushed: the kernel and the initramfs are taken out of the BFB. It needs QEMU for arm64, python3, curl and ssh.
# PORT is a free one of 127.0.0.1, and FIRMWARE the UEFI for arm64, by its path or by its name in QEMU's own directory
set -euo pipefail
cd "$(dirname "$0")"
bfb=$(realpath -e -- "${1:-../local/belfry.bfb}")
port=${PORT:-2223}
. ./versions.env
mkdir -p ../local
work=$(mktemp -d "$PWD/../local/bfb-machine.XXXXXX")
qemu='' done=''
end() {
  [[ -z $qemu ]] || kill "$qemu" 2> /dev/null || true
  if [[ -n $done ]]; then rm -rf "${work:?}"; else rm -f "$work/disk"; echo "its logs are in $work" >&2; fi
}
trap end EXIT
ulimit -c 0
cd "$work"
curl -fsSL -o mlx-mkbfb "$MKBFB"
echo "$MKBFB_SHA256  mlx-mkbfb" | sha256sum --quiet -c -
python3 -I mlx-mkbfb -x "$bfb"
ssh-keygen -q -t ed25519 -N '' -f key
printf 'SSH_KEY="%s"\nHOST_NAME=machine\nNET_RSHIM_MAC=02:00:00:00:00:02\n' "$(< key.pub)" > bf.cfg
# as a card does it: an archive more, behind that of the BFB
python3 -I - << 'END'
def entry(name, mode, data):
    name = name.encode() + b"\0"
    head = b"070701" + b"".join(b"%08X" % v for v in (1, mode, 0, 0, 1, 0, len(data), 0, 0, 0, 0, len(name), 0)) + name
    return b"".join(b + bytes(-len(b) % 4) for b in (head, data))
with open("dump-initramfs-v0", "rb") as f, open("bf.cfg", "rb") as c, open("initramfs", "wb") as out:
    ramfs = f.read()
    out.write(ramfs + bytes(-len(ramfs) % 4) + entry("etc/bf.cfg", 0o100600, c.read()) + entry("TRAILER!!!", 0, b""))
END
truncate -s 5G disk

# start NAME [arguments]: the machine ends where it would start again. Its network cards have no ROM to boot from a network
# by, which some distributions have in a package of its own. The firmware of Ubuntu 26.04 hangs with the processor max
start() {
  local name=$1
  shift
  : > "$name.log"
  qemu-system-aarch64 -machine virt -cpu neoverse-n1 -accel tcg,thread=multi -smp 4 -m 2048 \
    -nodefaults -display none -no-reboot \
    -bios "${FIRMWARE:-edk2-aarch64-code.fd}" -drive file=disk,format=raw,if=none,id=disk -device nvme,drive=disk,serial=belfry \
    -netdev "user,id=net,hostfwd=tcp:127.0.0.1:$port-:22" -device virtio-net-pci,netdev=net,mac=02:00:00:00:00:01,romfile= \
    -netdev user,id=tmfifo,restrict=on -device virtio-net-pci,netdev=tmfifo,mac=02:00:00:00:00:02,romfile= \
    -device virtio-serial -chardev "file,id=log,path=$name.log" -device virtserialport,chardev=log,name=log \
    -serial "file:$name.console" "$@" 2> "$name.qemu" &
  qemu=$!
}
start install -kernel dump-image-v0 -initrd initramfs -append "$(< dump-boot-args-v0)"
until grep -qE 'Rebooting\.\.\.|CRITICAL ERROR' install.log; do
  kill -0 "$qemu" || { echo "the machine has ended" >&2; exit 1; }
  sleep 1
done
cat install.log
grep -q 'warnings: 0\. Rebooting' install.log
wait "$qemu"
start system
to=(ssh -i key -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=3
  debian@127.0.0.1)
until "${to[@]}" true 2> /dev/null; do kill -0 "$qemu" || { echo "the machine has ended" >&2; exit 1; }; sleep 1; done
# shellcheck disable=SC2016 # it is for the machine to expand
"${to[@]}" 'set -e
  cloud-init status --wait
  [ "$(hostname)" = machine ]
  [ "$(uname -m)" = aarch64 ]
  findmnt -no SOURCE / | grep nvme0n1
  ip -br address show tmfifo_net0 | grep 192.168.100.2/30
  grep console=hvc0 /proc/cmdline'
done=yes
echo "it was installed, and it runs"
