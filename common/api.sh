#!/usr/bin/env bash
# ./api PATH [JSON] in the directory of a lab: asks parliament's API, by which you break things. With JSON it does something,
# without it reads
set -euo pipefail
LAB_DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$LAB_DIR/../../common/lib.sh"
[[ -n ${1:-} ]] || { echo "usage: $0 PATH [JSON], such as $0 status" >&2; exit 2; }
# what is refused has its reason in the answer
api "$1" --no-fail --fail-with-body ${2:+-d "$2"}
