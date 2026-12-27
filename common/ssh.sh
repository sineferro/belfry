#!/usr/bin/env bash
# ./ssh N [COMMAND...] in the directory of a lab: logs in to machine N of it as root, with the key of the lab
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$LAB_DIR/../../common/lib.sh"
[[ ${1:-} =~ ^[1-9][0-9]*$ ]] || { echo "usage: $0 N [COMMAND...], where N is 1 for the first machine" >&2; exit 2; }
port=$((20000 + $1)); shift
KEYS=$(mktemp -d)
trap 'rm -rf "$KEYS"' EXIT
(umask 077; secret ssh > "$KEYS/ssh")
# a machine has another host key each time that it is installed
to=(ssh -F /dev/null -i "$KEYS/ssh" -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "root@$ADDRESS")
# the machine may still boot, or be at its first boot, in which cloud-init installs what the lab needs
ready() {
  "${to[@]}" -o LogLevel=QUIET -o BatchMode=yes -o ConnectTimeout=3 \
    '! command -v cloud-init || cloud-init status --wait || true' < /dev/null > /dev/null 2>&1
}
wait=60 hint='If the test of this lab installs the machines, run ./test.sh first'
if grep -q '^powered: true' "$LAB_DIR/lab.yaml"; then wait=900 hint='At its first boot it installs what the lab needs'; fi
told='' end=$((SECONDS + wait))
until ready; do
  [[ -n $told ]] || echo "the machine does not answer yet. Waiting for up to $((wait / 60)) min. $hint" >&2
  told=yes
  ((SECONDS < end)) || { echo "it still does not answer" >&2; exit 1; }
  sleep 1
done
"${to[@]}" -o LogLevel=ERROR "$@"
