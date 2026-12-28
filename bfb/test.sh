#!/usr/bin/env bash
# Tests what the installer does by itself, without a machine. Each command that would touch one is a function here. build.sh runs
# this by busybox too, which is what the installer has. So nothing is in it that bash alone knows
# shellcheck shell=busybox
# shellcheck disable=SC2329 # what holds, fails and the installer call
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT
for d in t dev nets pci ports; do mkdir "$work/$d"; done
echo 0 > "$work/clock"
export CONFIG=$work/bf.cfg SYSTEM=$work/system.env T=$work/t DEV=$work/dev
export NETS=$work/nets PCI=$work/pci PORTS=$work/ports
printf 'IMAGE_URL=%s\nIMAGE_SHA512=none\n' "$work/system.tar.xz" > "$SYSTEM"
# shellcheck source-path=SCRIPTDIR
. initramfs/install.sh
bad=0 held=0
ok() { held=$((held + 1)); }
no() { echo "BAD  $1" >&2; bad=1; }
# holds NAME COMMAND, and fails NAME COMMAND for one that has to end with another code than 0. A command that is only a look at
# what was said leaves that as it is
holds() { local n=$1; shift; if "$@" > "$work/now" 2>&1; then ok "$n"; else no "$n"; cat "$work/now" >&2; fi; keep "$1"; }
fails() { local n=$1; shift; if "$@" > "$work/now" 2>&1; then no "$n"; cat "$work/now" >&2; else ok "$n"; fi; keep "$1"; }
keep() { case $1 in '[' | said | silent | reset | grep | cmp) ;; *) mv "$work/now" "$work/out" ;; esac; }
said() { grep -q -- "$1" "$work/out"; }
silent() { ! said "$1"; }
# time is what somebody slept
now() { cat "$work/clock"; }
sleep() { echo $(($(now) + $1)) > "$work/clock"; }

# ---- bf.cfg
echo 'BMC_REBOOT=yes; device="/dev/a disk"' > "$CONFIG"
holds "bf.cfg is read" settings
holds "what it sets is taken, and the rest has a default" \
  [ "$BMC_REBOOT,$device,$UPDATE_DPU_OS,$BMC_USER" = 'yes,/dev/a disk,yes,root' ]
for text in 'if true; then' 'exit 0' 'nothing-of-this-name || exit 1'; do
  echo "$text" > "$CONFIG"
  fails "bf.cfg with '$text' stops the installer" settings
done
rm "$CONFIG"
holds "without bf.cfg the defaults are taken" settings
while IFS='|' read -r name value; do
  echo "$name='$value'" > "$CONFIG"
  fails "$name='$value' stops the installer" settings
  case $reason in "$name has to be "*) ok ;; *) no "and is not the reason: $reason" ;; esac
done << 'END'
BMC_IP_TIMEOUT|
BMC_IP_TIMEOUT|10m
BMC_TASK_TIMEOUT|08
BMC_TASK_TIMEOUT|-1
BMC_TASK_TIMEOUT|1800000
CONSOLES|ttyAMA0 $(id)
CONSOLES|hvc0"
CONSOLES|a\b
CONSOLES|*
NET_RSHIM_MAC|02:00:00:00:a2
NET_RSHIM_MAC|02-00-00-00-a2-f0
NET_RSHIM_MAC|02:00:00:00:a2:g0
END
echo 'BMC_IP_TIMEOUT=0 BMC_TASK_TIMEOUT=999999 CONSOLES="ttyAMA0,115200n8 uart8250,mmio32,0xfe215040 hvc0"
NET_RSHIM_MAC=02:00:00:00:A2:F0' > "$CONFIG"
holds "what is right is taken" settings
holds "and an address as the kernel writes it" [ "$NET_RSHIM_MAC" = 02:00:00:00:a2:f0 ]
rm "$CONFIG"
holds "and the defaults once more" settings
holds "and BMC_REBOOT is no again" [ "$BMC_REBOOT" = no ]

