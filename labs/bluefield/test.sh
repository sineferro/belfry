#!/usr/bin/env bash
# A server gives the BlueField in its slot a new system with bfb-install, and the card and its BMC new firmware. Then a push is
# cut off, and made again, and another card is put in. Ends with 0 only if each is seen where it lands: in the server, in the
# card's computer and at both BMCs
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"
DPU=172.30.0.11:10001 CARD_SERIAL=EXAMPLE-DPU-0001 CARD_MAC=02:00:00:0c:f9:60
FUNCTIONS=NetworkAdapters/NvidiaNetworkAdapter/NetworkDeviceFunctions

soon() { # soon SECONDS COMMAND...: until it is so
  local end=$((SECONDS + $1)); shift
  until "$@"; do
    ((SECONDS < end)) || { echo "still not so: $*" >&2; return 1; }
    sleep 1
  done
}
dpu() { curl -sSfk -m 30 -u "$BMC_USER:$BMC_PASSWORD" "https://$DPU/redfish/v1/$1" "${@:2}"; } # the card's BMC
card() { guest 1 "ssh -n card '$1'"; }     # in the card's computer, from the server
card_up() { GUEST_TIMEOUT=10 card true > /dev/null 2>&1; }
bmc_version() { dpu Managers/Bluefield_BMC | jq -r .FirmwareVersion; }
nic() { guest 1 'mstflint -d 01:00.0 q' | sed -n "s/^$1: *//p"; } # nic FIELD, as mstflint has it
misc() { guest 1 'echo DISPLAY_LEVEL 2 > /dev/rshim0/misc; cat /dev/rshim0/misc'; }
host_key() { card 'cat /etc/ssh/ssh_host_ed25519_key.pub'; } # each installation has another
arm() { dpu Systems/Bluefield | jq -r "$1"; }
linked() { [[ $(bmc 1 Systems/1/EthernetInterfaces/DPU1 | jq -r .LinkStatus) == LinkUp ]]; } # as the server's BMC has it
link() { [[ $(guest 1 'cat /sys/class/net/enp1s0np0/carrier') == "$1" ]]; } # of the network port that the server has of the card

