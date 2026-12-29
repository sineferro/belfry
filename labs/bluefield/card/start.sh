#!/usr/bin/env bash
# In the container `dpu`: the card's BMC and its computer, by tyto. At the first start it gives the disk of that computer what
# cloud-init reads, at the end of the disk: the lab's key, a password for the console, and the network with the server
set -euo pipefail
disk=/data/vm/node-1/disk0.raw size=5120
if [[ ! -e $disk ]]; then
  seed=$(mktemp -d)
  printf 'instance-id: first\nlocal-hostname: first\n' > "$seed/meta-data"
  cat > "$seed/user-data" <<END
#cloud-config
ssh_authorized_keys: ["$(< /run/secrets/ssh.pub)"]
chpasswd: {expire: false, users: [{name: debian, password: example-password-1, type: text}]}
runcmd: [[systemctl, enable, --now, serial-getty@hvc0]]
END
  cat > "$seed/network-config" <<END
version: 2
ethernets:
  1-server: {match: {macaddress: "02:00:00:00:a2:f0"}, addresses: [192.168.100.2/30], optional: true}
  2-others: {match: {name: "en*"}, dhcp4: true, optional: true}
END
  mformat -C -T 8192 -v CIDATA -i "$seed/image" ::
  mcopy -i "$seed/image" "$seed"/{meta-data,network-config,user-data} ::
  (umask 077; mkdir -p "${disk%/*}")
  cp --sparse=always /files/first.raw "$disk.new"
  truncate -s "${size}M" "$disk.new"
  at=$((size * 2048 - 10240))
  sfdisk -q --relocate gpt-bak-std "$disk.new"
  echo "$at,8192,L" | sfdisk -q --append "$disk.new"
  dd if="$seed/image" of="$disk.new" bs=512 seek="$at" conv=notrunc status=none
  mv "$disk.new" "$disk"
fi
(umask 077; cat /run/secrets/accounts > /tmp/accounts)
echo "nodes: {1: {card: {serial: $SERIAL, mac.P1: \"$MAC\"}}}" > /tmp/numbers.yaml
TYTO_ADMIN_TOKEN=$(< /run/secrets/node-token)
TYTO_ADMIN_READ_TOKEN=$(< /run/secrets/node-read-token)
export TYTO_ADMIN_TOKEN TYTO_ADMIN_READ_TOKEN
exec tyto serve --roost /opt/roost --platform bluefield-3 --vm /card/vm.yaml --accounts /tmp/accounts \
  --deployment-id lab/dpu-1 --identity /tmp/numbers.yaml --addr 172.30.0.11:10001 --admin-addr 172.30.0.11:8080
