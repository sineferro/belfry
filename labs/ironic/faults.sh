#!/usr/bin/env bash
# Three faults, each while Ironic installs machine 1 by the network, and what Ironic said of it by the second. After test.sh.
# Ends with 0 where all three were made and Ironic came to an end each time: how it ended is told, not judged
set -euo pipefail
. "$(dirname "$0")/lib.sh"
node=r1-tray-01

says() { # the node in a line: its state, the power that Ironic has for it, the power that the BMC shows, the last error
  local power
  power=$(bmc 1 Systems/1 -m 3 2> /dev/null | jq -r .PowerState) || power="no answer"
  curl -sSf -m 10 -H 'X-OpenStack-Ironic-API-Version: latest' "http://10.79.0.2:6385/v1/nodes/$node" |
    jq -r --arg bmc "$power" '"\(.provision_state) | \(.power_state) | BMC: \($bmc) | \(.last_error // "no error")"'
}
follow() { # follow STATE...: tells each change until the node is in one of the states. 1 where it failed instead
  local now before='' state
  while true; do
    now=$(says)
    if [[ $now != "$before" ]]; then told "$now"; before=$now; fi
    for state; do if [[ $now == "$state |"* ]]; then return; fi; done
    if [[ $now == "deploy failed |"* || $now == "error |"* ]]; then return 1; fi
    ((SECONDS - began < 3000)) || { echo "no end after 3000 s" >&2; return 1; }
    sleep 1
  done
}
loads_agent() { # until iPXE has the agent's kernel and asks for the rest, 340 MB
  until compose logs --since "$since" httpd 2>&1 | grep 'GET .*/deploy_kernel ' > /dev/null; do
    ((SECONDS - began < 600)) || { echo "the machine did not ask for the agent" >&2; return 1; }
    sleep 1
  done
  told "the machine loads the agent"
}
told() { echo "$((SECONDS - began)) s: $1"; }
out_for() { # out_for SECONDS KIND NAME: takes it away, and has parliament put it back by its own clock
  api "facts/$2" -d "{\"$2\": \"$3\", \"out\": true}" > /dev/null
  api schedule/add -d "{\"act\": \"facts-$2\", \"body\": {\"$2\": \"$3\", \"out\": false}, \"after\": \"$1s\"}" > /dev/null
}

power() {
  loads_agent
  told "power away for 10 s"
  out_for 10 enclosure $node
}
cable() {
  loads_agent
  told "cable out for 60 s"
  out_for 60 path $node-cable
}
hang() {
  follow deploying
  told "Redfish hangs for 3 minutes"
  api operator/surface-set -d '{"enclosures": ["'$node'"],
    "body": {"controller": "bmc", "surface": "redfish", "state": "stuck", "for": "3m"}}' > /dev/null
}
during_install() { # during_install FAULT
  # Ironic forgets the image of a machine that it takes back
  baremetal node set $node --boot-interface ipxe \
    --instance-info image_source="$IMAGES/debian.qcow2" --instance-info image_checksum="$IMAGES/debian.sha256"
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ) began=$SECONDS
  deploy $node
  follow "wait call-back"
  "$1"
  follow active "deploy failed" error
  if [[ $(says) == active* ]]; then is_itself 1; fi
  baremetal node undeploy $node --wait 1800
}

# the inspection saw this machine boot by virtual media, and Ironic marked its cards as not for the network
port=$(baremetal port list --node $node --fields uuid address -f json |
  jq -r --arg mac "$(inventory | jq -r '.[] | select(.name == "'$node'").bmcs[0].macs[0].mac | ascii_downcase')" \
    '.[] | select(.address == $mac) | .uuid')
baremetal node maintenance set $node # else Ironic refuses to change the card of a machine that is `available`
baremetal port set "$port" --pxe-enabled
baremetal node maintenance unset $node
step "power away for 10 s as the agent is loaded" during_install power
step "cable out for 60 s as the agent is loaded" during_install cable
step "Redfish hangs as the image is written" during_install hang
