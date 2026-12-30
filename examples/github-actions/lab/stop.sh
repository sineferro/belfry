#!/usr/bin/env bash
# At the end of the job: shows the last of what the lab's containers said, and takes the lab away
set -euo pipefail
[[ -n ${STATE_dir:-} ]] || exit 0 # it never got so far
cd "$STATE_dir"
echo "::group::The last lines of each container of $(basename "$STATE_dir")"
docker compose logs --no-color --tail 100 || true
echo "::endgroup::"
docker compose down -v
