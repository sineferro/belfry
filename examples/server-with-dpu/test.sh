#!/usr/bin/env bash
# Runs scenario.yaml on the site of README.md, and ends with 0 only if each step holds. It needs parliament and tyto in the PATH.
# The four BMCs are at the ports of 127.0.0.1 from PORT up
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(umask 077; echo 'admin:example-password-1:Administrator' > "$tmp/accounts")
parliament run site.yaml scenario.yaml --tyto "$(command -v tyto)" --roost ../../roost \
  --accounts "$tmp/accounts" --dir "$tmp/run" \
  --address 127.0.0.1 --port "${PORT:-18450}"
