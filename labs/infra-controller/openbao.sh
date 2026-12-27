#!/bin/sh
# OpenBao, in memory, with what the controller asks of a Vault: certificates for its agents. They are signed by the authority of
# keys.sh, so the lab has one
set -eu
bao server -dev -dev-root-token-id="$BAO_TOKEN" -dev-listen-address=0.0.0.0:8200 &
until bao status > /dev/null 2>&1; do sleep 0.2; done
bao secrets enable -path=secrets -version=2 kv
bao secrets enable -path=certs pki
bao secrets tune -max-lease-ttl=8760h certs
bao write certs/config/ca pem_bundle=@/keys/ca.pem > /dev/null
# the controller asks for up to 720 hours, and a name of the form SPIFFE
bao write certs/roles/machine allow_any_name=true require_cn=false max_ttl=720h key_type=ec key_bits=256 \
  allowed_uri_sans='spiffe://lab.example/lab/machine/*' > /dev/null
wait
