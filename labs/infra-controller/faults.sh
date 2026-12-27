#!/usr/bin/env bash
# What the controller does when the rack loses its power. After test.sh, as that makes the servers known to it. Ends with 0 only
# if it did what the README says, and if both servers are on in the end
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/nico.sh"

feed() { api facts/feed -d "{\"feed\": \"r1-feed\", \"on\": $1}" > /dev/null; }
alerts() { hosts '[.managed_hosts[].health.alerts[].id] | join(" ")'; }
power() { site_bmc "$1" Systems/1 | jq -r .PowerState; }
cut_off() {
  until_is 5 "" alerts
  feed false
  until_is 60 "BmcExplorationFailure BmcExplorationFailure" alerts
  echo "it says of both that it cannot read their BMC"
}
back() {
  feed true
  until_is 120 "PoweredOff PoweredOff" alerts
  # the site's password held, or this could not ask
  [[ $(power 1) == Off && $(power 2) == Off ]] || { echo "a server is on" >&2; return 1; }
  hosts '.managed_hosts[] | "\(.host_bmc_ip): \(.health.alerts[0].message). \(.state_reason)"'
}
switch_on() {
  local id
  for id in $(hosts '.managed_hosts[].machine_id'); do
    nico bmc-machine admin-power-control --machine "$id" --action on
  done
  until_is 60 On power 1
  until_is 60 On power 2
  until_is 60 "" alerts
}

step "the rack loses its power" cut_off
step "the power is back" back
step "the servers are switched on, by the controller's command line" switch_on
