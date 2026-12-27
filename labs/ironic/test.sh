#!/usr/bin/env bash
# Ironic enrols two machines, inspects, cleans and installs them, raises the BIOS of one and takes the other back.
# Once for each start of the lab
set -euo pipefail
. "$(dirname "$0")/lib.sh"

enrol() {
  local n mac boot
  for n in 1 2; do
    mac=$(inventory | jq -r --arg name "r1-tray-0$n" '.[] | select(.name == $name).bmcs[0].macs[0].mac | ascii_downcase')
    boot=$([[ $n == 1 ]] && echo redfish-virtual-media || echo ipxe)
    baremetal node create -f value -c uuid --name "r1-tray-0$n" --driver redfish --boot-interface "$boot" \
      --driver-info redfish_address="https://$ADDRESS:$((10000 + n))" --driver-info redfish_verify_ca=False \
      --driver-info redfish_username="$BMC_USER" --driver-info redfish_password="$BMC_PASSWORD" \
      --property cpu_arch=x86_64 --property capabilities=boot_mode:uefi
    baremetal node set "r1-tray-0$n" \
      --instance-info image_source="$IMAGES/debian.qcow2" --instance-info image_checksum="$IMAGES/debian.sha256"
    baremetal port create -f value -c address --node "$(field "r1-tray-0$n" uuid)" "$mac"
  done
  baremetal node manage r1-tray-01 r1-tray-02 --wait 120
}
inspect() {
  local n found disk
  baremetal node inspect r1-tray-01 r1-tray-02 --wait 900
  for n in 1 2; do
    found=$(baremetal node inventory save "r1-tray-0$n")
    # what the agent found inside is the machine that its BMC tells of
    [[ $(jq -r .inventory.system_vendor.serial_number <<< "$found") == "$(bmc "$n" Systems/1 | jq -r .SerialNumber)" ]]
    # Linux gives the names nvme0n1 and nvme1n1 anew at each start, so the disk to install to is known by its serial number
    disk=$(jq -r '.inventory.disks | min_by(.by_path).serial' <<< "$found")
    baremetal node set "r1-tray-0$n" --property root_device='{"serial": "'"$disk"'"}'
  done
}
clean() { baremetal node provide r1-tray-01 r1-tray-02 --wait 900; }
install() {
  local n
  deploy r1-tray-01 r1-tray-02 --wait 1800
  for n in 1 2; do
    is_itself "$n"
    # the next step restarts machine 2 hard, and files of its first start that are not on the disk by then are empty after it
    guest "$n" 'cloud-init status --wait > /dev/null; sync'
  done
}
bios() { # the BMC fetches the image from Ironic's web server
  update_bios 1.1
  is_itself 2
}
give_back() {
  baremetal node undeploy r1-tray-01 --wait 900
  [[ $(field r1-tray-01 provision_state) == available ]]
}

step enrol enrol
step inspect inspect
step clean clean
step install install
step "raise the BIOS" bios
step "give back" give_back
echo "== all: $SECONDS s"
