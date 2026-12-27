#!/usr/bin/env bash
# A rack in the shape of an NVL72 loses a cartridge, a switch tray, one feed and then both. Ends with 0 only if the BMCs show what
# each does to the GPUs, and if the rack is whole at the end
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"

names() { inventory | jq -r --arg kind "$1" '.[] | select(.name | startswith($kind)) | .name' | sort; }
bmc_of() { # bmc_of NAME PATH [CURL OPTION...]: a BMC by the name of its enclosure, in whose order the ports are
  local n; n=$(inventory | jq -r --arg name "$1" '[.[].name] | sort | index($name) + 1')
  bmc "$n" "${@:2}"
}
soon() { # soon SECONDS COMMAND...: until it is so
  local end=$((SECONDS + $1)); shift
  until "$@"; do
    ((SECONDS < end)) || { echo "still not so: $*" >&2; "$LAB_DIR/rack" >&2; return 1; }
    sleep 0.2
  done
}
whole() { # whole N: how many GPUs have all 18 links
  [[ $(api status | jq '[.facts.links[] | select(.up).a | split("-nvlink")[0]] | group_by(.)
    | map(select(length == 18)) | length') == "$1" ]]
}
width() { [[ $(bmc_of "$1" "Systems/1/Processors/GPU_$2/Ports/NVLink_$3" | jq .ActiveWidth) == "$4" ]]; }
is() { [[ $(bmc_of "$1" Systems/1 2> /dev/null | jq -r .PowerState) == "$2" ]]; } # a BMC that boots does not answer
turn() { bmc_of "$1" Systems/1/Actions/ComputerSystem.Reset --json "{\"ResetType\": \"$2\"}"; }
path() { api facts/path -d "{\"path\": \"$1\", \"out\": $2}" > /dev/null; }
feed() { api facts/feed -d "{\"feed\": \"$1\", \"on\": $2}" > /dev/null; }

counted() { # over Redfish alone, as a tool would
  local tray n gpus=0
  for tray in $(names tray-); do
    n=$(bmc_of "$tray" Systems/1/Processors | jq '.Members | length')
    gpus=$((gpus + n))
  done
  echo "GPUs that the BMCs of the trays show: $gpus"
  ((gpus == 72)) && soon 60 whole 72
}
cartridge() {
  path cartridge-1 true
  soon 10 whole 54
  soon 10 width tray-1 0 0 0
  width tray-1 1 0 2
  path cartridge-1 false
  soon 10 whole 72
  soon 10 width tray-1 0 0 2
}
switch() {
  turn nvswitch-1 ForceOff
  soon 10 whole 0
  soon 10 width tray-18 3 0 0
  width tray-18 3 2 2
  soon 10 is nvswitch-1 Off
  turn nvswitch-1 On
  soon 30 whole 72
}
one_feed() {
  feed feed-1 false
  soon 10 is_dark shelf-1
  is tray-1 On && whole 72
  feed feed-1 true
  soon 30 is shelf-1 On
}
is_dark() { [[ $(api status | jq --arg name "$1" '.facts.enclosures[$name].ac') == false ]]; }
both_feeds() {
  local name
  feed feed-1 false
  feed feed-2 false
  soon 10 is_dark tray-1
  feed feed-1 true
  feed feed-2 true
  soon 60 is tray-1 Off
  echo "the power is back, and tray-1 is off until somebody turns it on"
  for name in $(names nvswitch-) $(names tray-); do soon 60 is "$name" Off; turn "$name" On; done
  soon 60 whole 72
}

step "72 GPUs in 18 trays, with 18 links each" counted
step "a cartridge comes out, and 18 GPUs have no link" cartridge
step "a switch tray is off, and every GPU has 16 links of 18" switch
step "one feed fails, and the rack stays up" one_feed
step "both feeds fail, and the trays stay off when the power is back" both_feeds
