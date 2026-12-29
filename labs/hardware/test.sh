#!/usr/bin/env bash
# A server gets another address, another BMC, none at all, and another network card. Ends with 0 only if Redfish, IPMI and GraphQL
# show each of it, if the server stayed on through all of it, and if a token that may only read changed nothing
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
. "$LAB_DIR/../../common/lib.sh"

MAC=02:00:5E:00:53:99 PORT=Managers/1/EthernetInterfaces/1 LOG=Managers/1/LogServices/Events/Entries
GUEST=guest:example-password-2

soon() { # soon COMMAND...: until it is so
  local end=$((SECONDS + 30))
  until "$@"; do
    ((SECONDS < end)) || { echo "still not so: $*" >&2; return 1; }
    sleep 0.2
  done
}
act() { # act NAME BODY: tyto does it, by parliament
  api "operator/machine-$1" -d "{\"enclosures\": [\"server-1\"], \"body\": $2}" | jq -e '.enclosures["server-1"].done' > /dev/null
  echo "$1 $2"
}
is() { # is PATH FILTER VALUE: what the BMC shows
  local now; now=$(bmc 1 "$1" | jq -r "$2")
  [[ $now == "$3" ]] || { echo "$1 $2 is $now and not $3" >&2; return 1; }
}
answers() { bmc 1 Systems/1 > /dev/null 2>&1; }
silent() { ! answers; }
ipmi() {
  compose exec -T tools ipmitool -I lanplus -H lab -p 10001 -U "$BMC_USER" -P "$BMC_PASSWORD" "$@" < /dev/null
}
lan_mac() { ipmi lan print 1 | sed -n 's/^MAC Address *: //p' | tr a-f A-F; }
login() { # login USER:PASSWORD: the status that Redfish answers it with
  curl -sk -m 30 -o /dev/null -w '%{http_code}' -u "$1" "https://$ADDRESS:10001/redfish/v1/Systems/1"
}
changed() { "$LAB_DIR/numbers" --json | jq -c '[.numbers[] | "\(.owner.part) \(.name)"] | sort'; }
position() { api 'operator/machine?enclosure=server-1' | jq .seq; }
stayed_on() { # stayed_on SEQ: no change of the server's power is told since then, and there are others
  api "operator/machine-changes?enclosure=server-1&after=$1" |
    jq -e '(.changes | length > 0) and all(.changes[]; .key != "host.power")' > /dev/null
  is Systems/1 .PowerState On
}