# ---- the log
mkdir "$PORTS/vport1p1" "$PORTS/vport1p2"
echo other > "$PORTS/vport1p1/name"
echo log > "$PORTS/vport1p2/name"
: > "$DEV/vport1p1"
: > "$DEV/vport1p2"
holds "a line is said" say "it's one"
holds "it is at the port with the name" [ "$(cat "$DEV/vport1p2")" = "INFO it's one" ]
holds "and at no other" [ ! -s "$DEV/vport1p1" ]
holds "and at the console" said "INFO it's one"
rm "$DEV/vport1p2"
mkfifo "$DEV/vport1p2"
holds "a port that nobody reads does not stop the installer" say two
rm "$PORTS/vport1p2/name"
holds "without a port a line is said" say three
holds "at the console" said "INFO three"
# the words that end bfb-install 2.2.2, whatever their case. Only the last lines have one
holds "no step has a word that ends bfb-install" \
  [ -z "$(grep -E '(say|warn) "' initramfs/install.sh | grep -iE "$ENDS")" ]
holds "both last lines have one" [ "$(grep -E 'last "' initramfs/install.sh | grep -ciE "$ENDS")" = 2 ]
echo "Update finished: Linux Up" > "$T/why"
holds "and a tool's own words lose them" [ "$(why)" = "Update (...): (...)" ]

# ---- a file. This curl takes a byte more each time, and says so by the code of a connection that ended, but for the last
curl() {
  local at=0 out='' a=''
  while [ $# != 0 ]; do
    [ "$1" != -o ] || out=$2
    a=$1
    shift
  done
  [ ! -e "$out" ] || at=$(stat -c %s "$out")
  echo "$at" >> "$work/tries"
  case $a in
    */broken) echo "curl: (22) gone" >&2; return 22 ;;
    */whole) [ "$at" = 0 ] || return 33 ;;
  esac
  printf %s "$text" | tail -c "+$((at + 1))" | head -c 1 >> "$out"
  [ $((at + 1)) = "${#text}" ] || return 18
}
text=four
holds "a file is fetched, however often the connection ends" fetch http://x/parts part
holds "all of it, once" [ "$(cat "$file")" = four ]
: > "$work/tries"
fails "one that never comes is given up" fetch http://x/broken none
holds "after five times" [ "$(wc -l < "$work/tries")" = 5 ]
holds "with the reason" [ "$(why)" = "curl: (22) gone" ]
fails "from a server that cannot go on, all is asked for again" fetch http://x/whole whole
holds "from its start" [ "$(stat -c %s "$T/whole")" = 1 ]
echo own > "$work/own"
holds "a file of the BFB is taken as it is" fetch "$work/own" other
holds "where it is" [ "$file" = "$work/own" ]
fails "one that the BFB has not is told" fetch "$work/none" other
holds "by its name" [ "$(why)" = "there is no $work/none" ]

# ---- the system
head -c 3000000 /dev/urandom > "$work/disk.raw"
truncate -s 8M "$work/disk.raw" # with a hole, as Debian's
printf end >> "$work/disk.raw"
/bin/tar -C "$work" --sparse -cJf "$work/system.tar.xz" disk.raw
head -c 8388611 /dev/zero | tr '\0' x > "$work/disk"
holds "an image is written" write "$work/system.tar.xz" "$work/disk"
holds "with its holes" cmp "$work/disk" "$work/disk.raw"
head -c 1000000 "$work/system.tar.xz" > "$work/half"
fails "a damaged image is no system" write "$work/half" "$work/disk"
fails "a disk that is full is told" write "$work/system.tar.xz" /dev/full
holds "as the reason" grep -q 'No space' "$T/why"

device=$work/disk.raw SSH_KEY=k
fails "a file is no disk" install_system
holds "and that is the reason" [ "$reason" = "$device is no disk" ]
is_disk() { :; }
IMAGE_URL=$work/system.tar.xz IMAGE_SHA512=0
cp "$work/disk.raw" "$work/before"
fails "an image with another sum is refused" install_system
holds "and that is the reason" [ "$reason" = "the system has not the sum IMAGE_SHA512" ]
holds "and the disk is as it was" cmp "$device" "$work/before"
IMAGE_URL=$work/half IMAGE_SHA512=$(sha512sum "$work/half" | cut -d ' ' -f 1)
fails "an image that cannot be written whole is no system" install_system
case $reason in "the system is not written: "?*) ok ;; *) no "and that is not the reason: $reason" ;; esac
holds "and the start of the disk is cleared" cmp -n 1048576 "$device" /dev/zero
( # what comes after the writing
  warnings=0
  write() { :; }
  for f in mount_system seed consoles umount sync; do eval "$f() { :; }"; done
  bfb_modify_os() { echo "mine was called"; }
  holds "bf.cfg's own function is called" install_system
  holds "once" [ "$(grep -c 'mine was called' "$work/out")" = 1 ]
  bfb_modify_os() { echo "mine is wrong" >&2; exit 3; }
  holds "one that fails, or exits, does not stop the installer" install_system
  holds "and is a warning with its reason" said "Warning: bfb_modify_os failed: mine is wrong"
  holds "and the rest is done" said "INFO The system is installed"
  echo "$held" > "$work/held"
  exit $bad
) || bad=1
held=$(cat "$work/held")

