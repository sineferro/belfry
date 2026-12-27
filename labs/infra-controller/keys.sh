#!/usr/bin/env bash
# What the controller and its database need before they start: a certificate authority, a certificate each, one for the command
# line, and the key that seals the secrets in the database. Made once for each start of the lab
set -euo pipefail
cd /keys
[[ ! -e made ]] || exit 0
new() { openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes "$@" 2> /dev/null; }
new -x509 -days 365 -subj "/CN=example lab" -keyout ca.key -out ca.crt
issue() { # issue NAME ALTERNATIVE-NAME USER-ID
  new -subj "/CN=$1" -keyout "$1.key" -out "$1.csr"
  openssl x509 -req -in "$1.csr" -CA ca.crt -CAkey ca.key -days 365 -out "$1.crt" \
    -extfile <(echo "subjectAltName=$2") 2> /dev/null
  rm "$1.csr"
  # the form of a key that begins with EC PRIVATE KEY, as the controller reads no other
  openssl ec -in "$1.key" -out "$1.ec" 2> /dev/null
  mv "$1.ec" "$1.key"
  # postgres takes a key only if nobody else can read it
  chown "$3:$3" "$1.key"
  chmod 0600 "$1.key"
}
issue controller "DNS:controller,IP:172.30.0.2,IP:10.79.0.2,IP:127.0.0.1" 0
issue client "DNS:client" 0
# by the last part of these names the controller knows what each may ask
issue nico-pxe "URI:spiffe://lab.example/lab/service/nico-pxe" 0
issue nico-dhcp "URI:spiffe://lab.example/lab/service/nico-dhcp" 0
issue postgres "DNS:postgres,IP:172.30.0.3" 999
# for OpenBao, which signs the certificates of the machines with the same authority
cat ca.crt ca.key > ca.pem
openssl rand -base64 32 | tr -d '\n' > kek
chmod 0600 kek
touch made
