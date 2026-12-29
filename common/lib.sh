# shellcheck shell=bash
# For the scripts of a lab, which set LAB_DIR to their directory before
BMC_USER=admin BMC_PASSWORD=example-password-1
# of common/compose.yaml: the lab on the BMCs' network. Machine n is at port 20000 + n of it. The BMCs are at 10001 and on, in the
# order of their names, with those of switches among them. parliament/config/machines has the port of each machine's
ADDRESS=172.30.0.10

# `exec` reads the terminal, and with it the lines that were pasted behind a command. So it gets < /dev/null, or a body
compose() { docker compose -f "$LAB_DIR/compose.yaml" "$@"; }
secret() { compose exec -T lab cat "/run/secrets/$1" < /dev/null; } # secret NAME: one of those that common/secrets.sh makes

cleanup() { :; } # what a script has to do at its end, which it says by a function of this name
at_end() {
  local r=$?
  cleanup
  rm -rf "$KEYS"
  ((r == 0)) || "$LAB_DIR/logs" || true
  exit "$r"
}
step() { # step NAME COMMAND...: tells how many seconds it took. The first one gets the key for `guest`
  local name=$1 at=$SECONDS; shift
  if [[ -z ${KEYS:-} ]]; then
    KEYS=$(mktemp -d)
    trap at_end EXIT
    exec < /dev/null # for each `compose exec` of a lab's own
    (umask 077; secret ssh > "$KEYS/ssh")
  fi
  echo "== $name"
  "$@"
  echo "== $name: $((SECONDS - at)) s"
}
bmc() { # bmc N PATH [CURL OPTION...]: Redfish of the BMC at port 10000 + N
  local n=$1 at=$2; shift 2
  curl -sSfk -m 30 -u "$BMC_USER:$BMC_PASSWORD" "https://$ADDRESS:$((10000 + n))/redfish/v1/$at" "$@"
}
api() { # api PATH [CURL OPTION...]: parliament's API, by which a test makes faults. API_TOKEN names another secret with a token
  # shellcheck disable=SC2016 # it is the container that expands it
  compose exec -T -u 1000 lab sh -c 'as=$1 at=$2; shift 2
    exec curl -sSfk -H "Authorization: Bearer $(cat "/run/secrets/$as")" "https://127.0.0.1:7443/v0/$at" "$@"' \
    sh "${API_TOKEN:-token}" "$@" < /dev/null
}
inventory() { compose exec -T -u 1000 lab cat /data/run/inventory < /dev/null; } # names, logins and MACs, as JSON
guest() { # guest N COMMAND: in machine N as root, tried until it has started, and all of it ends after GUEST_TIMEOUT seconds
  local end=$((SECONDS + ${GUEST_TIMEOUT:-300}))
  until timeout "$((end > SECONDS ? end - SECONDS : 1))" ssh -F /dev/null -i "$KEYS/ssh" -p "$((20000 + $1))" \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=QUIET -o BatchMode=yes -o ConnectTimeout=3 \
    "root@$ADDRESS" "$2" < /dev/null; do
    ((SECONDS < end)) || { echo "machine $1 did not do: $2" >&2; return 1; }
    sleep 1
  done
}
sol() { # sol PORT SECONDS: what a machine writes on its serial console from now on, by its BMC at PORT. What it wrote before
  # is not shown. It needs ipmitool and script
  local sol=(ipmitool -I lanplus -H "$ADDRESS" -p "$1" -U "$BMC_USER" -P "$BMC_PASSWORD" sol)
  timeout 5 "${sol[@]}" deactivate > /dev/null 2>&1 || true # one that looks at the console has it alone
  # ipmitool wants a terminal, which script is
  timeout "$2" script -qec "${sol[*]} activate" /dev/null < /dev/null 2> /dev/null | sed -u '/^Session terminated/d' || true
  timeout 5 "${sol[@]}" deactivate > /dev/null 2>&1 || true
}