published() { # each port of 127.0.0.1 that the page names
  [[ $(curl -sSfk -m 30 -u "$BMC_USER:$BMC_PASSWORD" https://127.0.0.1:10001/redfish/v1/Systems/1 | jq -r .PowerState) == On ]]
  curl -sSfk -m 30 -o /dev/null -H "Authorization: Bearer $(secret read-tokens)" https://127.0.0.1:7443/v0/status
  # IPMI without an ipmitool: the ping of RMCP, and its pong, which is of the type 40
  local pong
  exec 3<> /dev/udp/127.0.0.1/10001
  printf '\x06\x00\xff\x06\x00\x00\x11\xbe\x80\x00\x00\x00' >&3
  pong=$(timeout 5 head -c 9 <&3 | od -An -tx1 | tr -d ' \n') || true
  exec 3>&-
  [[ $pong == 0600ff06000011be40 ]] || { echo "no IPMI at the UDP port 10001 of 127.0.0.1" >&2; return 1; }
}
first() {
  is Systems/1 .PowerState On
  act baseline '{"again": true}' # again, as somebody may have looked around before
  [[ $(changed) == '[]' ]]
}
address() {
  [[ $(lan_mac) != "$MAC" ]]
  act identity "{\"resources\": {\"/redfish/v1/$PORT\": {\"mac\": \"$MAC\"}}}"
  is "$PORT" .MACAddress "$MAC"
  [[ $(lan_mac) == "$MAC" ]]
  [[ $(changed) == '["bmc mac"]' ]]
}
used() { # what a new BMC knows nothing of: an account, another password, a tag, and a log
  bmc 1 AccountService/Accounts --json '{"UserName": "guest", "Password": "example-password-2", "RoleId": "Operator"}' > /dev/null
  bmc 1 Systems/1 -X PATCH --json '{"AssetTag": "shelf 7"}'
  is Systems/1 .AssetTag 'shelf 7'
  [[ $(login "$GUEST") == 200 ]]
  is "$LOG" '.Members | length > 0' true
  bmc 1 AccountService/Accounts/1 -X PATCH --json '{"Password": "example-password-3"}'
  [[ $(login "$BMC_USER:$BMC_PASSWORD") == 401 && $(login "$BMC_USER:example-password-3") == 200 ]]
}
swapped() {
  local seq serial system
  serial=$(BMC_PASSWORD=example-password-3 bmc 1 Managers/1 | jq -r .SerialNumber)
  system=$(BMC_PASSWORD=example-password-3 bmc 1 Systems/1 | jq -r .SerialNumber)
  seq=$(position)
  act replace '{"component": "bmc"}'
  soon answers
  stayed_on "$seq"
  [[ $(login "$GUEST") == 401 && $(login "$BMC_USER:example-password-3") == 401 ]]
  is Systems/1 .AssetTag ''
  is Systems/1 .SerialNumber "$system"
  is "$LOG" '.Members | length' 0
  [[ $(ipmi sel list 2>&1) == *'no entries'* ]]
  is Managers/1 ".SerialNumber != \"$serial\"" true
  is "$PORT" ".MACAddress != \"$MAC\"" true
  is "$PORT" .MACAddress "$(lan_mac)"
}
out() {
  local seq serial code=0
  serial=$(bmc 1 Managers/1 | jq -r .SerialNumber)
  bmc 1 Systems/1 -X PATCH --json '{"AssetTag": "shelf 8"}'
  seq=$(position)
  act remove '{"component": "bmc"}'
  soon silent
  # as the page shows it: the connection opens, and ends without an answer. curl 8.5 calls that 52, and 8.24 calls it 56
  curl -sk -m 30 https://127.0.0.1:10001/redfish/v1/Systems/1 || code=$?
  [[ $code == 52 || $code == 56 ]] || { echo "curl ended with $code" >&2; return 1; }
  if ipmi -N 1 -R 1 power status 2> /dev/null; then echo "IPMI answers without a BMC" >&2; return 1; fi
  api status | jq -e '.enclosures["server-1"] | .state == "joined" and .powered and .bmcOut' > /dev/null
  silent
  act reseat '{"component": "bmc"}'
  soon answers
  stayed_on "$seq"
  api status | jq -e '.enclosures["server-1"].bmcOut | not' > /dev/null
  is Managers/1 .SerialNumber "$serial"
  is Systems/1 .AssetTag 'shelf 8'
}
macs() { local n; for n in 1 2; do bmc 1 "Systems/1/EthernetInterfaces/P$n" | jq -r .MACAddress; done; }
card() {
  local before now old new
  old=$(bmc 1 Chassis/1/NetworkAdapters/NIC1 | jq -r .SerialNumber)
  before=$(macs)
  act remove '{"component": "nic1"}'
  is Chassis/1/NetworkAdapters/NIC1 .Status.State Absent
  act replace '{"component": "nic1"}'
  is Chassis/1/NetworkAdapters/NIC1 .Status.State Enabled
  new=$(bmc 1 Chassis/1/NetworkAdapters/NIC1 | jq -r '.SerialNumber // ""')
  [[ -n $new && $new != "$old" ]]
  [[ $(ipmi fru print 1) == *": $new"* ]]
  now=$(macs)
  # no address of the old card is left
  [[ -z $(comm -12 <(sort <<< "$before") <(sort <<< "$now")) ]]
  [[ $(ipmi sel list | wc -l) == 2 ]]
}
baseline() {
  "$LAB_DIR/numbers"
  [[ $(changed) == '["bmc mac","bmc serial","nic1 mac.P1","nic1 mac.P2","nic1 serial"]' ]]
  act baseline '{"again": true}'
  [[ $(changed) == '[]' ]]
}
look() { # look PATH [CURL OPTION...]: parliament's API by the token that may only read, and the status at the end
  curl -sSk -m 30 -w '\n%{http_code}\n' -H "Authorization: Bearer $(secret read-tokens)" "https://$ADDRESS:7443/v0/$1" "${@:2}"
}
reader() {
  local numbers asked to='"enclosures": ["server-1"], "body"'
  [[ $(look status) == *'"server-1"'*200 ]]
  numbers=$(look 'operator/machine-identity-read?enclosure=server-1')
  [[ $numbers == *"$(bmc 1 Chassis/1/NetworkAdapters/NIC1 | jq -r .SerialNumber)"*200 ]]
  [[ $(look operator/machine-identity -d "{$to: {\"parts\": {\"nic1\": {\"serial\": \"EXAMPLE-NIC-0002\"}}}}") == \
    *'"read-only"'*403 ]]
  asked=$(API_TOKEN=read-tokens "$LAB_DIR/numbers" --json)
  [[ $asked == "$("$LAB_DIR/numbers" --json)" ]]
  [[ $(look operator/machine-replace -d "{$to: {\"component\": \"bmc\"}}") == *'"read-only"'*403 ]]
  [[ $(look 'operator/machine-identity-read?enclosure=server-1') == "$numbers" ]] # the serial of the BMC is there too
}

step "the server is on, and this is how it was at first" first
step "the ports of 127.0.0.1" published
step "its BMC gets another MAC address" address
step "somebody uses the BMC" used
step "another BMC, which knows nothing of that, and the server stays on" swapped
step "no BMC, and then the same one again" out
step "another network card" card
step "what is not as it was at first, and then all is" baseline
step "a token that may only read" reader
echo "== all: $SECONDS s"