net() { mkdir -p "$NETS/$1/device"; echo "$2" > "$NETS/$1/address"; echo "$3" > "$NETS/$1/device/vendor"; }
net eth0 02:00:00:00:00:01 0x1af4
net eth1 02:00:00:00:00:02 0x1af4
net eth2 02:00:00:00:00:03 0x15b3
mkdir -p "$NETS/lo" "$work/root/boot/grub"
tmfifo=02:00:00:00:00:02 SSH_KEY="ssh-ed25519 AAAA it's \"me\"" HOST_NAME=card debian_PASSWORD=''
holds "the seed of cloud-init is written" seed "$work/root"
s=$work/root/var/lib/cloud/seed/nocloud
user() { sed 1d "$s/user-data" | jq -e "$1"; }
holds "with the key, whatever is in it" [ "$(sed 1d "$s/user-data" | jq -r '.ssh_authorized_keys[0]')" = "$SSH_KEY" ]
fails "and without a password" user .chpasswd
holds "it begins as cloud-init wants" [ "$(head -n 1 "$s/user-data")" = '#cloud-config' ]
holds "with the name" jq -e '."local-hostname" == "card"' "$s/meta-data"
net_is() { jq -e "$1" "$s/network-config"; }
holds "the network with the server has its address" \
  net_is '.ethernets.tmfifo_net0 | .match.macaddress == "02:00:00:00:00:02" and .addresses == ["192.168.100.2/30"]'
holds "the other one asks for its address" net_is '.ethernets.eth0.dhcp4'
holds "the card's functions are left alone" net_is '.ethernets | length == 2'
holds "cloud-init looks nowhere else" grep -qx 'datasource_list: \[NoCloud\]' "$work/root/etc/cloud/cloud.cfg.d/99-bfb.cfg"
# shellcheck disable=SC2016 # a hash as in /etc/shadow
SSH_KEY='' debian_PASSWORD='$6$a$b'
holds "a seed with a password alone" seed "$work/root"
# shellcheck disable=SC2016
holds "has it" user '.chpasswd.users[0].password == "$6$a$b" and .ssh_authorized_keys == null'

printf 'linux_x\n\tlinux\t/boot/vmlinuz ro\n\tinitrd /boot/i\n' > "$work/root/boot/grub/grub.cfg"
printf 'linux_x\n\tlinux\t/boot/vmlinuz ro console=ttyAMA0 console=hvc0\n\tinitrd /boot/i\n' > "$work/grub.cfg"
CONSOLES="ttyAMA0 hvc0"
holds "the consoles are set" consoles "$work/root"
holds "in the kernel's line alone" cmp "$work/root/boot/grub/grub.cfg" "$work/grub.cfg"
# shellcheck disable=SC1091 # it was just written
holds "and for the next update-grub" \
  [ "$(GRUB_CMDLINE_LINUX=quiet; . "$work/root/etc/default/grub.d/90-bfb.cfg"; echo "$GRUB_CMDLINE_LINUX")" = \
    "quiet console=ttyAMA0 console=hvc0" ]
# shellcheck disable=SC1003 # it is a backslash
CONSOLES='a,1/&|\1' text='console=a,1/&|\1'
holds "whatever is in their names" consoles "$work/root"
holds "it is in the kernel's line" grep -qF " $text" "$work/root/boot/grub/grub.cfg"

