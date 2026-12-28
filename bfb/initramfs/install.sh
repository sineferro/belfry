#!/bin/busybox sh
# Installs a system on the disk of the card's computer, and new firmware on the card and its BMC, as /etc/bf.cfg says. It ends
# with 0 if the computer is to be started again. Whatever fails is a warning, but for the system: without that it ends with 1
export PATH="${PATH:-/bin:/sbin}"

# Where things are. The test has them elsewhere
CONFIG=${CONFIG:-/etc/bf.cfg} SYSTEM=${SYSTEM:-/etc/system.env} T=${T:-/tmp} DEV=${DEV:-/dev}
NETS=${NETS:-/sys/class/net} PCI=${PCI:-/sys/bus/pci/devices} PORTS=${PORTS:-/sys/class/virtio-ports}

settings() {
  # As in NVIDIA's documentation of bf.cfg. The defaults are the same
  UPDATE_DPU_OS=yes WITH_NIC_FW_UPDATE=yes UPDATE_BMC_FW=yes BMC_REBOOT=no
  BMC_USER=root BMC_PASSWORD='' BMC_IP_TIMEOUT=600 BMC_TASK_TIMEOUT=1800
  device='' NET_RSHIM_MAC=''
  # Ours. A FILE is a path in the initramfs, such as /files/NAME, or a URL
  SSH_KEY='' debian_PASSWORD='' HOST_NAME=bluefield CONSOLES="ttyAMA0 hvc0"
  NIC_FW_FILE='' BMC_FW_FILE='' BMC_ADDRESS=''
  LOG_PORT=log
  # shellcheck source=/dev/null
  . "$SYSTEM"
  [ -e "$CONFIG" ] || return 0
  # a mistake in the file, or an exit, would end this shell, so another one has to come to its end first
  [ "$(sh -c '. "$1" > /dev/null; echo read' sh "$CONFIG" 2> "$T/why")" = read ] ||
    { fail "bf.cfg cannot be read: $(why)"; return 1; }
  # shellcheck source=/dev/null
  . "$CONFIG"
  check_settings
}

# Before the disk is touched, as an error in arithmetic would end this shell in the midst, without a last line
check_settings() {
  local n
  for n in "BMC_IP_TIMEOUT=$BMC_IP_TIMEOUT" "BMC_TASK_TIMEOUT=$BMC_TASK_TIMEOUT"; do
    # a number that begins with 0 is octal
    case ${n#*=} in '' | *[!0-9]* | 0?* | ???????*) fail "${n%%=*} has to be a number of seconds, such as 600"; return 1 ;; esac
  done
  case $CONSOLES in
    *[!A-Za-z0-9,.:/_\ -]*) fail "CONSOLES has to be names as the kernel takes them, such as ttyAMA0,115200 hvc0"; return 1 ;;
  esac
  # as the kernel writes them
  NET_RSHIM_MAC=$(printf %s "$NET_RSHIM_MAC" | tr A-F a-f)
  n='[0-9a-f][0-9a-f]'
  # shellcheck disable=SC2254 # it is a pattern
  case $NET_RSHIM_MAC in
    '' | $n:$n:$n:$n:$n:$n) ;;
    *) fail "NET_RSHIM_MAC has to be a MAC address, such as 02:00:00:00:a2:f0"; return 1 ;;
  esac
}

# ---- the log

# The port by which the card shows a line at the server. There is no udev here, which would name it
port() {
  local n
  for n in "$PORTS"/*/name; do
    [ "$(cat "$n" 2> /dev/null)" = "$LOG_PORT" ] || continue
    n=${n%/name}
    echo "$DEV/${n##*/}"
    return 0
  done
  return 1
}

# say TEXT. A port that nobody listens at holds its writer up
say() {
  local p
  echo "INFO $1"
  p=$(port) || return 0
  # shellcheck disable=SC2016 # it is for the other shell to expand
  timeout 5 sh -c 'printf "%s\n" "$1" > "$2"' sh "INFO $1" "$p" 2> /dev/null || true
}

