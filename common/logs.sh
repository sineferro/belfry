#!/usr/bin/env bash
# ./logs in the directory of a lab: saves what is there to find out why a test failed, as `docker compose down -v` deletes all of
# it. A test that fails does this by itself. Nothing here may fail or wait for long
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$LAB_DIR/../../common/lib.sh"

dir=$(cd "$LAB_DIR/../.." && pwd)/local/logs/$(basename "$LAB_DIR")-$(date +%Y%m%dT%H%M%S)
mkdir -p "$dir"
docker ps -a --filter "label=com.docker.compose.project=belfry-$(basename "$LAB_DIR")" > "$dir/containers.txt"
while read -r box; do
  timeout 60 docker logs -t "$box" > "$dir/$box.log" 2>&1 || true
  # a container with systemd has its logs in the journal, and one with k3s those of its pods in files
  timeout 60 docker exec "$box" sh -c '[ ! -d /run/systemd/system ] || journalctl --no-pager -o short-iso' \
    > "$dir/$box.journal" 2> /dev/null || true
  timeout 60 docker exec "$box" sh -c '[ ! -d /var/log/pods ] || tar -C /var/log -ch pods' \
    > "$dir/$box.pods.tar" 2> /dev/null || true
done < <(awk 'NR > 1 { print $NF }' "$dir/containers.txt")
if command -v ipmitool > /dev/null && command -v script > /dev/null; then
  machines=$LAB_DIR/parliament/config/machines # not there in a lab whose machines are all modeled
  if [[ -e $machines ]]; then
    while read -r name _ port _; do sol "$port" 5 > "$dir/$name.console" 2>&1; done < <(grep -v '^#' "$machines")
  fi
else echo "the machines' consoles are not in it: that needs ipmitool and script" >&2; fi
find "$dir" -size 0 -delete
echo "logs: $dir" >&2
