#!/usr/bin/env bash
# MAAS gets its network, finds two machines, and installs Ubuntu on both. Ends with 0 only if one can log in to both, and if
# it takes one back
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/maas.sh"

login() { # MAAS answers its first questions slowly, and its command line does not wait long
  # shellcheck disable=SC2016  # it is the container that expands it
  until_is 300 in compose exec -T maas sh -c 'maas login lab "$MAAS_URL" - < /var/lib/maas/apikey > /dev/null && echo in'
}
synced() {
  maas boot-resources read | jq -e 'any(.[]; .name == "ubuntu/noble")' > /dev/null || return 1
  [[ $(maas boot-resources is-importing) != false ]] || echo true
}
images() { until_is 1800 true synced; } # MAAS begins to fetch them when it starts
settings() {
  maas maas set-config name=enable_analytics value=false > /dev/null
  maas sshkeys create "key=$(secret ssh.pub)" > /dev/null
}
known_subnet() { maas subnets read | jq 'any(.[]; .cidr == "10.79.0.0/24")'; }
proxied() { # what MAAS's proxy says to a machine of the machines' network that wants a package. It is Ubuntu's own answer, or 403
  compose exec -T maas curl -s -o /dev/null -w '%{http_code}' -m 9 -x http://10.79.0.2:8000 \
    http://archive.ubuntu.com/ubuntu/dists/noble/InRelease
}
subnet() {
  local id fabric vid rack
  until_is 300 true known_subnet
  read -r id fabric vid < <(maas subnets read |
    jq -r '.[] | select(.cidr == "10.79.0.0/24") | "\(.id) \(.vlan.fabric_id) \(.vlan.vid)"')
  rack=$(maas rack-controllers read | jq -r '.[0].system_id')
  maas ipranges create type=dynamic start_ip=10.79.0.100 end_ip=10.79.0.150 > /dev/null
  maas ipranges create type=reserved start_ip=10.79.0.2 end_ip=10.79.0.40 comment='the lab and MAAS' > /dev/null
  maas subnet update "$id" gateway_ip=10.79.0.1 dns_servers=10.79.0.2 > /dev/null
  maas vlan update "$fabric" "$vid" dhcp_on=true primary_rack="$rack" | jq -c '{dhcp_on, primary_rack}'
  until_is 120 active compose exec -T maas systemctl is-active maas-dhcpd
  until_is 300 200 proxied
}
status_of() { maas machines read mac_address="$1" | jq -r '.[0].status_name'; }
answers() { maas machine query-power-state "$1" | jq -r .state; }
enlist() { # the machine starts from the network, and MAAS finds one that it does not know. It has its name and its BMC from us
  local entry mac id
  entry=$(inventory | jq -c --arg name "$1" '.[] | select(.name == $name) | .bmcs[0]')
  mac=$(jq -r '.macs[0].mac' <<< "$entry")
  bmc "$2" Systems/1 -X PATCH -H 'Content-Type: application/json' \
    -d '{"Boot": {"BootSourceOverrideEnabled": "Once", "BootSourceOverrideTarget": "Pxe"}}' > /dev/null
  bmc "$2" Systems/1/Actions/ComputerSystem.Reset -H 'Content-Type: application/json' -d '{"ResetType": "On"}'
  until_is 600 New status_of "$mac"
  id=$(maas machines read mac_address="$mac" | jq -r '.[0].system_id')
  maas machine update "$id" hostname="$1" power_type=redfish power_parameters="$(jq -c \
    '{power_address: .redfish, power_user: .user, power_pass: .password}' <<< "$entry")" > /dev/null
  until_is 120 off answers "$id"
  echo "$1 is $id in MAAS, and its BMC answers"
}
enlist_both() { enlist r1-tray-01 1 & local first=$!; enlist r1-tray-02 2; wait "$first"; }
commission() {
  maas machine commission "$(id "$1")" testing_scripts=none > /dev/null
  follow "$1" Ready 900
}
install() { deploy "$1"; follow "$1" Deployed 1800; }
release() {
  maas machine release "$(id "$1")" erase=true quick_erase=true > /dev/null
  follow "$1" "Ready, power off" 600
}

step "log in to MAAS" login
step "MAAS fetches Ubuntu" images
step "MAAS gets the key of the lab" settings
step "MAAS gives out the addresses of the machines' network" subnet
step "the machines start from the network and enlist themselves" enlist_both
step "MAAS commissions both, by their BMCs" both commission
step "MAAS installs Ubuntu on both" both install
step "log in to r1-tray-01" check 1
step "log in to r1-tray-02" check 2
step "MAAS takes r1-tray-02 back, and wipes its disk" release r1-tray-02