# ---- the network
ip() { echo "$*" >> "$work/ip"; }
udhcpc() { :; }
warnings=0 NET_RSHIM_MAC=02:00:00:00:00:02
: > "$work/ip"
holds "the port with NET_RSHIM_MAC is taken" network
holds "and gets the address of the network with the server" grep -qx "addr add 192.168.100.2/30 dev eth1" "$work/ip"
holds "with no warning" silent Warning
NET_RSHIM_MAC=02:00:00:00:00:09
holds "an address that no port has does not stop the installer" network
holds "and is a warning" said "Warning: No network port has the address NET_RSHIM_MAC"

# ---- the network card
warnings=0
echo image > "$work/nic.bin"
NIC_FW_FILE=''
mstflint() { echo "$*" > "$work/burned"; printf '%s\r%s\n' '-I- 1%' '-E- of the tool'; return "$burns"; }
burns=0
holds "without a file the card is left alone" nic_firmware
holds "and that is no warning" silent Warning
NIC_FW_FILE=$work/nic.bin
holds "a card that is not there does not stop the installer" nic_firmware
holds "and is a warning" said "Warning: .*is not there"
while read -r at vendor; do
  mkdir "$PCI/$at"
  echo "$vendor" > "$PCI/$at/vendor"
  echo 0x020000 > "$PCI/$at/class"
done << END
0000:00:01.0 0x1af4
0000:01:00.0 0x15b3
0000:02:00.0 0x1af4
END
holds "a card is burned" nic_firmware
holds "it, and no other" grep -q -- "-d 0000:01:00.0 -i $work/nic.bin burn" "$work/burned"
holds "with no warning" silent Warning
burns=1
holds "a burn that fails does not stop the installer" nic_firmware
holds "and is a warning with the tool's reason" said "Warning: .*: -E- of the tool"
NIC_FW_FILE=$work/none
holds "a file that is not there does not stop the installer" nic_firmware
holds "and is a warning" said "Warning: NIC_FW_FILE cannot be read"

