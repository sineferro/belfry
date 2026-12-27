#!/usr/bin/env bash
# Two machines are given to Warewulf, start from the network and run Debian 12 from memory. Then they get another image and a
# file more, and have both after a restart. Ends with 0 only if all of that is so
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/ww.sh"
# Warewulf takes a tag or a digest, and not both
DEBIAN_12=docker://ghcr.io/warewulf/warewulf-debian@sha256:e3b8006d25d5f16819e0bc7d35b24e5ef0ffcb15a870c310710a1645b1e63c78
DEBIAN_13=docker://ghcr.io/warewulf/warewulf-debian@sha256:2d139f397a1772ade652c65131db346beae852ff36d1b55b307490fe55d18067
# those of Warewulf's default profile without fstab, which mounts the server's /home and /opt by NFS
OVERLAYS=wwinit,wwclient,hosts,hostname,ssh.host_keys,issue,resolv,udev.netname,systemd.netname,ifcfg,ifupdown,NetworkManager
OVERLAYS+=,wicked,ignition

configure() {
  wwctl configure --all
  # the overlay ssh.authorized_keys gives the machines what root of the server has in this file
  secret ssh.pub | compose exec -T warewulf sh -c 'cat >> /root/.ssh/authorized_keys'
}
import() { wwctl image import "$1" "$2" --build 2>&1 | grep -v -e '^Copying' -e 'unpack layer'; }
enrol() {
  local name mac at user password n=0
  while read -r name mac at user password; do
    n=$((n + 1))
    ((n > 1)) || wwctl profile set -y default --image debian-12 --netdev eth0 --netmask 255.255.255.0 --gateway 10.79.0.1 \
      --ipmiinterface lanplus --ipmiuser "$user" --ipmipass "$password" --system-overlays "$OVERLAYS"
    wwctl node add "$name" --hwaddr "$mac" --ipaddr "10.79.0.$((10 + n))" --ipmiaddr "${at%:*}" --ipmiport "${at#*:}"
  done < <(inventory | jq -r '.[] | select(.name | startswith("r1-tray-")) | .bmcs[0] as $bmc
    | "\(.name) \($bmc.macs[0].mac) \($bmc.ipmi) \($bmc.user) \($bmc.password)"')
  wwctl overlay build
  wwctl node list --ipmi
}
start() {
  power on "${MACHINES[@]}"
  boot_id 1 && boot_id 2
}
change() { # another image, and an overlay of our own with a template, in which Warewulf fills in the name
  compose exec -T warewulf sh -c 'echo "{{.Id}} runs {{.ImageName}}" > /tmp/motd.ww'
  wwctl overlay create lab
  wwctl overlay import --parents lab /tmp/motd.ww /etc/motd.ww
  wwctl profile set -y default --image debian-13 --system-overlays "$OVERLAYS,lab"
  wwctl overlay build
}
restart() {
  local one two
  guest 1 'touch /root/written-by-hand'
  one=$(boot_id 1) two=$(boot_id 2)
  power cycle "${MACHINES[@]}"
  restarted 1 "$one" 300
  restarted 2 "$two" 300
}
new_state() {
  local n got
  for n in 1 2; do
    check "$n" 13
    got=$(guest "$n" 'cat /etc/motd; ls /root')
    echo "$got"
    [[ $got == "${MACHINES[n - 1]} runs debian-13" ]]
  done
}

step "Warewulf sets up its DHCP, its TFTP and its keys" configure
step "it fetches Debian 12 and packs it" import "$DEBIAN_12" debian-12
step "it gets the machines and their BMCs" enrol
step "it switches both on, and they start from the network" start
step "look into r1-tray-01" check 1 12
step "look into r1-tray-02" check 2 12
step "it fetches Debian 13 and packs it" import "$DEBIAN_13" debian-13
step "the machines are to have Debian 13, and a file more" change
step "both restart" restart
step "look into both, where nothing of before is left" new_state
