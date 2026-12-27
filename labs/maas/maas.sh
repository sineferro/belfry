# shellcheck shell=bash
# For test.sh and faults.sh: MAAS by its own command line, which speaks to its API
MACHINES=(r1-tray-01 r1-tray-02)
maas() { compose exec -T maas maas lab "$@" < /dev/null; }
until_is() { # until_is SECONDS WANT COMMAND...: runs it each second until it prints WANT
  local end=$((SECONDS + $1)) want=$2 got=; shift 2
  until got=$("$@" 2> /dev/null) && [[ $got == "$want" ]]; do
    ((SECONDS < end)) || { echo "it is '$got' and not '$want': $*" >&2; return 1; }
    sleep 1
  done
}
id() { maas machines read hostname="$1" | jq -re '.[0].system_id'; }
state() { maas machines read hostname="$1" | jq -r '.[0] | "\(.status_name), power \(.power_state)"'; }
follow() { # follow MACHINE WANT SECONDS: tells each state of the machine until it begins with WANT, and fails with it
  local now='' last='' from=$SECONDS
  while [[ $now != "$2"* ]]; do
    ((SECONDS - from < $3)) || { echo "$1 did not come to $2 in $3 s" >&2; return 1; }
    sleep 1
    now=$(state "$1")
    [[ $now == "$last" ]] || echo "$1 +$((SECONDS - from)) s: $now"
    last=$now
    [[ $now != Failed* ]] || return 1
  done
}
both() { # both COMMAND [ARGUMENT...]: for each machine at once, with its name as the first argument
  local command=$1 machine pids=() pid; shift
  for machine in "${MACHINES[@]}"; do "$command" "$machine" "$@" & pids+=($!); done
  for pid in "${pids[@]}"; do wait "$pid"; done
}
deploy() { # deploy MACHINE: the key goes to `ubuntu`, and by the user data to root too, by which the tests log in
  local id
  id=$(id "$1")
  maas machines allocate system_id="$id" > /dev/null
  maas machine deploy "$id" user_data="$(printf '#cloud-config\ndisable_root: false\n' | base64 -w 0)" > /dev/null
}
check() { # check N: machine N runs what was installed, by the name that it has in MAAS
  local got
  # shellcheck disable=SC2016  # it is the machine that expands it
  got=$(guest "$1" 'cloud-init status --wait > /dev/null; . /etc/os-release; echo "$(hostname) $ID $VERSION_ID"')
  echo "$got"
  [[ $got == "${MACHINES[$1 - 1]} ubuntu 24.04" ]]
}
