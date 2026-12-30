#!/usr/bin/env bash
# Starts a lab as its page says, and says by the step's outputs how to reach it
set -euo pipefail
belfry=$(cd "$(dirname "$0")/../../.." && pwd)
fail() { echo "::error::$*"; exit 1; }

command -v docker > /dev/null || fail "this needs docker, which the runner does not have"
[[ $(uname -sm) == 'Linux x86_64' ]] || fail "a lab needs a runner with Linux on amd64"
dir=$belfry/labs/$INPUT_LAB
[[ $INPUT_LAB =~ ^[a-z0-9-]+$ && -e $dir/lab.yaml ]] ||
  fail "lab: '$INPUT_LAB' is none of $(cd "$belfry/labs" && printf '%s ' */ | sed 's#/##g')"

if grep -q '^kvm: true' "$dir/lab.yaml"; then
  if [[ ! -e /dev/kvm ]]; then
    echo "::warning::This runner has no /dev/kvm, so the lab's machines run in software, which is much slower"
    KVM=no "$belfry/common/generate.sh" "$INPUT_LAB"
  # the machines do not run as root. A runner of GitHub's own is thrown away after the job, and any other is not ours to change
  elif [[ ${RUNNER_ENVIRONMENT:-} == github-hosted ]]; then sudo chmod a+rw /dev/kvm
  fi
fi
echo "dir=$dir" >> "$GITHUB_STATE"
cd "$dir"
docker compose up -d --wait || { docker compose logs --no-color --tail 100; fail "the lab did not start"; }
# shellcheck source=../../../common/lib.sh
LAB_DIR=$dir . "$belfry/common/lib.sh"
cat >> "$GITHUB_OUTPUT" <<END
dir=$dir
address=$ADDRESS
username=$BMC_USER
password=$BMC_PASSWORD
END
echo "The lab $INPUT_LAB runs. The first BMC answers Redfish at https://$ADDRESS:10001"