prepared() { GUEST_TIMEOUT=900 guest 1 'cloud-init status --wait > /dev/null && test -e /dev/rshim0/misc && test -s belfry.bfb'; }
by_ipmi() { # the server's BMC by IPMI, and by that the server's console
  local ipmi=(ipmitool -I lanplus -H "$ADDRESS" -p 10001 -U "$BMC_USER" -P "$BMC_PASSWORD")
  "${ipmi[@]}" chassis status | grep '^System Power *: on$'
  "${ipmi[@]}" sdr | grep '^PSU1 Input *| .* Watts *| ok *$'
  local reader; sol 10001 20 > "$KEYS/console" & reader=$!
  soon 15 console_shown
  wait "$reader"
}
console_shown() {
  guest 1 'echo "a line of the server" > /dev/ttyS0'
  grep 'a line of the server' "$KEYS/console"
}
server() {
  guest 1 'lspci -d 15b3:'
  [[ $(guest 1 'lspci -d 15b3: | wc -l') == 2 ]]
  misc | grep -q '^DEV_INFO *BlueField-3'
}
card_is() { # card_is SERIAL MAC: at three places, the server, its BMC and the card's
  guest 1 'lspci -s 01:00.0 -vv' | grep -qF "Serial number: $1" &&
    [[ $(guest 1 'cat /sys/class/net/enp1s0np0/address') == "$2" ]] &&
    [[ $(bmc 1 Chassis/1/NetworkAdapters/DPU1 | jq -r .SerialNumber) == "$1" ]] &&
    [[ $(bmc 1 Chassis/1/NetworkAdapters/DPU1/NetworkDeviceFunctions/P1 | jq -r .Ethernet.MACAddress) == "$2" ]] &&
    [[ $(arm '.SerialNumber | sub(" +$"; "")') == "$1" ]] &&
    [[ $(dpu "Chassis/Card1/$FUNCTIONS/eth0f0" | jq -r .Ethernet.MACAddress) == "$2" ]] &&
    echo "the card is $1, $2"
}
look() { # look PATH [CURL OPTION...]: parliament's API by the token that may only read, and the status at the end
  curl -sSk -m 30 -w '\n%{http_code}\n' -H "Authorization: Bearer $(secret read-tokens)" "https://$ADDRESS:7443/v0/$1" "${@:2}"
}
reader() {
  [[ $(look 'operator/machine-identity-read?enclosure=dpu-1') == *"\"$CARD_SERIAL\""*200 ]]
  [[ $(look operator/machine-replace -d '{"enclosures": ["dpu-1"], "body": {"component": "card"}}') == *'"read-only"'*403 ]]
  card_is "$CARD_SERIAL" "$CARD_MAC"
}
first() {
  soon 300 card_up
  card 'cloud-init status --wait > /dev/null; hostname; uname -m'
  [[ $(card hostname) == first ]]
  [[ $(arm .BootProgress.LastState) == OSRunning ]]
  soon 60 linked
  soon 60 link 1
}
console() { # console NAME: a login at the console, which the server reads
  guest 1 "timeout 60 bash -c 'exec 3<> /dev/rshim0/console; printf \"\\r\" >&3; until [[ \$t == *\"$1 login:\"* ]]; do
    IFS= read -r -N 1 -t 5 c <&3 || printf \"\\r\" >&3; t+=\$c; done'"
}
push() { # push CONFIG: with what bfb-install said. It ends by itself, with 0 even if the installation failed
  local said
  said=$(GUEST_TIMEOUT=1800 guest 1 "bfb-install --bfb belfry.bfb --config $1 --rshim rshim0 2>&1 < /dev/null")
  echo "$said"
  [[ $said == *'Installation finished, warnings: 0. Rebooting...'* ]]
}
second() {
  local key seen; key=$(host_key)
  [[ $(bmc_version) == BF-23.10-4 && $(nic 'FW Version') == 32.99.1000 ]]
  # the link of the server goes with the card's system
  soon 60 link 0 & seen=$!
  push bf.cfg
  wait "$seen"
  soon 300 card_up
  card 'cloud-init status --wait > /dev/null; hostname'
  [[ $(card hostname) == second && $(host_key) != "$key" ]]
  soon 60 link 1
}
firmware() {
  # that of the card waits for a cold start, and the BMC has had its start
  [[ $(nic 'FW Version') == 32.99.2000 && $(nic 'FW Version(Running)') == 32.99.1000 ]]
  soon 60 bmc_new
  local boot; boot=$(card 'cat /proc/sys/kernel/random/boot_id')
  bmc 1 Systems/1/Actions/ComputerSystem.Reset --json '{"ResetType": "PowerCycle"}' > /dev/null
  soon 120 nic_new
  # the card's computer ran on
  soon 60 card_up
  [[ $(card 'cat /proc/sys/kernel/random/boot_id') == "$boot" ]]
}
bmc_new() { [[ $(bmc_version 2> /dev/null) == BF-99.99-1 ]]; }
nic_new() { [[ $(nic 'FW Version') == 32.99.2000 && -z $(nic 'FW Version(Running)') ]]; }
cut() { # the first 8 of the 25 MB, and no more
  local said
  said=$(guest 1 'head -c 8M belfry.bfb > part.bfb; bfb-install --bfb part.bfb --rshim rshim0 2>&1 < /dev/null')
  grep 'CRITICAL ERROR: the stream is refused: the stream ends before its last image does' <<< "$said"
  # it waits, with its power on
  if card_up; then echo "the card's computer runs" >&2; return 1; fi
  [[ $(arm .PowerState) == On ]]
}
again() {
  guest 1 "sed 's/^HOST_NAME=.*/HOST_NAME=third/' bf.cfg > again.cfg; echo WITH_NIC_FW_UPDATE=no UPDATE_BMC_FW=no >> again.cfg"
  push again.cfg
  soon 300 card_up
  [[ $(card 'cloud-init status --wait > /dev/null; hostname') == third ]]
}
swapped() { # another card, while the computers of both run. That of the card loses its power for it, and starts again
  local new=(EXAMPLE-DPU-0002 02:00:00:00:b7:02) server_boot card_boot
  server_boot=$(guest 1 'cat /proc/sys/kernel/random/boot_id')
  card_boot=$(card 'sync; cat /proc/sys/kernel/random/boot_id')
  api operator/machine-replace -d "{\"enclosures\": [\"dpu-1\"], \"body\": {\"component\": \"card\",
    \"serial\": \"${new[0]}\", \"identity\": {\"mac.P1\": \"${new[1]}\"}}}" | jq -e '.enclosures["dpu-1"].done' > /dev/null
  soon 120 card_is "${new[@]}"
  soon 300 card_up
  [[ $(card 'cat /proc/sys/kernel/random/boot_id') != "$card_boot" ]]
  [[ $(guest 1 'cat /proc/sys/kernel/random/boot_id') == "$server_boot" ]]
  soon 60 link 1
}

step boot prepared
step server server
step "the server's BMC by IPMI" by_ipmi
step "one card at three places" card_is "$CARD_SERIAL" "$CARD_MAC"
step "a token that may only read" reader
step first first
step console console first
step push second
step firmware firmware
step cut cut
step again again
step console-again console third
step "another card" swapped
echo "== all: $SECONDS s"
