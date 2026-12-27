# shellcheck shell=bash
# For test.sh, and for you: the controller by its own command line, and the BMCs with the login that it gave them
SITE_PASSWORD=example-password-2
nico() {
  compose exec -T controller nico-admin-cli -a https://127.0.0.1:1079 --root-ca-path /keys/ca.crt \
    --client-cert-path /keys/client.crt --client-key-path /keys/client.key "$@" < /dev/null
}
hosts() { nico --format json managed-host show | jq -r "$1"; } # hosts FILTER: of the machines that it has made
site_bmc() { BMC_PASSWORD=$SITE_PASSWORD bmc "$@"; } # as bmc, with the login of the site
until_is() { # until_is SECONDS WANT COMMAND...: runs it each second until it prints WANT
  local end=$((SECONDS + $1)) want=$2 got=; shift 2
  until got=$("$@" 2> /dev/null) && [[ $got == "$want" ]]; do
    ((SECONDS < end)) || { echo "it is '$got' and not '$want': $*" >&2; return 1; }
    sleep 1
  done
}
login() { # login N PASSWORD: what the BMC of machine N says to it, as an HTTP status
  curl -sk -m 10 -o /dev/null -w '%{http_code}' -u "$BMC_USER:$2" "https://172.30.0.1$1/redfish/v1/Systems/1"
}