# Not with the level WARN or ERR: bfb-install shows the log from its first line of INFO on, and clears it then, so such a line is
# lost where it comes first
warn() { warnings=$((warnings + 1)); say "Warning: $1"; }
fail() { reason=$1; }
# why: the first line of what a tool said, without the words at which bfb-install 2.2.2 ends
ENDS='Rebooting\.\.\.|finished|DPU is ready|Linux up|CRITICAL ERROR|In Enhanced NIC mode'
why() { grep -m 1 . "$T/why" | cut -c 1-160 | sed -E "s/$ENDS/(...)/gI"; }

# last TEXT. The server's script looks for some words, and the log may be cleared while it does
last() {
  local n
  for n in 1 2 3; do say "$1"; sleep 2; done
}

# ---- the network

network() {
  local i n
  for i in "$NETS"/*; do
    [ -e "$i/device" ] || continue
    n=${i##*/}
    ip link set "$n" up
    [ "$(cat "$i/address")" != "$NET_RSHIM_MAC" ] || continue
    udhcpc -i "$n" -n -q -t 5 -T 2 -s /lease.sh > /dev/null 2>&1 &
  done
  wait
  # the network with the server has no DHCP, and by custom these addresses
  tmfifo=''
  for i in "$NETS"/*; do
    n=${i##*/}
    [ -e "$i/device" ] && [ ! -e "/run/lease.$n" ] || continue
    if [ -z "$NET_RSHIM_MAC" ] || [ "$(cat "$i/address")" = "$NET_RSHIM_MAC" ]; then
      tmfifo=$(cat "$i/address")
      ip addr add 192.168.100.2/30 dev "$n"
      break
    fi
  done
  [ -n "$tmfifo" ] || [ -z "$NET_RSHIM_MAC" ] || warn "No network port has the address NET_RSHIM_MAC"
}

# fetch FILE NAME: file is where it is then. Of a URL that is $T/NAME, in memory. A connection may end in the midst of a large
# file, so it goes on from there
fetch() {
  local n=0 s
  file=$1
  case $1 in
    *://*) file=$T/$2 ;;
    *) [ -r "$1" ] || echo "there is no $1" > "$T/why"; [ -r "$1" ]; return ;;
  esac
  rm -f "$file"
  while :; do
    curl -fsSL --connect-timeout 30 --speed-limit 1 --speed-time 60 -C - -o "$file" "$1" 2> "$T/why" && return 0
    s=$?
    n=$((n + 1))
    [ $n -lt 5 ] || return 1
    # its server cannot go on in the midst
    [ $s != 33 ] || rm -f "$file"
    sleep 2
  done
}

# ---- the system

first_disk() {
  local d
  for d in /sys/block/nvme*n* /sys/block/vd* /sys/block/sd* /sys/block/mmcblk*; do
    [ -e "$d" ] || continue
    echo "/dev/${d##*/}"
    return 0
  done
  return 1
}

# write FILE DISK. tar's output goes through a pipe, or it would seek over the holes of the image and leave there what the disk
# had. Both have a path, as busybox has a tar and an xz too, and prefers those: its tar knows no holes
write() {
  local s
  set -o pipefail
  /bin/xz -dc "$1" 2> "$T/why" | { /bin/tar -xOf - 2>> "$T/why" && cat > /dev/null; } |
    dd of="$2" bs=1M iflag=fullblock conv=fsync 2> "$T/dd"
  s=$?
  set +o pipefail
  if grep 'error\|No space' "$T/dd" > "$T/full"; then mv "$T/full" "$T/why"; fi
  return $s
}

# Finds the partition with the system, and leaves it at /mnt
mount_system() {
  local p
  blockdev --rereadpt "$1" 2> "$T/why" || return 1
  for p in "$1"*[0-9]; do
    [ "$p" != "$1" ] || continue
    mount -t ext4 "$p" /mnt 2> /dev/null || continue
    [ ! -e /mnt/etc/os-release ] || return 0
    umount /mnt
  done
  echo "no partition has a system" > "$T/why"
  return 1
}

