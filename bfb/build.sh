#!/usr/bin/env bash
# Makes local/belfry.bfb, or the file at --out. --with-system puts the system that it installs into it, and --files DIR the files
# of a directory, which the installer has as /files/NAME then. CONTAINER names the program for containers, such as podman
set -euo pipefail
files='' system='' out=''
usage() { echo "usage: build.sh [--with-system] [--files DIR] [--out FILE]" >&2; exit 2; }
while (($#)); do
  case $1 in
    --with-system) system=yes ;;
    --files) files=$(realpath -e -- "${2:?}"); shift ;;
    --out) out=$(realpath -- "${2:?}"); shift ;;
    *) usage ;;
  esac
  shift
done
cd "$(dirname "$0")"
[[ -n $out ]] || { mkdir -p ../local; out=$(realpath ../local/belfry.bfb); }
. ./versions.env
container=${CONTAINER:-}
for c in docker podman nerdctl; do [[ -n $container ]] || ! command -v "$c" > /dev/null || container=$c; done
[[ -n $container ]] || { echo "docker, podman or nerdctl is missing" >&2; exit 1; }

# Not through the container's standard output, of which nerdctl 2.4 loses the end. What the container writes belongs to whom the
# directory does, with root's docker and without
new=$(mktemp -d "$(dirname "$out")/bfb.XXXXXX")
trap 'rm -rf "$new"' EXIT
mounts=(-v "$PWD:/recipe:ro" -v "$new:/out")
[[ -z $files ]] || mounts+=(-v "$files:/files:ro")
"$container" run --rm --security-opt label=disable "${mounts[@]}" -e "WITH_SYSTEM=$system" -e TEST=yes "$DEBIAN" /recipe/make.sh
mv "$new/belfry.bfb" "$out"
ls -l "$out"