# ---- the BMC. What it answers is in a file for each method and last part of a path, with .headers in one more. $work/line has
# what it is from which second on: away, hung, gone for one that knows the task no more, or a state of the task. Its version is
# $before until it was away once, and then $after
curl() {
  local method=GET url='' max='' headers='' at is='' version=$before from state
  while [ $# != 0 ]; do
    case $1 in
      -X) method=$2 ;;
      -d) method=POST ;;
      --max-time) max=$2 ;;
      -D) headers=$2 ;;
      https://*) url=$1 ;;
    esac
    shift
  done
  echo "$method $url $max" >> "$work/asked"
  at=$(now)
  while read -r from state; do
    [ "$from" -le "$at" ] || break
    is=$state
    case $is in away | hung) version=$after ;; esac
  done < "$work/line"
  case $is in
    away) echo "curl: (7) Failed to connect" >&2; return 7 ;;
    hung) sleep "$max"; echo "curl: (28) Operation timed out after ${max}000 milliseconds" >&2; return 28 ;;
  esac
  case ${url##*/} in
    7) if [ "$is" != gone ]; then echo "{\"TaskState\": \"$is\"}"; return 0; fi ;;
    m) if [ -n "$version" ]; then echo "{\"FirmwareVersion\": \"$version\"}"; return 0; fi ;;
  esac
  url=$answers/$method-${url##*/}
  if [ -e "$url" ]; then
    cat "$url"
    [ -z "$headers" ] || cat "$url.headers" > "$headers" 2> /dev/null || true
  else
    echo "curl: (22) The requested URL returned error: ${refuses:-404}" >&2
    return 22
  fi
}
# bmc_is [SECOND STATE]...: a new one, whose clock begins at 0
bmc_is() {
  : > "$work/asked"
  : > "$work/line"
  echo 0 > "$work/clock"
  while [ $# != 0 ]; do echo "$1 $2" >> "$work/line"; shift 2; done
  answers=$(mktemp -d "$work/bmc.XXXXXX")
  echo '{"HttpPushUri": "/redfish/v1/UpdateService/update"}' > "$answers/GET-UpdateService"
  echo '{"@odata.id": "/redfish/v1/Tasks/7"}' > "$answers/POST-update"
  printf 'HTTP/1.1 202 Accepted\r\n' > "$answers/POST-update.headers"
  echo '{"Members": [{"@odata.id": "/redfish/v1/Managers/m"}]}' > "$answers/GET-Managers"
  echo '{}' > "$answers/POST-Manager.Reset"
}
reset() { grep -q '^POST https://bmc:1/redfish/v1/Managers/m/Actions/Manager.Reset ' "$work/asked"; }
BMC_FW_FILE='' BMC_USER=root BMC_PASSWORD=secret BMC_ADDRESS=bmc:1 BMC_IP_TIMEOUT=100 BMC_TASK_TIMEOUT=300 BMC_REBOOT=no
before=v1 after=v2
bmc_is 0 Completed
holds "without a file the BMC is left alone" bmc_firmware
holds "it is not asked" [ ! -s "$work/asked" ]
BMC_FW_FILE=$work/nic.bin
bmc_is 0 Running 4 Completed
holds "the BMC is updated" bmc_firmware
holds "with no warning" silent Warning
holds "by its address" grep -q '^POST https://bmc:1/redfish/v1/UpdateService/update ' "$work/asked"
fails "and is not started again" reset
holds "which is said" said "in use after the BMC's next start"
BMC_REBOOT=yes
bmc_is 0 Running 4 Completed
holds "with BMC_REBOOT it is updated too" bmc_firmware
holds "with no warning" silent Warning
holds "and started again" reset
holds "but not before it had the time to do that by itself" [ "$(now)" -ge 49 ]
holds "the file has 15 minutes for its way" grep -q '^POST .*/update 900$' "$work/asked"
fails "and each other question 30 seconds" grep -vE '/update 900$| 30$' "$work/asked"
bmc_is 0 Completed
rm "$answers/POST-Manager.Reset"
holds "a BMC that does not start again does not stop the installer" bmc_firmware
holds "and is a warning" said "Warning: The BMC did not start again"
while read -r state words; do
  bmc_is 0 "$state"
  holds "a task that ends in $state does not stop the installer" bmc_firmware
  holds "and is a warning that says so" said "Warning: The BMC's update $words"
  fails "the BMC is not started again then" reset
done << END
Exception failed: its task is Exception
Running did not come to its end
END

# A BMC that starts again by itself. Its version decides
while IFS='|' read -r name before after line words; do
  # shellcheck disable=SC2086 # words
  bmc_is $line
  holds "$name: the installer goes on" bmc_firmware
  holds "$name: '$words'" said "INFO $words"
  fails "$name: it is not started once more" reset
done << 'END'
in the midst of its task|v1|v2|0 Running 2 away 60 gone|The BMC started again .* another version: v2, and before v1
15 seconds after its task, as a real one|v1|v2|0 Running 2 Completed 17 away 115 gone|The BMC started again .*: v2, and before v1
at the last moment, and hung|v1|v2|0 Completed 44 hung 200 gone|The BMC started again .* another version: v2, and before v1
and knows its task still|v1|v2|0 Completed 10 away 60 Completed|The BMC started again .* another version: v2, and before v1
with the version of before|v1|v1|0 Completed 10 away 60 gone|Warning: .* the version of before, v1
that told no version before||v2|0 Completed 10 away 60 gone|Warning: .* with the version v2. It told none before
that tells no version after it|v1||0 Completed 10 away 60 gone|Warning: .* tells no version
and stays away|v1|v2|0 Completed 10 away|Warning: The BMC took its firmware, went away and did not come back
and stays away in the midst of its task|v1|v2|0 Running 10 away|Warning: The BMC's update did not come to its end
whose task is gone though it was never away|v1|v2|0 Running 10 gone|Warning: The BMC's update did not come to its end
END
before=v1 after=v1
while IFS='|' read -r name line; do
  # shellcheck disable=SC2086
  bmc_is $line
  holds "$name: the BMC is updated" bmc_firmware
  holds "$name: with no warning" silent Warning
  holds "$name: and started again" reset
done << 'END'
silent for a moment before the end of the task|0 Running 2 away 6 Running 10 Completed
silent for a moment after it|0 Completed 10 away 14 Completed
forgets a task that is over|0 Completed 10 gone
END

# What the push is answered with
while IFS='|' read -r name body header; do
  bmc_is 0 Completed
  printf '%s' "$body" > "$answers/POST-update"
  printf 'HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 202 Accepted\r\n%s\r\n\r\n' "$header" > "$answers/POST-update.headers"
  holds "$name: the installer goes on" bmc_firmware
  holds "$name: the task is found" grep -q '^GET https://bmc:1/redfish/v1/Tasks/7 ' "$work/asked"
  holds "$name: with no warning" silent Warning
done << 'END'
an empty answer with a path as Location||Location: /redfish/v1/Tasks/7
one with a whole URL, in small letters|{}|location: https://bmc.example:1/redfish/v1/Tasks/7
one that is no JSON|<html>|Location: /redfish/v1/Tasks/7
END
bmc_is 0 Completed
echo '<html>' > "$answers/POST-update"
holds "an answer that names no task does not stop the installer" bmc_firmware
holds "and is a warning" said "Warning: The BMC took the file and named no task"
holds "at once" [ "$(now)" = 0 ]
holds "with no word of jq's" silent "jq:"
fails "and the BMC is not started again" reset

bmc_is 0 Completed
rm "$answers/POST-update"
holds "a file that is refused does not stop the installer" bmc_firmware
holds "and is a warning" said "Warning: The BMC did not take its firmware"
bmc_is 0 Completed
echo '{}' > "$answers/GET-UpdateService"
holds "a BMC that takes no file does not stop the installer" bmc_firmware
holds "and is a warning" said "Warning: .*it takes no file"
bmc_is 0 Completed
rm "$answers/GET-UpdateService"
holds "a BMC that does not answer in time does not stop the installer" bmc_firmware
holds "and is a warning" said "Warning: The BMC is not updated: .*error: 404"
bmc_is 0 hung
holds "one that takes the question and hangs does not either" bmc_firmware
holds "and is a warning" said "Warning: The BMC is not updated: .*timed out"
holds "soon after its time" [ "$(now)" -le 140 ]
bmc_is 0 Completed
rm "$answers/GET-UpdateService"
refuses=401
holds "a login that is refused does not stop the installer" bmc_firmware
holds "is a warning" said "Warning: .*error: 401"
holds "and is not tried again" [ "$(wc -l < "$work/asked")" -eq 1 ]
BMC_PASSWORD=''
holds "without a password the BMC is not updated" bmc_firmware
holds "and that is a warning" said "Warning: .*BMC_PASSWORD is missing"

# ---- the switches
network() { :; }
install_system() { echo did-system; return "$installs"; }
nic_firmware() { echo did-nic; }
bmc_firmware() { echo did-bmc; }
installs=0
does() { grep -o 'did-[a-z]*' "$work/out" | tr '\n' ' ' | sed 's/ $//'; }
holds "all is done by default" run
holds "in this order" [ "$(does)" = "did-system did-nic did-bmc" ]
while read -r switch left; do
  echo "$switch=no" > "$CONFIG"
  holds "with $switch=no it runs" run
  holds "and does the rest" [ "$(does)" = "$left" ]
done << END
UPDATE_DPU_OS did-nic did-bmc
WITH_NIC_FW_UPDATE did-system did-bmc
UPDATE_BMC_FW did-system did-nic
END
rm "$CONFIG"
installs=1
fails "without a system the installer stops" run
holds "and does nothing more" [ "$(does)" = did-system ]

# ---- the installer as a program, by the shell that runs this. bash finds this sleep, and busybox its own
printf '#!/bin/sh\n' > "$work/sleep"
chmod 755 "$work/sleep"
shell=$(readlink "/proc/$$/exe")
case $shell in *busybox*) shell="$shell sh" ;; esac
echo BMC_TASK_TIMEOUT=30m > "$CONFIG"
# shellcheck disable=SC2086 # two words
fails "a setting that is wrong ends it" env PATH="$work:$PATH" $shell initramfs/install.sh
holds "with a last line at which bfb-install ends" \
  [ "$(tail -n 1 "$work/out" | grep -cE "^INFO CRITICAL ERROR: BMC_TASK_TIMEOUT has to be a number of seconds")" = 1 ]
echo "the BFB's installer, by ${shell##*/}: $held checks held"
exit $bad
