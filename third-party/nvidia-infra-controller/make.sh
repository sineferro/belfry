#!/usr/bin/env bash
# Makes roost/machines/bluefield-3.yaml again from the answers of a BlueField-3 that NVIDIA published, with roost. It replays them
# as a BMC, captures and sanitizes that, and writes the machine
set -euo pipefail
cd "$(dirname "$0")/../.."
HERE=$PWD/third-party/nvidia-infra-controller
commit=f60d90dd2919ad1d1efcaedddae1baeb2ca993dd
known=e2595990d731ca8d053004affd16b3fc880213834806b46ae196c603f3097ba1
NAME=bluefield-3 FAMILY=bluefield-3
# shellcheck source=../convert.sh
. third-party/convert.sh

if [[ -n ${DUMPS-} ]]; then cp "$DUMPS/nvidia_dpu.tar.gz" "$work/"
else
  curl -sSfL -o "$work/nvidia_dpu.tar.gz" \
    "https://raw.githubusercontent.com/dsx-ai-factory/infra-controller/$commit/crates/bmc-mock/nvidia_dpu.tar.gz"
fi
sha256sum -c --quiet <<< "$known  $work/nvidia_dpu.tar.gz"
tar -xzf "$work/nvidia_dpu.tar.gz" -C "$work/src"

# the schemas, of which only the lists are taken
replay redfish/v1/JsonSchemas/ redfish/v1/schema/
scaffold
python3 -I "$HERE/mend.py" "$work/src" "$work/roost/machines/$NAME.yaml"
publish "Apache-2.0 AND BSD-3-Clause" "2026 NVIDIA CORPORATION & AFFILIATES, DMTF, OpenBMC"
