#!/usr/bin/env bash
# Does what README.md says, with a server of its own beside yours, and ends with 0 only if each answer is as it says
set -euo pipefail
cd "$(dirname "$0")/../.."
export COMPOSE_PROJECT_NAME=belfry-machine-test MACHINE=server REDFISH_PORT=18443 IPMI_PORT=18623
redfish=https://127.0.0.1:$REDFISH_PORT/redfish/v1
tmp=$(mktemp -d)

bmc() { curl -sSk -m 10 -u admin:example-password "$@"; }
ipmi() { ipmitool -I lanplus -H 127.0.0.1 -p "$IPMI_PORT" -U admin -P example-password "$@"; }
act() { docker compose exec -T machine act "$@" < /dev/null; }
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

# shows PATH FILTER: whether the resource is as the filter of jq says
shows() { bmc -f "$redfish$1" | jq -e "$2" > "$tmp/shows"; }
# status NAME: what ipmitool says of a sensor, as ok or cr
status() { ipmi sensor | awk -F'|' -v name="$1" '{ gsub(/ +$/, "", $1); gsub(/ /, "", $4) } $1 == name { print $4 }'; }
sensor_is() { [ "$(status "$1")" = "$2" ]; }
# until_so WHAT COMMAND...: asks again until it is so, and gives up after a minute
until_so() {
  local what=$1 end=$((SECONDS + 60)); shift
  until "$@"; do ((SECONDS < end)) || fail "$what"; sleep 0.2; done
  echo "ok: $what"
}
now_so() { local what=$1; shift; "$@" || fail "$what"; echo "ok: $what"; }

docker compose up -d --wait
now_so "tyto finds nothing wrong in the roost" docker compose exec -T machine tyto roost check /roost

now_so "Redfish shows the server, which is off" shows /Systems/1 '.Model == "Example 2U Server" and .PowerState == "Off"'

bmc -f "$redfish/Systems/1/Actions/ComputerSystem.Reset" --json '{"ResetType": "On"}'
until_so "it is on, and its system runs" shows /Systems/1 '.PowerState == "On" and .BootProgress.LastState == "OSRunning"'
now_so "IPMI says so too" test "$(ipmi power status)" = "Chassis Power is on"

now_so "IPMI reads a processor's temperature" sensor_is "CPU1 Temp" ok
act machine/hold '{"signal": "cpu1.temp", "value": "97"}'
until_so "held at 97, it is past its critical threshold" sensor_is "CPU1 Temp" cr
now_so "Redfish reads 97 too" shows /Chassis/1/Sensors/CPU1Temp '.Reading == 97 and .Reading > .Thresholds.UpperCritical.Reading'
act machine/condition '{"component": "cpu1", "health": "critical"}'
until_so "the processor's health is critical" shows /Systems/1/Processors/CPU1 '.Status.Health == "Critical"'

act surface/set '{"controller": "bmc", "surface": "redfish", "state": "stuck"}'
r=0; bmc -m 3 "$redfish" 2> "$tmp/stuck" || r=$?
now_so "a client of the BMC that hangs times out" test $r = 28
now_so "IPMI still answers" test "$(ipmi power status)" = "Chassis Power is on"
act surface/set '{"controller": "bmc", "surface": "redfish", "state": "up"}'
until_so "it answers again" shows "" '.Id == "RootService"'

act snapshot > "$tmp/before.json"
act machine/remove '{"component": "disk2"}'
until_so "the disk that was pulled is gone" shows /Systems/1/Storage/1/Drives/2 '.Status.State == "Absent"'
docker compose exec -T machine act restore - < "$tmp/before.json"
until_so "after the restore it is back" shows /Systems/1/Storage/1/Drives/2 '.Status.State == "Enabled"'
echo "all is so"