# What cloud-init reads at the first start. Nothing else is asked for it, as a search ends at an address of the cloud
seed() {
  local d=$1/var/lib/cloud/seed/nocloud i mac
  mkdir -p "$d" "$1/etc/cloud/cloud.cfg.d"
  echo 'datasource_list: [NoCloud]' > "$1/etc/cloud/cloud.cfg.d/99-bfb.cfg"
  jq -n --arg id "$(cat /proc/sys/kernel/random/uuid)" --arg name "$HOST_NAME" \
    '{"instance-id": $id, "local-hostname": $name}' > "$d/meta-data"
  { echo '#cloud-config'
    jq -n --arg key "$SSH_KEY" --arg password "$debian_PASSWORD" '
      (if $key == "" then {} else {ssh_authorized_keys: [$key]} end) +
      (if $password == "" then {} else {chpasswd: {expire: false, users: [{name: "debian", password: $password}]}} end)'
  } > "$d/user-data"
  # by the addresses, as the kernel of the system may give other names
  for i in "$NETS"/*; do
    [ -e "$i/device" ] || continue
    [ "$(cat "$i/device/vendor" 2> /dev/null)" != 0x15b3 ] || continue
    mac=$(cat "$i/address")
    if [ "$mac" = "$tmfifo" ]; then jq -n --arg mac "$mac" '{tmfifo_net0: {match: {macaddress: $mac}, "set-name": "tmfifo_net0",
      addresses: ["192.168.100.2/30"], optional: true}}'
    else jq -n --arg mac "$mac" --arg name "${i##*/}" '{($name): {match: {macaddress: $mac}, dhcp4: true, optional: true}}'
    fi
  done | jq -s '{version: 2, ethernets: (add // {})}' > "$d/network-config"
}

# Has the kernel of the installed system use these consoles, now and after an update of GRUB's file. systemd writes to the last
consoles() {
  local c args=''
  for c in $CONSOLES; do args="$args console=$c"; done
  args=$args awk '/^[ \t]*linux[ \t]/ {$0 = $0 ENVIRON["args"]} {print}' "$1/boot/grub/grub.cfg" > "$T/grub.cfg" || return 1
  cat "$T/grub.cfg" > "$1/boot/grub/grub.cfg" || return 1
  mkdir -p "$1/etc/default/grub.d"
  # shellcheck disable=SC2016 # it is for update-grub to expand
  echo 'GRUB_CMDLINE_LINUX="$GRUB_CMDLINE_LINUX'"$args"'"' > "$1/etc/default/grub.d/90-bfb.cfg"
}

is_disk() { [ -b "$1" ]; }

install_system() {
  local disk
  disk=${device:-$(first_disk)} || { fail "there is no disk"; return 1; }
  is_disk "$disk" || { fail "$disk is no disk"; return 1; }
  [ -n "$SSH_KEY$debian_PASSWORD" ] || warn "neither SSH_KEY nor debian_PASSWORD is set: nobody can log in"
  say "Fetching the system"
  fetch "$IMAGE_URL" system || { fail "the system cannot be fetched: $(why)"; return 1; }
  # before the disk is touched
  [ "$(sha512sum "$file" | cut -d ' ' -f 1)" = "$IMAGE_SHA512" ] || { fail "the system has not the sum IMAGE_SHA512"; return 1; }
  say "Writing the system to $disk"
  if ! write "$file" "$disk"; then
    # half a system may still start, and then nobody knows what it is
    dd if=/dev/zero of="$disk" bs=1M count=1 conv=fsync 2> /dev/null
    fail "the system is not written: $(why)"
    return 1
  fi
  rm -f "$T/system"
  mount_system "$disk" || { fail "the system cannot be mounted: $(why)"; return 1; }
  say "Setting the system up"
  if ! { seed /mnt && consoles /mnt; } 2> "$T/why"; then
    umount /mnt
    fail "the system cannot be set up: $(why)"
    return 1
  fi
  if type bfb_modify_os > /dev/null 2>&1; then
    (bfb_modify_os) 2> "$T/why" || warn "bfb_modify_os failed: $(why)"
  fi
  sync
  umount /mnt 2> "$T/why" || { fail "the system cannot be unmounted: $(why)"; return 1; }
  say "The system is installed"
}

# ---- firmware

