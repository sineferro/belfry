# shellcheck shell=bash
# For test.sh and faults.sh: Tinkerbell by its objects in Kubernetes
MACHINES=(r1-tray-01 r1-tray-02)
kube() { compose exec -T k3s kubectl -n tinkerbell "$@"; }
until_is() { # until_is SECONDS WANT COMMAND...: runs it each second until it prints WANT
  local end=$((SECONDS + $1)) want=$2 got=; shift 2
  until got=$("$@" 2> /dev/null) && [[ $got == "$want" ]]; do
    ((SECONDS < end)) || { echo "it is '$got' and not '$want': $*" >&2; return 1; }
    sleep 1
  done
}
enroll() {
  inventory | jq --arg key "$(secret ssh.pub)" -f "$LAB_DIR/hardware.jq" | kube apply -f -
  kube apply -f - < "$LAB_DIR/template.yaml"
  kube wait --for=condition=Contactable --timeout=300s "${MACHINES[@]/#/machine.bmc.tinkerbell.org/}"
}
begin() { # begin MACHINE: a new workflow, which installs it
  local mac
  kube delete workflow "$1" --ignore-not-found --cascade=foreground # with its jobs, whose names the next one takes again
  mac=$(kube get hardware "$1" -o jsonpath='{.spec.interfaces[0].dhcp.mac}')
  sed "s/MACHINE/$1/; s/MAC/$mac/" "$LAB_DIR/workflow.yaml" | kube apply -f -
}
state() { kube get workflow "$1" -o json | jq -r '"\(.status.state // "-") \(.status.currentState.actionName // "-")"'; }
action_failed() { # action_failed MACHINE: whether it is an action on the machine that failed, and not a job for its BMC
  kube get workflow "$1" -o json | jq -e 'any(.status.tasks[]?.actions[]?; .state == "FAILED")' > /dev/null
}
declare -A tries=()
may_retry() { # may_retry MACHINE: says why the job for its BMC failed, and whether to begin again, which is up to three times
  local end=$((SECONDS + 15)) said=
  while [[ -z $said ]] && ((SECONDS < end)); do # a workflow can fail before its job says why
    said=$(kube get jobs.bmc.tinkerbell.org -o json | jq -r --arg of "-$1" '.items[] | select(.metadata.name | endswith($of))
      | .status.conditions[]? | select(.type == "Failed") | .message // empty') || return
    [[ -n $said ]] || sleep 1
  done
  echo "$1: ${said:-its workflow failed, and no job of its BMC says why}"
  tries[$1]=$((${tries[$1]:-0} + 1))
  ((tries[$1] <= 3)) || return
  echo "$1: so it begins again, retry ${tries[$1]} of 3"
}
follow() { # follow MACHINE WANT SECONDS: tells each state of the workflow until it begins with WANT, and fails with it
  local now='' last='' from=$SECONDS
  while [[ $now != "$2"* ]]; do
    ((SECONDS - from < $3)) || { echo "$1 did not come to $2 in $3 s" >&2; return 1; }
    sleep 1
    now=$(state "$1")
    [[ $now == "$last" ]] || echo "$1 +$((SECONDS - from)) s: $now"
    last=$now
    case $now in
      FAILED*)
        if action_failed "$1" || ! may_retry "$1"; then return 1; fi
        begin "$1" ;;
      TIMEOUT*) return 1 ;;
    esac
  done
}
check() { # check N: machine N runs what was installed, from its first disk, by the name that Tinkerbell gave it
  local got
  # shellcheck disable=SC2016  # it is the machine that expands it
  got=$(guest "$1" 'cloud-init status --wait > /dev/null; . /etc/os-release
    [ "$(findmnt -no SOURCE /)" = "$(readlink -f /dev/disk/by-path/pci-0000:00:11.0-nvme-1-part1)" ] && disk=first
    echo "$(hostname) $ID ${disk:-other} disk"')
  echo "$got"
  [[ $got == "${MACHINES[$1 - 1]} debian first disk" ]]
}
