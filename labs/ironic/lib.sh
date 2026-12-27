# shellcheck shell=bash
# For test.sh and faults.sh. Machine 1 boots by virtual media, machine 2 by the network
LAB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
# shellcheck disable=SC2034
IMAGES=http://10.79.0.2/images

baremetal() { compose exec -T client baremetal "$@"; }
field() { baremetal node show "$1" -f value -c "$2"; } # field NODE NAME
deploy() { # deploy NODE... [OPTION...]
  local drive
  drive=$(jq -nc --arg k "$(secret ssh.pub)" '{meta_data: {public_keys: {"0": $k}},
    user_data: "#cloud-config\ndisable_root: false\nusers: [{name: root, ssh_authorized_keys: [\"\($k)\"]}]\n"}')
  baremetal node deploy "$@" --config-drive "$drive"
}
is_itself() { # is_itself N: the system that answers by ssh is on the machine whose BMC is N, and on the disk that Ironic was told
  local found disk
  # shellcheck disable=SC2016
  found=$(guest "$1" 'cat /sys/class/dmi/id/product_serial; . /etc/os-release; echo "$ID"
    lsblk -ndo SERIAL "/dev/$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")"')
  echo "machine $1: ${found//$'\n'/, }"
  disk=$(baremetal node show "r1-tray-0$1" -f json | jq -r .properties.root_device.serial)
  [[ $found == "$(bmc "$1" Systems/1 | jq -r .SerialNumber)"$'\n'debian$'\n'"$disk" ]]
}
bios_is() { [[ $(bmc 2 Systems/1 | jq -r .BiosVersion) == "$1" ]]; }
update_bios() { # update_bios VERSION: of machine 2
  local from end=$((SECONDS + 1200)) again='' state
  from=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  baremetal node service r1-tray-02 --service-steps '[{"interface": "firmware", "step": "update",
    "args": {"settings": [{"component": "bios", "url": "'"$IMAGES/tray-bios-$1"'"}]}}]'
  until state=$(field r1-tray-02 provision_state) && [[ $state == active ]]; do
    if [[ $state == *failed ]] || ((SECONDS >= end)); then echo "the BIOS is not updated: $state" >&2; return 1; fi
    # Ironic restarts the machine once, as soon as the BMC's task runs. If the BMC does not have all of the image by then, the
    # new BIOS waits for one more restart, which nobody makes
    if [[ -z $again ]] && compose logs --since "$from" ironic 2>&1 | grep 'to apply BIOS firmware update' > /dev/null \
      && ! bios_is "$1"; then
      echo "Ironic's restart came before the BMC had all of the image, so once more"
      bmc 2 Systems/1/Actions/ComputerSystem.Reset -H 'Content-Type: application/json' -d '{"ResetType": "ForceRestart"}'
      again=yes
    fi
    sleep 2
  done
  bios_is "$1"
}
