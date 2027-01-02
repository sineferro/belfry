#!/usr/bin/env bash
# Does what README.md says, with a plant of its own beside yours, and ends with 0 only if each answer is as it says
set -euo pipefail
cd "$(dirname "$0")"
export COMPOSE_PROJECT_NAME=belfry-plant-test REDFISH_PORT=28443 REDFISH2_PORT=28444 PDU_A_PORT=28445 PDU_B_PORT=28446 \
  SNMP_A_PORT=21161 SNMP_B_PORT=21162 IPMI_PORT=28623
server=https://127.0.0.1:$REDFISH_PORT/redfish/v1
tmp=$(mktemp -d)

bmc() { curl -sSk -m 10 -u admin:example-password "$@"; }
act() { docker compose exec -T machine act "$@" < /dev/null; }
second() { docker compose exec -T -e ACT_PORT=9444 machine act "$@" < /dev/null; }
plant() { docker compose exec -T -e ACT_PORT=9600 -e ACT_BASE=/v0/ machine act "$@" < /dev/null; }
snmp() { MIBS='' snmpset -v2c -c private -On "127.0.0.1:$SNMP_A_PORT" .1.3.6.1.4.1.32473.1.1.3.1.6.1 i "$1"; }
outlet() {
  bmc -f -H 'Content-Type: application/json' -d "{\"PowerState\": \"$1\"}" \
    "https://127.0.0.1:$PDU_B_PORT/redfish/v1/PowerEquipment/RackPDUs/1/Outlets/1/Actions/Outlet.PowerControl"
}
fail() { echo "FAILED: $*" >&2; exit 1; }

# shellcheck disable=SC2329 # the trap calls it
end() {
  local r=$?
  ((r == 0)) || docker compose logs || true
  docker compose down -v --rmi local > "$tmp/down" 2>&1 || { cat "$tmp/down" >&2; r=1; }
  rm -rf "$tmp"
  exit $r
}
trap end EXIT

# of_plant FILTER: whether the plant is as the filter of jq says
of_plant() { plant plant 2> /dev/null | jq -e "$1" > "$tmp/shows"; }
aisle='.plant.rooms["gpu-room"].aisles["row/rear"].temperature'
# sensor ID FILTER: whether the reading of the first server's sensor is as the filter says
sensor() { bmc -f "$server/Chassis/1/Sensors/$1" 2> /dev/null | jq -e ".Reading | $2" > "$tmp/shows"; }
power_of_host() { [ "$(act machine/power 2> /dev/null | jq -r '.[0].power')" = "$1" ]; }
# until_so WHAT COMMAND...: asks again until it is so, and gives up after a minute
until_so() {
  local what=$1 end=$((SECONDS + 60)); shift
  until "$@"; do ((SECONDS < end)) || fail "$what"; sleep 0.2; done
  echo "ok: $what"
}
now_so() { local what=$1; shift; "$@" || fail "$what"; echo "ok: $what"; }

docker compose up -d --wait
until_so "updraft has both servers" of_plant '[.links[].state] == ["linked", "linked"]'
plant clock/scale '{"scale": 20}' > /dev/null
until_so "the first server is at rest" sensor Fan1 '. < 4000'
until_so "its inlet is at 22" sensor Inlet_Temp '. < 23'
# the plant starts with all four servers busy, so the aisle cools first
until_so "the aisle has settled" of_plant "$aisle < 34"

gpus='{"inputs": [{"signal": "gpu1.load", "value": "1"}, {"signal": "gpu2.load", "value": "1"},
  {"signal": "gpu3.load", "value": "1"}, {"signal": "gpu4.load", "value": "1"}]}'
act machine/inputs "$gpus"
second machine/inputs "$gpus"
until_so "with load it draws more" sensor Total_Power '. > 2000'
until_so "its fans come up" sensor Fan1 '. > 5500'
until_so "and the aisle behind the rack warms" of_plant "$aisle > 36"

plant airHandler/off '{"of": "gpu-room/crah1"}' > /dev/null
until_so "without the air handler its inlet warms" sensor Inlet_Temp '. > 26'
until_so "and its fans follow" sensor Fan1 '. > 6400'
plant airHandler/on '{"of": "gpu-room/crah1"}' > /dev/null
until_so "with the air handler back its inlet cools" sensor Inlet_Temp '. < 24'

snmp 2 > /dev/null
until_so "one outlet off by SNMP: it runs on the other cord" of_plant '.told["r1/n1"].feeds | .[0] == 0 and .[1] > 1000'
now_so "and it is on" power_of_host on
outlet Off
until_so "the other off by Redfish: nothing reaches it" of_plant '.told["r1/n1"].feeds == [0, 0]'
until_so "its host is off" power_of_host off
r=0; bmc -m 3 "$server" > /dev/null 2>&1 || r=$?
now_so "its BMC does not answer" test $r != 0

snmp 1 > /dev/null
outlet On
until_so "with power back its BMC answers and its host starts" sensor Total_Power '. > 2000'
until_so "and it is on" power_of_host on
echo "all is so"
