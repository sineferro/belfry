#!/usr/bin/env bash
# make.sh NAME [compare]: makes roost/machines/NAME.yaml again from NVIDIA's dump of that machine, with roost. It replays the dump
# as a BMC, captures and sanitizes that, and writes the machine. compare also proves that tyto serves it as the dump has it
set -euo pipefail
cd "$(dirname "$0")/../.."
HERE=$PWD/third-party/nvidia-libredfish
commit=348f5dc8bc0bb402cff23b97777493af59d208a9 # v0.48.7
NAME=${1:?a machine: dgx-h100 or hgx-h100}
case $NAME in
  dgx-h100)
    dump=nvidia_viking system=/redfish/v1/Systems/DGX
    known=3a881c88e2b1cc729296933a4ac9bb1d3cbf7f1a215632c65e892e35c95e2dd2 ;;
  hgx-h100)
    dump=supermicro system=/redfish/v1/Systems/1
    known=831ba6df0eda193c5e1bbae66fef1a481ecbdb862827d43e83570a0c842eef11 ;;
  *) echo "no dump of $NAME is known here" >&2; exit 2 ;;
esac
# the machine's family is its own where the dump shows something that needs one
FAMILY=dmtf
[[ ! -f roost/families/$NAME.yaml ]] || FAMILY=$NAME
# shellcheck source=../convert.sh
. third-party/convert.sh

if [[ -n ${DUMPS-} ]]; then cp -R "$DUMPS/$dump/." "$work/src/"
else
  curl -sSfL "https://codeload.github.com/NVIDIA/libredfish/tar.gz/$commit" |
    tar -xz -C "$work/src" --strip-components=4 --wildcards "*/tests/mockups/$dump/*"
fi
sum=$(cd "$work/src" && find . -type f ! -path '*JsonSchemas*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)
[[ $sum == "$known  -" ]] ||
  { echo "the dump is another one than this script knows" >&2; exit 1; }

# the words of the firmware's makers, of which only the list is taken
replay redfish/v1/JsonSchemas/ schemas/
scaffold
python3 -I "$HERE/mend.py" "$work/src" "$work/roost/machines/$NAME.yaml" "$system"
publish MIT "2018 Chris Holcombe, (c) 2023 NVIDIA"

if [[ ${2-} == compare ]]; then
  rm -r "$work/roost/platforms/$NAME"
  cp -R "roost/platforms/$NAME" "$work/roost/platforms/$NAME"
  sed -i "s/^captures: .*/captures: [{sanitized: $NAME}, {machine: $NAME}]/" "$work/roost/platforms/$NAME/controllers/bmc/L1.yaml"
  tyto roost compare "$work/roost"
fi
