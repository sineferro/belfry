#!/usr/bin/env bash
# In the container `secrets` of each lab, once for each new volume: the logins, the token of parliament's API and one that may
# only read there, its certificate, and the key by which you and the tests log in to the machines
set -euo pipefail
cd /secrets
[[ ! -e made ]] || exit 0
echo admin:example-password-1:Administrator > accounts
openssl rand -hex 24 > token
openssl rand -hex 24 > read-tokens
# where a machine of the site runs in a container of its own: the tokens by which parliament asks it, for itself and for whoever
# may only read, and its BMC's login
if grep -qs '^ *attach:' /lab/site.yaml; then
  openssl rand -hex 24 > node-token
  openssl rand -hex 24 > node-read-token
  printf '"*": {token: %s, readToken: %s, user: admin, password: example-password-1}\n' \
    "$(< node-token)" "$(< node-read-token)" > attach-tokens
fi
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 -subj /CN=lab -addext subjectAltName=DNS:lab \
  -keyout tls.key -out tls.crt 2> /dev/null
# parliament's image has no ssh-keygen. This form of a key is one that every ssh reads, and the public half is, by RFC 5656, the
# name of the kind and of the curve, each after its length, and the point, which are the last 65 bytes of openssl's form
openssl ecparam -name prime256v1 -genkey -noout -out ssh
{
  printf '\0\0\0\023ecdsa-sha2-nistp256\0\0\0\010nistp256\0\0\0\101'
  openssl ec -in ssh -pubout -outform DER 2> /dev/null | tail -c 65
} | base64 -w 0 | sed 's/.*/ecdsa-sha2-nistp256 & lab\n/' > ssh.pub
# for machines whose disks parliament makes: what cloud-init does at their first boot
# A lab says there where the key goes, its private half where one machine logs in to another, and files of the lab's
base64_of() { base64 -w 0 "$1"; }
if [[ -e /lab/user-data ]]; then
  while IFS= read -r line; do
    line=${line//SSH_KEY/$(< ssh.pub)}
    line=${line//PRIVATE_BASE64/$(base64_of ssh)}
    [[ ! $line =~ FILE_BASE64\(([a-z./-]+)\) ]] || line=${line/"${BASH_REMATCH[0]}"/$(base64_of "/lab/${BASH_REMATCH[1]}")}
    printf '%s\n' "$line"
  done < /lab/user-data
else echo '#cloud-config'; fi > user-data
chmod 0644 ./*
touch made
