# shellcheck shell=bash
# For test.sh and faults.sh: Warewulf by its own command line
MACHINES=(r1-tray-01 r1-tray-02)
wwctl() { compose exec -T warewulf wwctl "$@" < /dev/null; }
until_is() { # until_is SECONDS WANT COMMAND...: runs it each second until it prints WANT
  local end=$((SECONDS + $1)) want=$2 got=; shift 2
  until got=$("$@" 2> /dev/null) && [[ $got == "$want" ]]; do
    ((SECONDS < end)) || { echo "it is '$got' and not '$want': $*" >&2; return 1; }
    sleep 1
  done
}
power() { # power on|cycle|... MACHINE: tried for a minute, as the BMC refuses it while the machine is still on its way on or off
  local end=$((SECONDS + 60))
  until wwctl power "$@"; do
    ((SECONDS < end)) || return 1
    sleep 1
  done
}
# what Warewulf has sent last to the machine: ipxe, kernel, image, system, and runtime, which a running one asks for each minute
stage() { curl -sSf -m 5 "http://172.30.0.2:9873/status" | jq -r --arg name "$1" '.nodes[$name].stage // "-"'; }
boot_id() { GUEST_TIMEOUT=${2:-300} guest "$1" 'cat /proc/sys/kernel/random/boot_id'; }
restarted() { # restarted N BOOT_ID SECONDS: waits until machine N has started anew
  local end=$((SECONDS + $3))
  until [[ $(boot_id "$1" 0 2> /dev/null || echo "$2") != "$2" ]]; do
    ((SECONDS < end)) || { echo "machine $1 has not started again in $3 s" >&2; return 1; }
  done
}
check() { # check N RELEASE: machine N is itself, runs that Debian, and has it in memory
  local got want
  # shellcheck disable=SC2016  # it is the machine that expands it
  got=$(guest "$1" 'systemctl is-system-running --wait > /dev/null
    . /etc/os-release; echo "$(hostname) $(cat /sys/class/dmi/id/product_serial) $ID $VERSION_ID" \
      "root on $(findmnt -no FSTYPE /), $(lsblk -no MOUNTPOINTS | grep -c .) disks in use"')
  echo "$got"
  want="${MACHINES[$1 - 1]} $(bmc "$1" Systems/1 | jq -r .SerialNumber) debian $2 root on rootfs, 0 disks in use"
  [[ $got == "$want" ]] || { echo "and not: $want" >&2; return 1; }
}
