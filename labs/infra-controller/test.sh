#!/usr/bin/env bash
# Two servers are given to the controller. It finds their BMCs, gives them the login of the site, makes machines of them and
# starts its agent in them from the network, until they are ready to be handed out. Ends with 0 only if both got there and their
# BMCs and agents say so too
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/nico.sh"
UEFI_PASSWORD=example-password-4
# a number of ours for the tenant's image, and that of the root file system in it
IMAGE=5e0f1c3a-0000-4000-8000-000000000001 ROOT=59afd750-18ea-47fb-ae09-c2e0e3318cd2

machines() { # a line for each server: name, serial number of the chassis, MAC of the BMC, MAC of the first card
  local n=0 name bmc host
  while read -r name bmc host; do
    n=$((n + 1))
    echo "$name $(bmc "$n" Chassis/1 < /dev/null | jq -r .SerialNumber) $bmc $host"
  done < <(inventory | jq -r '.[] | .name as $name | .bmcs[0].macs
    | "\($name) \(map(select(.role == "bmc"))[0].mac) \(map(select(.role == "host"))[0].mac)"')
}
read_only() { # the project's own checker, which here only reads. It ends with 0 if no check failed
  local said
  said=$(compose exec -T -e BMC_PASSWORD="$BMC_PASSWORD" controller bmc-validate 172.30.0.11 -u "$BMC_USER" \
    --boot-mac "$(bmc 1 Systems/1/EthernetInterfaces/1 | jq -r .MACAddress)" \
    --driver boot_order=ami-ingrasys-vera-rubin-boot-order) || { echo "$said" >&2; return 1; }
  # without the dots between the numbers, which are not ASCII
  grep '^Summary' <<< "$said" | tr -cd '\n -~'
}
passwords() {
  nico credential add-bmc --kind=site-wide-root --password="$SITE_PASSWORD"
  nico credential add-uefi --kind=host --password="$UEFI_PASSWORD"
}
expect() {
  local n=0 name serial bmc host
  while read -r name serial bmc host; do
    n=$((n + 1))
    echo "$name: serial number $serial, BMC $bmc at 172.30.0.1$n, card $host"
    nico expected-machine add --bmc-mac-address "$bmc" --bmc-username "$BMC_USER" --bmc-password "$BMC_PASSWORD" \
      --chassis-serial-number "$serial" --bmc-ip-address "172.30.0.1$n" --meta-name "$name" --interfaces "[{
        \"mac_address\": \"$host\", \"role\": \"host\", \"primary\": true, \"network_segment_type\": 3,
        \"ip_allocation\": \"fixed\", \"fixed_ip\": \"10.79.0.1$n\"}]"
  done <<< "$(machines)"
}
logins() {
  local n
  for n in 1 2; do
    # it is asked, and not the BMC, which locks its account after three wrong passwords
    until_is 180 true explored "$n"
    [[ $(login "$n" "$SITE_PASSWORD") == 200 ]] || { echo "BMC $n does not take the site's password" >&2; return 1; }
    [[ $(login "$n" "$BMC_PASSWORD") == 401 ]] || { echo "BMC $n still takes its first password" >&2; return 1; }
    until_is 60 0 threshold "$n"
  done
  echo "both take the password of the site and not their first one, and no longer lock out who gets it wrong"
}
explored() { nico --format json site-explorer get-report endpoint "172.30.0.1$1" | jq '.report.systems | length > 0'; }
threshold() { site_bmc "$1" AccountService | jq .AccountLockoutThreshold; }
known() { hosts '.managed_hosts | length'; }
become_machines() {
  until_is 600 2 known
  hosts '.managed_hosts[] | "\(.host_bmc_ip) is \(.machine_id)"'
}
state() { hosts ".managed_hosts[] | select(.host_bmc_ip == \"172.30.0.1$1\") | .state"; }
ready() { # tells each new state of each server and when, until both are Ready
  local from=$SECONDS now host state n
  local -A last=()
  while ((SECONDS - from < 2400)); do
    now=$(hosts '.managed_hosts[] | "\(.host_bmc_ip) \(.state | sub(" [{].*"; ""))"' 2> /dev/null) || now=
    n=0
    while read -r host state; do
      [[ $state ]] || continue
      [[ $state != Ready ]] || n=$((n + 1))
      [[ ${last[$host]:-} != "$state" ]] || continue
      last[$host]=$state
      printf '%5d s  %s  %s\n' $((SECONDS - from)) "$host" "$state"
      [[ $state != Failed* ]] || { hosts '.managed_hosts[] | "\(.host_bmc_ip): \(.state_reason)"' >&2; return 1; }
    done <<< "$now"
    ((n < 2)) || return 0
    sleep 1
  done
  hosts '.managed_hosts[] | "\(.host_bmc_ip): \(.state), \(.state_reason)"' >&2
  return 1
}
cards() { # what scout found in each server: the ConnectX-7 with the MAC that compose.yaml has, beside the two that it boots from
  local n mac found
  for n in 1 2; do
    mac=02:00:00:00:71:0$n
    found=$(nico --format json machine show "$(machine_id "$n")" |
      jq -r --arg mac "$mac" '[.. | .network_interfaces? // empty | .[]?] | unique |
        map(select(.mac_address == $mac and .pci_properties.device_id == "0x1021"))[0].pci_properties
      | "\(.vendor) \(.device) at \(.slot)"')
    [[ $found != null* ]] || { echo "the controller does not know of card $mac in machine $n" >&2; return 1; }
    echo "machine $n has $mac, $found"
  done
}
first_boot() { # what machine N boots first, by its BMC
  site_bmc "$1" "Systems/1/BootOptions/$(site_bmc "$1" Systems/1 | jq -r '.Boot.BootOrder[0]')" | jq -r .UefiDevicePath
}
set_up() {
  local n mac
  for n in 1 2; do
    [[ $(site_bmc "$n" Systems/1 | jq -r .PowerState) == On ]] || { echo "machine $n is off" >&2; return 1; }
    mac=$(site_bmc "$n" Systems/1/EthernetInterfaces/1 | jq -r '.MACAddress | gsub(":"; "")')
    [[ $(first_boot "$n") == *"/MAC($mac,0x1)/IPv4(0.0.0.0)/Uri()" ]] ||
      { echo "machine $n boots first: $(first_boot "$n")" >&2; return 1; }
    echo "machine $n is on, and boots first by HTTP from its first card"
  done
}
rent() { # one server goes to a tenant, with a system from an image and the lab's key for its root
  local vpc os said
  # the digest that compose.yaml checks the image by
  nico os-image create --id "$IMAGE" --url http://10.79.0.6/debian.qcow2 --digest "$(compose exec -T files printenv SHA512)" \
    --tenant-org-id example --name debian --boot-disk /dev/nvme0n1 --rootfs-id "$ROOT"
  vpc=$(nico --cloud-unsafe-op=lab --format json vpc create --name example --org-id example --virtualization-type flat |
    jq -r .id)
  os=$(jq -nc --arg image "$IMAGE" --arg key "$(secret ssh.pub)" '{phone_home_enabled: false,
    run_provisioning_instructions_on_every_boot: false, variant: {OsImageId: {value: $image}},
    user_data: "#cloud-config\ndisable_root: false\nusers: [{name: root, ssh_authorized_keys: [\"\($key)\"]}]\n"}')
  said=$(nico --cloud-unsafe-op=lab instance allocate --prefix-name tenant --tenant-org example --flat-vpc-id "$vpc" \
    --machine-id "$(machine_id 1)" --os "$os" 2>&1) || { echo "$said" >&2; return 1; }
  # the controller says so when the server is the tenant's, and not when Debian is on it
  until_is 300 Assigned/Ready state 1 ||
    { hosts '.managed_hosts[] | "\(.host_bmc_ip): \(.state), \(.state_reason)"' >&2; return 1; }
}
machine_id() { hosts ".managed_hosts[] | select(.host_bmc_ip == \"172.30.0.1$1\") | .machine_id"; }
log_in() {
  # shellcheck disable=SC2016
  GUEST_TIMEOUT=900 guest 1 'cloud-init status --wait > /dev/null; . /etc/os-release
    echo "root is in $PRETTY_NAME, on $(findmnt -no SOURCE /), started with $(uname -r)"'
  (($(used) > 500)) || { echo "the disks of machine 1 hold $(used) MB" >&2; return 1; }
  [[ $(state 2) == Ready ]] || { echo "the other server is $(state 2)" >&2; return 1; }
}
give_back() {
  nico --cloud-unsafe-op=lab instance release --machine "$(machine_id 1)" 2> /dev/null
  until_is 900 0 instances
  until_is 900 Ready state 1
  (($(used) < 20)) || { echo "the disks of machine 1 hold $(used) MB" >&2; return 1; }
  echo "the server is ready for the next one, with nothing on its disks"
}
used() { # what machine 1 has on its two disks, in MB, by the room that it takes here. Which is nvme0n1 changes with each start
  # shellcheck disable=SC2016
  compose exec -T -u 1000 lab sh -c 'du -cm /data/vms/r1-tray-01/node-1/disk?.raw' | tail -n 1 | cut -f 1
}
instances() { nico --format json instance show | jq '.instances | length'; }

step "the project's checker reads the BMC of r1-tray-01" read_only
step "the controller is told the passwords of the site" passwords
step "it is told which servers to expect" expect
step "it finds both BMCs and changes their login" logins
step "it makes machines of them" become_machines
step "it sets them up, starts its agent in them from the network, and has them ready" ready
step "it knows of the ConnectX-7 in each" cards
step "the BMCs say the same" set_up
step "a tenant gets the first one, with Debian" rent
step "Debian is on its disk and lets the tenant in" log_in
step "the tenant gives it back, and its disks are wiped" give_back
