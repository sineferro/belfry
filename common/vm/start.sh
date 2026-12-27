#!/usr/bin/env bash
# Starts a virtual machine with docker in it, for the labs, and logs in. The first time it fetches Ubuntu and makes a disk and a
# key, all in local/vm/. `sudo poweroff` inside ends it, and deleting local/vm/ deletes it. CPUS, MEMORY in GB, DISK in GB and
# PORT change what it is. It needs QEMU, curl and ssh
set -euo pipefail
for program in qemu-system-x86_64 qemu-img curl ssh; do
  command -v "$program" > /dev/null || { echo "$program is missing: install QEMU, curl and ssh" >&2; exit 1; }
done
cd "$(dirname "$0")/../.."
mkdir -p local/vm/seed
cd local/vm
FROM=https://cloud-images.ubuntu.com/releases/noble/release IMAGE=ubuntu-24.04-server-cloudimg-amd64.img
PORT=${PORT:-2222}

if [[ ! -e disk.qcow2 ]]; then
  curl -fLO "$FROM/$IMAGE"
  curl -sSf "$FROM/SHA256SUMS" | grep " \*\?$IMAGE\$" | sha256sum -c -
  [[ -e key ]] || ssh-keygen -q -t ed25519 -N '' -C belfry-vm -f key
  { cat ../../common/vm/cloud-init.yaml; echo "ssh_authorized_keys: [\"$(< key.pub)\"]"; } > seed/user-data
  printf 'instance-id: belfry\nlocal-hostname: belfry\n' > seed/meta-data
  qemu-img create -q -f qcow2 -b "$IMAGE" -F qcow2 new.qcow2 "${DISK:-60}G"
  mv new.qcow2 disk.qcow2
fi

to=(ssh -i key -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR ubuntu@127.0.0.1)
if ! "${to[@]}" -o ConnectTimeout=3 true < /dev/null 2> /dev/null; then
  # without KVM it works too, and the labs' own machines then run in software inside of software, which is very slow
  accelerator=(-accel tcg)
  if [[ -w /dev/kvm ]]; then accelerator=(-accel kvm -cpu host); else echo "no /dev/kvm to use: this will be slow" >&2; fi
  # by its whole path, as QEMU leaves this directory when it goes to the background, and reads the seed later
  qemu-system-x86_64 -name belfry -machine q35 "${accelerator[@]}" -smp "${CPUS:-4}" -m "${MEMORY:-16}G" \
    -drive file=disk.qcow2,if=virtio,discard=unmap \
    -drive file.driver=vvfat,file.dir="$PWD/seed",file.label=CIDATA,format=raw,if=virtio,readonly=on \
    -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$PORT-:22" -device virtio-rng-pci \
    -display none -serial file:console.log -daemonize -pidfile pid
  echo "it starts. The first time it installs docker, which takes some minutes" >&2
fi
until "${to[@]}" -o ConnectTimeout=3 'cloud-init status --wait > /dev/null || true' < /dev/null 2> /dev/null; do
  kill -0 "$(< pid)" 2> /dev/null || { echo "the virtual machine ended: see local/vm/console.log" >&2; exit 1; }
  sleep 1
done
exec "${to[@]}" "$@"
