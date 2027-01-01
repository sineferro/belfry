#!/usr/bin/env bash
# What Tinkerbell does when hardware fails while it writes a disk. After test.sh, as that makes the machines known to it.
# Ends with 0 only if each did what the README says, and if one can log in to the machine in the end
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
. "$LAB_DIR/tink.sh"

fact() { api "facts/$1" -d "$2" > /dev/null; }
sent() { # how often the image went to the first machine. nginx tells of a file once it is all sent
  compose logs --no-log-prefix files | grep -c '^10\.79\.0\.11 .*GET /image/debian\.raw\.gz' || true
}
writes() { # begins the installation of the first machine, and returns while its disk is written
  before=$(sent)
  begin r1-tray-01
  follow r1-tray-01 "RUNNING disk" 600
  # it says so while it still fetches the action. The disk is written once the machine has a connection to the image's server
  until fetches; do
    [[ $(state r1-tray-01) == "RUNNING disk" ]] || { echo "the workflow is at: $(state r1-tray-01)" >&2; return 1; }
  done
}
fetches() { compose exec -T files grep -qi ':0050 0B004F0A:[0-9A-F]* 01 ' /proc/net/tcp; } # 10.79.0.11 at port 80
unfinished() { # the fault came in time, and Tinkerbell has not noticed it
  [[ $(sent) == "$before" ]] || { echo "the image was all sent before the fault" >&2; return 1; }
  [[ $(state r1-tray-01) == "RUNNING disk" ]] || { echo "the workflow is at: $(state r1-tray-01)" >&2; return 1; }
}
ENDED='.status.conditions[]? | select(.status == "True" and .type != "Running") | .type'
ended_job() { kube get jobs.bmc.tinkerbell.org again-r1-tray-01 -o json | jq "[$ENDED] != []"; }
power() { bmc "$1" Systems/1 | jq -r .PowerState; }

power_cut() {
  writes
  fact feed '{"feed": "r1-feed", "on": false}'
  while bmc 1 "" > /dev/null 2>&1; do sleep 1; done
  unfinished
  fact feed '{"feed": "r1-feed", "on": true}'
  until_is 180 Off power 1
  until_is 180 Off power 2
  until_is 180 On power 3 # the switch, whose BMC is the third, starts by itself
  unfinished
  echo "the power is back, the switch is on, the machines are off, and the workflow waits: $(state r1-tray-01)"
}
boot_again() { # by hand, as nothing does it by itself: from the network again, by Tinkerbell's own way to a BMC
  local ended=''
  until [[ $ended == Completed ]]; do
    kube delete jobs.bmc.tinkerbell.org again-r1-tray-01 --ignore-not-found --cascade=foreground
    kube apply -f - << END
{"apiVersion": "bmc.tinkerbell.org/v1alpha1", "kind": "Job", "metadata": {"name": "again-r1-tray-01", "namespace": "tinkerbell"},
 "spec": {"machineRef": {"name": "r1-tray-01", "namespace": "tinkerbell"},
  "tasks": [{"bootDevice": {"device": "pxe", "efiBoot": true}}, {"powerAction": "on"}]}}
END
    until_is 300 true ended_job
    ended=$(kube get jobs.bmc.tinkerbell.org again-r1-tray-01 -o json | jq -r "$ENDED")
    [[ $ended == Completed ]] || may_retry r1-tray-01
  done
  follow r1-tray-01 SUCCESS 900
}
cable_out() {
  writes
  fact path '{"path": "r1-tray-01-cable", "out": true}'
  sleep 30 # how long the fault is, and not a wait for anything
  unfinished
  fact path '{"path": "r1-tray-01-cable", "out": false}'
  follow r1-tray-01 SUCCESS 900 && return
  # now and then the machine resets the connection to the image's server once the cable is back, and nothing tries again
  action_failed r1-tray-01 || return
  echo "the cable is back, and the action failed all the same: the workflow is begun again"
  begin r1-tray-01
  follow r1-tray-01 SUCCESS 900
}

step "the rack loses its power while the disk of r1-tray-01 is written" power_cut
step "r1-tray-01 is switched on" boot_again
step "log in to r1-tray-01" check 1
step "the cable of r1-tray-01 is out for 30 s while its disk is written" cable_out
step "log in to r1-tray-01" check 1
