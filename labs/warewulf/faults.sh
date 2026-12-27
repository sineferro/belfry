#!/usr/bin/env bash
# What a machine does when something fails while it starts from Warewulf. After test.sh, as that makes the machines known to it.
# Ends with 0 only if each did what the README says
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/ww.sh"

fact() { api "facts/$1" -d "$2" > /dev/null; }
state() { bmc "$1" Systems/1 | jq -r .PowerState; }
loads() { # restarts the first machine, and returns while it loads the image: Warewulf has sent the kernel, and not yet the image
  before=$(boot_id 1)
  power cycle r1-tray-01
  until_is 120 kernel stage r1-tray-01
}
unfinished() { [[ $(stage r1-tray-01) == kernel ]] || { echo "the image was all sent before the fault" >&2; return 1; }; }
again() { # waits until the first machine runs again, and tells how long that took
  local from=$SECONDS
  restarted 1 "$before" 600
  echo "r1-tray-01 runs again, $((SECONDS - from)) s later"
}

power_cut() {
  loads
  fact feed '{"feed": "r1-feed", "on": false}'
  while bmc 1 "" > /dev/null 2>&1; do sleep 1; done
  unfinished
  fact feed '{"feed": "r1-feed", "on": true}'
  until_is 180 Off state 1
  until_is 180 Off state 2
  until_is 180 On state 3 # the switch, whose BMC is the third, starts by itself
  echo "the power is back, the switch is on, and the machines are off. Warewulf says:"
  wwctl power status "${MACHINES[@]}"
  wwctl node status
  unfinished
}
switch_on() { # by hand, as nothing does it by itself
  power on "${MACHINES[@]}"
  again
}
cable_out() {
  loads
  fact path '{"path": "r1-tray-01-cable", "out": true}'
  sleep 30 # how long the fault is, and not a wait for anything
  unfinished
  fact path '{"path": "r1-tray-01-cable", "out": false}'
  again
}
server_away() {
  loads
  compose stop warewulf
  sleep 60 # how long the fault is, and not a wait for anything
  if boot_id 1 0 2> /dev/null; then echo "r1-tray-01 had all that it needs before the fault" >&2; return 1; fi
  compose start warewulf
  if restarted 1 "$before" 120 2> /dev/null; then echo "r1-tray-01 came back by itself"; return; fi
  echo "r1-tray-01 has not come back in 120 s, and is $(state 1). Warewulf restarts it"
  power cycle r1-tray-01
  again
}

step "the rack loses its power while r1-tray-01 loads its image" power_cut
step "the machines are switched on" switch_on
step "look into r1-tray-01" check 1 13
step "the cable of r1-tray-01 is out for 30 s while it loads its image" cable_out
step "look into r1-tray-01" check 1 13
step "Warewulf is away for 60 s while r1-tray-01 loads its image" server_away
step "look into r1-tray-01" check 1 13
