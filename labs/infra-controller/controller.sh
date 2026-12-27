#!/usr/bin/env bash
# The controller, after it has made its tables
set -euo pipefail
NICO_SECRETS_KEK=$(cat /keys/kek)
export NICO_SECRETS_KEK
sed "s|@DATABASE@|$DATABASE|" /setup/controller.toml > /tmp/controller.toml
carbide-api migrate --datastore="$DATABASE"
exec carbide-api run --config-path /tmp/controller.toml
