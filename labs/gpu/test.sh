#!/usr/bin/env bash
# A server with eight simulated GPUs boots Linux, and the GPUs break. Ends with 0 only if programs in the server and the BMC both
# show each fault, and both show that it is over
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"

soon() { # soon COMMAND...: until it is so
  local end=$((SECONDS + 30))
  until "$@"; do
    ((SECONDS < end)) || { echo "still not so: $*" >&2; return 1; }
    sleep 0.2
  done
}
act() { # act NAME BODY: tyto does it, by parliament
  api "operator/machine-$1" -d "{\"enclosures\": [\"server-1\"], \"body\": $2}" | jq -e '.enclosures["server-1"].done' > /dev/null
  echo "$1 $2"
}
# what gpustat has of GPU N. One that is lost has no numbers, which gpustat gives as null
inside() { guest 1 'gpustat --json' | jq -e --argjson n "$1" ".gpus[\$n] | $2" > /dev/null; }
shows() { bmc 1 "$1" | jq -e "$2" > /dev/null; }

prepared() { GUEST_TIMEOUT=600 guest 1 'cloud-init status --wait > /dev/null'; }
programs() {
  guest 1 gpustat
  soon inside 0 '.["temperature.gpu"] > 0'
  guest 1 'gpustat --json' | jq -e '[.gpus[].name] | length == 8 and all(. == "NVIDIA H100 80GB HBM3")' > /dev/null
  guest 1 'nvtop -s' | jq -e length | grep -qx 8
  [[ $(guest 1 'lspci -d 10de:2330 | wc -l') == 8 ]]
}
same() { # the serial number that the BMC gives a GPU is the one that a program gets
  local n serial
  for n in 0 7; do
    serial=$(bmc 1 "Systems/1/Processors/GPU_$n" | jq -r .SerialNumber)
    [[ $(guest 1 "links $n serial") == "$serial" ]]
    echo "GPU $n is $serial on both sides"
  done
}
placeholder() { [[ $(guest 1 'nvidia-smi 2>&1; echo "exit code $?"') == *'does not let us pass it on'*'exit code 127' ]]; }
hot() {
  act hold '{"signal": "gpu3.temp0", "value": "91"}'
  soon inside 3 '.["temperature.gpu"] == 91'
  shows Chassis/1/Sensors/GPU_Temp_3 '.Reading == 91'
  act release '{"signal": "gpu3.temp0"}'
  soon inside 3 '.["temperature.gpu"] < 50'
}
up() { [[ $(guest 1 "links $1") == "$2" ]]; }
link() {
  up 0 18
  act link '{"component": "gpu0-nvlink4", "width": 0}'
  soon up 0 17
  shows Systems/1/Processors/GPU_0/Ports/NVLink_4 '.ActiveWidth == 0'
  act link '{"component": "gpu0-nvlink4", "width": 2}'
  soon up 0 18
}
pulled() {
  act remove '{"component": "gpu5"}'
  soon inside 5 '.["temperature.gpu"] == null'
  inside 4 '.["temperature.gpu"] > 0'
  shows Systems/1/Processors/GPU_5 '.Status.State == "Absent"'
  act reseat '{"component": "gpu5"}'
  soon inside 5 '.["temperature.gpu"] > 0'
  shows Systems/1/Processors/GPU_5 '.Status.State == "Enabled"'
}

step boot prepared
step programs programs
step serials same
step nvidia-smi placeholder
step hot hot
step link link
step pulled pulled
echo "== all: $SECONDS s"
