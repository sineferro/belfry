#!/usr/bin/env bash
# What `make check` does
set -euo pipefail
shopt -s nullglob
cd "$(dirname "$0")/.."

listed=$(git ls-files --cached --others --exclude-standard)
mapfile -t files < <(grep -v -e '\.svg$' -e '^LICENSE$' -e '^labs/[^/]*/parliament/' <<< "$listed")
mapfile -t scripts < <(printf '%s\n' "${files[@]}" | grep -e '\.sh$' -e '^common/act$' -e '^labs/nvl72/rack$' \
  -e '^labs/hardware/numbers$' -e '^labs/gpu/machine/nvidia-smi$' -e '^labs/bluefield/machine/setup$')
shellcheck -x -P SCRIPTDIR "${scripts[@]}"
bad=0
if LC_ALL=C grep -nP '[^\x00-\x7F]' "${files[@]}"; then echo "not plain ASCII" >&2; bad=1; fi
for f in "${files[@]}"; do
  # what a script of third-party/ converts has the lines that roost writes
  ! grep -q -e '^# .*converted by third-party/' -e '^# Made from the listings' < <(head -n 2 "$f") || continue
  # a row of a table in Markdown is one line, however long
  if expand -t 4 "$f" | grep -n '^[^|].\{130\}'; then echo "$f: longer than 130 columns" >&2; bad=1; fi
done
if command -v docker > /dev/null; then
  for file in compose.yaml common/images/compose.yaml examples/*/compose.yaml labs/*/compose.yaml; do
    docker compose -f "$file" config -q
  done
else echo "the compose files are not checked: no docker"; fi
bfb/test.sh
common/versions.sh
# the lab bluefield builds the BFB in the image of bfb/build.sh. compose cannot read the name of it there
image=$(sed -n 's/^DEBIAN=.*@//p' bfb/versions.env)
if ! grep -q "image: debian:.*@$image\$" labs/bluefield/tool.yaml; then
  echo "labs/bluefield/tool.yaml: make has another image than bfb/versions.env" >&2; bad=1
fi
# parliament's half is what parliament writes today. Its image is large, so only where it is already, or in CI
. common/versions-or-own.sh
if [[ -n ${CI:-} ]] || docker image inspect "$PARLIAMENT" > /dev/null 2>&1; then
  common/generate.sh
else echo "labs/*/parliament is not checked: no docker, or no image $PARLIAMENT"; fi
changed=$(git diff --name-only -- common/versions.env labs/*/parliament; git ls-files --others -- labs/*/parliament)
if [[ -n $changed ]]; then echo "written anew by common/generate.sh, and to be committed:" >&2; echo "$changed" >&2; bad=1; fi
roosts=(roost labs/*/roost)
if command -v roost > /dev/null; then for r in "${roosts[@]}"; do roost check "$r"; done
else echo "the roost is not checked by roost, which is not here"; fi
# tyto starts each node too
if command -v tyto > /dev/null; then for r in "${roosts[@]}"; do tyto roost check "$r"; done
else echo "the roost is not checked by tyto, which is not here"; fi
# tyto's source has the runner of the scenarios, and its program does not
source=${SIMULATOR:-../tyto}
if [[ -f $source/Makefile ]] && command -v go > /dev/null; then make -s -C "$source" scenarios ROOST="$PWD/roost"
else echo "the scenarios are not run: they need go, and tyto's clone beside this one or at SIMULATOR"; fi
if command -v parliament > /dev/null && command -v tyto > /dev/null; then examples/server-with-dpu/test.sh
else echo "examples/server-with-dpu is not run: it needs parliament and tyto"; fi
exit $bad
