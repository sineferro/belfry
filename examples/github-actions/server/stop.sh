#!/usr/bin/env bash
# At the end of the job: shows what the machine said, and takes it away
set -euo pipefail
[[ -n ${STATE_settings:-} ]] || exit 0 # it never got so far
# shellcheck source=/dev/null
. "$STATE_settings"
echo "::group::What the machine $MACHINE logged"
docker compose logs --no-color || true
echo "::endgroup::"
docker compose down -v
rm -f "$STATE_settings" "${STATE_settings%.env}.act"
