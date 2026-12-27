#!/usr/bin/env bash
# generate.sh [LAB...]: writes what others write from. common/versions.env, from the files in which Dependabot raises our images,
# and by parliament its half of the compose files, of these labs or of all, into labs/LAB/parliament. After a change of an image,
# of a lab.yaml, or of what it names. `make check` says if somebody forgot. With KVM=no the machines run in software, for a
# computer without /dev/kvm: that is for your own use, and is not committed
set -euo pipefail
cd "$(dirname "$0")/.."
common/versions.sh
. common/versions-or-own.sh # so a build of your own can write it
if (($# == 0)); then set -- labs/*/; fi
new=$(mktemp -d)
trap 'rm -rf "$new"' EXIT
for lab in "$@"; do
  lab=labs/$(basename "$lab")
  mkdir "$new/parliament"
  # out by a pipe, as the user of the container may be none that can write here
  docker run --rm --network none --tmpfs /tmp -v "$PWD/$lab:/lab:ro" -w /lab "$PARLIAMENT" \
    sh -euc 'cp -r . /tmp/lab; [ "$1" != no ] || sed -i "s/^kvm: true/kvm: false/" /tmp/lab/lab.yaml
      cd /tmp/lab; parliament lab compose lab.yaml --out /tmp/out >&2; tar -C /tmp/out -c .' sh "${KVM:-}" |
    tar -C "$new/parliament" -x --no-same-permissions
  # what a lab wants of its machines that no key of lab.yaml says yet
  if [[ -e $lab/vm.yaml ]]; then
    for vm in "$new"/parliament/config/vm-*.yaml; do cat "$lab/vm.yaml" >> "$vm"; done
  fi
  rm -rf "$lab/parliament"
  mv "$new/parliament" "$lab/parliament"
done
