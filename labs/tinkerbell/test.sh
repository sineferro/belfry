#!/usr/bin/env bash
# Two machines are given to Tinkerbell, which installs Debian on both at once. Then the GPUs of the first break and are mended.
# Ends with 0 only if one can log in to both, and if a program there sees by NVML what the hardware does
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/tink.sh"
cleanup() { jobs -p | xargs -r kill 2> /dev/null || true; } # if one machine fails, nobody follows the other

install() {
  local machine pids=() pid
  for machine in "${MACHINES[@]}"; do begin "$machine"; done
  for machine in "${MACHINES[@]}"; do follow "$machine" SUCCESS 1200 & pids+=($!); done
  for pid in "${pids[@]}"; do wait "$pid"; done
}

gpus() { GUEST_TIMEOUT=5 guest "$1" gpus | jq -sc "$2"; } # gpus N FILTER: of what `gpus` prints in machine N
as_the_bmc_says() { # as_the_bmc_says N: the serial numbers inside are those outside, and all is well
  local at serials
  serials=$(for at in $(bmc "$1" Systems/1/Processors | jq -r '.Members[]["@odata.id"] | ltrimstr("/redfish/v1/")'); do
    bmc "$1" "$at"; done | jq -sc '[.[] | select(.ProcessorType == "GPU") | .SerialNumber]')
  [[ $(jq length <<< "$serials") == 2 ]] || { echo "the BMC says these GPUs: $serials" >&2; return 1; }
  until_is 60 "$serials" gpus "$1" 'map(.serial)'
  until_is 10 "$WELL" gpus "$1" "$STATE"
  GUEST_TIMEOUT=5 guest "$1" gpus
}
STATE='map([.slowed, .nvlinks])' WELL='[[false,["up","up"]],[false,["up","up"]]]'
act() { api "operator/machine-$1" -d "{\"enclosures\": [\"r1-tray-01\"], \"body\": $2}" > /dev/null; }
hot() {
  act hold '{"signal": "gpu0.temp0", "value": "91"}'
  until_is 30 '[91,true]' gpus 1 '.[0] | [.celsius, .slowed]'
  act release '{"signal": "gpu0.temp0"}'
  until_is 30 "$WELL" gpus 1 "$STATE"
}
link_down() {
  act link '{"component": "gpu1-nvlink1", "width": 0}'
  until_is 30 '["up","down"]' gpus 1 '.[1].nvlinks'
  act link '{"component": "gpu1-nvlink1", "width": 4}'
  until_is 30 "$WELL" gpus 1 "$STATE"
}
gone() {
  act remove '{"component": "gpu1"}'
  until_is 30 '[false,"ERROR_GPU_IS_LOST"]' gpus 1 'map(.slowed)'
  act reseat '{"component": "gpu1"}'
  until_is 30 "$WELL" gpus 1 "$STATE"
}

step "the machines and their BMCs, by Redfish" enroll
step "a workflow installs each" install
step "log in to r1-tray-01" check 1
step "log in to r1-tray-02" check 2
step "the GPUs of r1-tray-01 are those that its BMC says" as_the_bmc_says 1
step "the GPUs of r1-tray-02 are those that its BMC says" as_the_bmc_says 2
step "GPU 0 of r1-tray-01 is at 91 degrees, and cools down" hot
step "NVLink 1 of GPU 1 goes down, and comes back" link_down
step "GPU 1 is taken out, and put back" gone
