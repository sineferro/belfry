#!/usr/bin/env bash
# Does what README.md says, with a server of its own beside yours, and ends with 0 only if the copy is what the server was
set -euo pipefail
cd "$(dirname "$0")/../.."
. common/versions-or-own.sh
export COMPOSE_PROJECT_NAME=belfry-capture-test MACHINE=server REDFISH_PORT=18444 IPMI_PORT=18624
redfish=https://127.0.0.1:$REDFISH_PORT
tmp=$(mktemp -d)
mkdir "$tmp/lab"
# roost writes as you. Where docker runs without root, its root is you already
user=(--user "$(id -u):$(id -g)")
if docker info -f '{{.SecurityOptions}}' | grep -q rootless; then user=(); fi

bmc() { curl -sSk -m 10 -u admin:example-password "$@"; }
roost() {
  docker run --rm --network "${COMPOSE_PROJECT_NAME}_default" -v "$tmp/lab:/lab" "${user[@]}" \
    -e ROOST_USER=admin -e ROOST_PASSWORD=example-password "$ROOST" "$@"
}
fail() { echo "FAILED: $*" >&2; exit 1; }
now_so() { local what=$1; shift; "$@" || fail "$what"; echo "ok: $what"; }

# shellcheck disable=SC2329 # the trap calls it
end() {
  local r=$?
  ((r == 0)) || docker compose logs || true
  docker compose down -v --rmi local > "$tmp/down" 2>&1 || { cat "$tmp/down" >&2; r=1; }
  rm -rf "$tmp"
  exit $r
}
trap end EXIT

serials() { jq -r '.. | objects | .SerialNumber? | strings | select(. != "")' "$1"/bodies/*.json | sort -u; }
none_left() { serials "$raw" | grep -q . && ! grep -rqFf <(serials "$raw") "$clean"; }
# each resource that the server has in its file, asked of the copy
all_there() {
  local path code n=0
  while read -r path; do
    code=$(bmc -o "$tmp/answer" -w '%{http_code}' "$redfish$path")
    [[ $code == 200 ]] || { echo "$path: $code" >&2; return 1; }
    n=$((n + 1))
  done < <(jq -r '."@odata.id"? // empty' "$clean"/bodies/*.json | grep -v -e '#' -e /SessionService/Sessions/ | sort -u)
  echo "$n resources"
  [[ $n == $(grep -c '^  - path: ' roost/machines/server.yaml) ]]
}
# same PATH FILTER: the copy answers what the capture has there. A capture reads twice, and what moves may have two values
same() {
  local was is
  was=$(jq -c "select(.\"@odata.id\"? == \"$1\") | $2" "$clean"/bodies/*.json | sort -u)
  is=$(bmc -f "$redfish$1" | jq -c "$2")
  echo "$1: $is"
  grep -qxF -e "$is" <<< "$was"
}

docker compose up -d --wait
now_so "roost makes a directory a roost" roost init /lab
printf 'interval: 1ms\npass2-delay: 1s\n' > "$tmp/lab/fast.yaml"
now_so "it captures the server" roost capture --target https://machine:8443 --insecure --label copy --family dmtf \
  --roost /lab --config /lab/fast.yaml
name=$(basename "$tmp"/lab/captures/raw/*)
raw=$tmp/lab/captures/raw/$name clean=$tmp/lab/captures/sanitized/$name
now_so "roost finds nothing left in the sanitized capture" roost capture verify --in "/lab/captures/sanitized/$name" --roost /lab
now_so "no serial number of the server is in it" none_left
now_so "roost writes a machine from it" roost scaffold --roost /lab --capture "$name" --platform copy --machine copy
now_so "and finds nothing wrong in the roost" roost check /lab

docker compose down
rm -rf "$tmp/lab/captures/raw"
chmod -R a+rX "$tmp" # the container reads it as another user
export MACHINE=copy ROOST_DIR=$tmp/lab
docker compose up -d --wait
now_so "tyto finds nothing wrong in it either" docker compose exec -T machine tyto roost check /roost
now_so "the copy has each resource that the server had" all_there
now_so "it is the same model, with the serial number of the sanitized capture" \
  same /redfish/v1/Systems/1 '[.Model, .SerialNumber]'
now_so "a processor is as warm as it was then" same /redfish/v1/Chassis/1/Sensors/CPU1Temp .Reading
docker compose exec -T machine act machine/hold '{"signal": "chassis.chassis-1-sensors-cpu1temp-reading", "value": "97"}' \
  < /dev/null
end=$((SECONDS + 60))
until [[ $(bmc -f "$redfish/redfish/v1/Chassis/1/Sensors/CPU1Temp" | jq .Reading) == 97 ]]; do
  ((SECONDS < end)) || fail "held at 97, it reads 97"
  sleep 0.2
done
echo "ok: held at 97, it reads 97"
refused() {
  [[ $(bmc -o "$tmp/answer" -w '%{http_code}' "$redfish/redfish/v1/Systems/1/Actions/ComputerSystem.Reset" \
    --json '{"ResetType": "On"}') == 400 ]] && jq -e '.error.code | endswith(".ActionNotSupported")' "$tmp/answer" > /dev/null
}
now_so "it cannot be turned on by Redfish, as no read shows what that does" refused