nic_firmware() {
  local d c
  [ -n "$NIC_FW_FILE" ] || { say "No NIC_FW_FILE: the network card keeps its firmware"; return 0; }
  for d in "$PCI"/*; do
    [ "$(cat "$d/vendor")" = 0x15b3 ] || continue
    c=$(cat "$d/class")
    case $c in 0x02*) break ;; esac
  done
  case ${c:-} in 0x02*) ;; *) warn "The network card is not there: its firmware is as it was"; return 0 ;; esac
  d=${d##*/}
  fetch "$NIC_FW_FILE" nic.bin || { warn "NIC_FW_FILE cannot be read: $(why)"; return 0; }
  say "Burning the network card's firmware"
  if mstflint -y -d "$d" -i "$file" burn > "$T/burn" 2>&1; then
    say "The network card has new firmware, in use after its next cold start"
  else
    cat "$T/burn"
    tr '\r' '\n' < "$T/burn" | grep . | tail -n 1 > "$T/why"
    warn "The network card's firmware is not burned: $(why)"
  fi
}

# bmc PATH [curl's options]. A BMC has a certificate that it made itself, so this trusts whoever is at BMC_ADDRESS
bmc() {
  local path=$1
  shift
  curl -ksS --fail-with-body --connect-timeout 5 --max-time 30 -u "$BMC_USER:$BMC_PASSWORD" "$@" "https://$BMC_ADDRESS$path"
}

now() { cut -d . -f 1 /proc/uptime; }

bmc_version() {
  local manager
  manager=$(bmc /redfish/v1/Managers 2> /dev/null | jq -r '.Members[0]."@odata.id" // empty' 2> /dev/null)
  [ -z "$manager" ] || bmc "$manager" 2> /dev/null | jq -r '.FirmwareVersion // empty' 2> /dev/null
}

# bmc_restarted VERSION END: for a BMC that started again by itself, with the version that it had before. Just after its start it
# may not tell one yet
bmc_restarted() {
  local version
  while :; do
    version=$(bmc_version)
    [ -z "$version" ] && [ "$(now)" -lt "$2" ] || break
    sleep 2
  done
  if [ -z "$version" ]; then warn "The BMC started again by itself, and tells no version"
  elif [ -z "$1" ]; then warn "The BMC started again by itself, with the version $version. It told none before"
  elif [ "$version" = "$1" ]; then warn "The BMC started again by itself, and has the version of before, $version"
  else say "The BMC started again by itself, and has another version: $version, and before $1"; fi
}

# The path of the task in the answer to the push, which is its body or, without one, its Location: a path or a whole URL
bmc_task() {
  local task
  task=$(jq -r '."@odata.id" // empty' "$T/task" 2> /dev/null)
  [ -n "$task" ] || task=$(grep -i '^location:' "$T/headers" | tail -n 1 | cut -d : -f 2- | tr -d ' \r')
  case $task in *://*/*) task=${task#*://}; task=/${task#*/} ;; esac
  echo "$task"
}

# Waits for the task's end, and then whether the BMC starts again by itself. One was seen to do that 15 seconds after its task was
# Completed, and a reset would come into the midst of it
SETTLE=45
# bmc_task_end TASK VERSION: 0 if the BMC has taken its firmware and runs on as before. Else all is said
bmc_task_end() {
  local end state version away='' settled=''
  end=$(($(now) + BMC_TASK_TIMEOUT))
  while :; do
    state=''
    if bmc "$1" > "$T/state" 2> "$T/why"; then state=$(jq -r '.TaskState // empty' "$T/state" 2> /dev/null)
    elif ! grep -q 'error: [0-9]' "$T/why"; then away=yes # no answer at all
    elif grep -q 'error: 404' "$T/why"; then
      # some firmware forgets its tasks when it starts again
      if [ -n "$away" ]; then bmc_restarted "$2" "$end"; return 1; fi
      [ -z "$settled" ] || state=Completed
    fi
    case $state in
      Completed)
        if [ -z "$settled" ]; then
          settled=$(($(now) + SETTLE)) away=''
          [ "$end" -gt "$settled" ] || end=$settled
        fi
        if [ -n "$away" ] || [ "$(now)" -ge "$settled" ]; then
          version=$(bmc_version)
          if [ -n "$2" ] && [ -n "$version" ] && [ "$version" != "$2" ]; then bmc_restarted "$2" "$end"; return 1; fi
          away=''
          [ "$(now)" -lt "$settled" ] || return 0
        fi
        ;;
      Exception | Killed | Cancelled) warn "The BMC's update failed: its task is $state"; return 1 ;;
      ?*) away='' ;;
    esac
    if [ "$(now)" -ge "$end" ] && [ "$state" != Completed ]; then
      if [ -n "$settled" ]; then warn "The BMC took its firmware, went away and did not come back"
      else warn "The BMC's update did not come to its end"; fi
      return 1
    fi
    sleep 2
  done
}

