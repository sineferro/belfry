# shellcheck shell=bash
# For the scripts of a lab, which set LAB_DIR to their directory before
BMC_USER=admin BMC_PASSWORD=example-password-1
# of common/compose.yaml: the lab on the BMCs' network. Machine n is at port 20000 + n of it, its BMC at 10000 + n
ADDRESS=172.30.0.10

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
    (umask 077; secret ssh > "$KEYS/ssh")
  fi
  echo "== $name"
  "$@"
  echo "== $name: $((SECONDS - at)) s"
}
bmc() { # bmc N PATH [CURL OPTION...]: Redfish of machine N's BMC
  local n=$1 at=$2; shift 2
  curl -sSfk -m 30 -u "$BMC_USER:$BMC_PASSWORD" "https://$ADDRESS:$((10000 + n))/redfish/v1/$at" "$@"
}
api() { # api PATH [CURL OPTION...]: parliament's API, by which a test makes faults. API_TOKEN names another secret with a token
  # shellcheck disable=SC2016 # it is the container that expands it
  compose exec -T -u 1000 lab sh -c 'as=$1 at=$2; shift 2
    exec curl -sSfk -H "Authorization: Bearer $(cat "/run/secrets/$as")" "https://127.0.0.1:7443/v0/$at" "$@"' \
    sh "${API_TOKEN:-token}" "$@"
}
inventory() { compose exec -T -u 1000 lab cat /data/run/inventory; } # names, logins and MACs, as JSON
guest() { # guest N COMMAND: in machine N as root, tried until it has started, and all of it ends after GUEST_TIMEOUT seconds
  local end=$((SECONDS + ${GUEST_TIMEOUT:-300}))
  until timeout "$((end > SECONDS ? end - SECONDS : 1))" ssh -F /dev/null -i "$KEYS/ssh" -p "$((20000 + $1))" \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=QUIET -o BatchMode=yes -o ConnectTimeout=3 \
    "root@$ADDRESS" "$2" < /dev/null; do
    ((SECONDS < end)) || { echo "machine $1 did not do: $2" >&2; return 1; }
    sleep 1
  done
}
