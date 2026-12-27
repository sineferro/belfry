#!/usr/bin/env bash
# What MAAS does when the power goes away while it installs a machine, and when a BMC hangs. After test.sh, which leaves
# r1-tray-01 with its system and r1-tray-02 free. Ends with 0 only if each did what the README says
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/maas.sh"

feed() { api facts/feed -d "{\"feed\": \"r1-feed\", \"on\": $1}" > /dev/null; }
redfish() { # redfish up|stuck: that of the first machine's BMC
  api operator/surface-set -d "{\"enclosures\": [\"r1-tray-01\"],
    \"body\": {\"controller\": \"bmc\", \"surface\": \"redfish\", \"state\": \"$1\"}}" > /dev/null
}
power() { bmc "$1" Systems/1 | jq -r .PowerState; }
message() { maas machines read hostname="$1" | jq -r '.[0] | "\(.status_name): \(.status_message)"'; }
asked() { maas machine query-power-state "$(id "$1")" | jq -r .state; }

power_cut() {
  deploy r1-tray-02
  until_is 600 "Deploying: Installing OS" message r1-tray-02
  feed false
  while bmc 2 "" > /dev/null 2>&1; do sleep 1; done
  feed true
  until_is 180 Off power 1
  until_is 180 Off power 2
  until_is 180 On power 3 # the switch, whose BMC is the third, starts by itself
  until_is 60 off asked r1-tray-02
  echo "the power is back and r1-tray-02 is off. MAAS says: $(message r1-tray-02)"
  [[ $(message r1-tray-02) == "Deploying: Installing OS" ]]
}
mend() { # by hand: MAAS does not go on with what was cut short
  maas machine release "$(id r1-tray-02)" > /dev/null
  follow r1-tray-02 "Ready, power off" 300
  deploy r1-tray-02
  follow r1-tray-02 Deployed 1800
  maas machine power-on "$(id r1-tray-01)" > /dev/null
}
hang() {
  local got from=$SECONDS
  redfish stuck
  got=$(maas machine query-power-state "$(id r1-tray-01)" 2>&1) || true
  echo "MAAS answers after $((SECONDS - from)) s: $got"
  [[ $got == *TimeoutError* ]]
  echo "and still shows: $(state r1-tray-01)"
  [[ $(state r1-tray-01) == "Deployed, power on" ]]
  redfish up
  until_is 120 on asked r1-tray-01
}

step "the rack loses its power while MAAS installs r1-tray-02" power_cut
step "r1-tray-02 is released and installed again" mend
step "log in to r1-tray-02" check 2
step "log in to r1-tray-01, which has kept its system" check 1
step "the BMC of r1-tray-01 hangs" hang