bmc_firmware() {
  local end uri task version
  [ -n "$BMC_FW_FILE" ] || { say "No BMC_FW_FILE: the BMC keeps its firmware"; return 0; }
  if [ -z "$BMC_ADDRESS" ] || [ -z "$BMC_PASSWORD" ]; then
    warn "The BMC is not updated: BMC_ADDRESS or BMC_PASSWORD is missing"
    return 0
  fi
  fetch "$BMC_FW_FILE" bmc.bin || { warn "BMC_FW_FILE cannot be read: $(why)"; return 0; }
  end=$(($(now) + BMC_IP_TIMEOUT))
  until bmc /redfish/v1/UpdateService > "$T/service" 2> "$T/why"; do
    # an answer that refuses the login stays the same
    if grep -q ' 40[13]' "$T/why" || [ "$(now)" -ge "$end" ]; then
      warn "The BMC is not updated: $(why)"
      return 0
    fi
    sleep 2
  done
  uri=$(jq -r '.HttpPushUri // empty' "$T/service" 2> /dev/null)
  [ -n "$uri" ] || { warn "The BMC is not updated: it takes no file"; return 0; }
  version=$(bmc_version)
  say "Updating the BMC's firmware"
  # of two --max-time curl takes the last
  if ! bmc "$uri" -X POST -H 'Content-Type: application/octet-stream' -T "$file" --max-time 900 -D "$T/headers" \
    > "$T/task" 2> "$T/why"; then
    cat "$T/task"
    warn "The BMC did not take its firmware: $(why)"
    return 0
  fi
  task=$(bmc_task)
  [ -n "$task" ] || { warn "The BMC took the file and named no task, so nobody knows what becomes of it"; return 0; }
  bmc_task_end "$task" "$version" || return 0
  say "The BMC has taken its firmware"
  [ "$BMC_REBOOT" = yes ] || { say "BMC_REBOOT is not yes: it is in use after the BMC's next start"; return 0; }
  if reboot_bmc 2> "$T/why"; then say "The BMC starts again"; else warn "The BMC did not start again: $(why)"; fi
}

reboot_bmc() {
  local manager
  manager=$(bmc /redfish/v1/Managers | jq -r '.Members[0]."@odata.id" // empty')
  [ -n "$manager" ] || { echo "it names no manager" >&2; return 1; }
  bmc "$manager/Actions/Manager.Reset" -H 'Content-Type: application/json' -d '{"ResetType": "GracefulRestart"}' > /dev/null
}

# ---- all of it

run() {
  warnings=0
  settings || return 1
  say "The installer of belfry has started"
  network
  if [ "$UPDATE_DPU_OS" = yes ]; then install_system || return 1
  else say "UPDATE_DPU_OS is not yes: the disk stays as it is"; fi
  if [ "$WITH_NIC_FW_UPDATE" = yes ]; then nic_firmware
  else say "WITH_NIC_FW_UPDATE is not yes: the network card keeps its firmware"; fi
  if [ "$UPDATE_BMC_FW" = yes ]; then bmc_firmware
  else say "UPDATE_BMC_FW is not yes: the BMC keeps its firmware"; fi
}

case ${0##*/} in
  install.sh)
    if run; then
      last "Installation finished, warnings: $warnings. Rebooting..."
    else
      last "CRITICAL ERROR: $reason. The computer waits, with a shell on its console"
      exit 1
    fi
    ;;
esac
