#!/usr/bin/env bash
# Makes the PCI layout of roost/platforms/vr-nvl72 again from NVIDIA's listings, with roost or tyto
set -euo pipefail
cd "$(dirname "$0")/../.."
commit=b48f03a8ca189bd7aa6931b9206204f88d94a73c
from=https://raw.githubusercontent.com/NVIDIA/k8s-test-infra/$commit/tests/hardware-captures/vr-nvl72/node-a
layout=roost/platforms/vr-nvl72/pci/host/L1.yaml
in=$(mktemp -d)
trap 'rm -rf "$in"' EXIT
if command -v roost > /dev/null; then pci=(roost pci); else pci=(tyto roost pci); fi

curl -sSf "$from/pci-all-functions.txt" -o "$in/functions" "$from/host-pci-hierarchy.txt" -o "$in/paths"
sha256sum -c --quiet << SUMS
f10130dd257450d01eb09070b15b09ad5b4f0682457ee79743da57fc50136ade  $in/functions
8a9f8ece08943122b198e7e4630deee23556f4a5f4476a7e0237325b6efa24c9  $in/paths
SUMS
parts=(
  0002:81:00.0=gpu0 0002:c1:00.0=gpu1 000a:81:00.0=gpu2 000a:e1:00.0=gpu3
  0001:03:00.0=nic0 0003:01:00.0=nic1 0004:03:00.0=nic2 0006:01:00.0=nic3
  0009:03:00.0=nic4 000b:01:00.0=nic5 000c:03:00.0=nic6 000e:01:00.0=nic7
  0005:41:00.0=dpu0 0005:41:00.1=dpu0 000d:41:00.0=dpu1 000d:41:00.1=dpu1
  0001:06:00.0=drive0 0004:06:00.0=drive1 0009:06:00.0=drive2 000a:a1:00.0=drive3 000c:06:00.0=drive4
)
"${pci[@]}" --roost roost --replace --platform vr-nvl72 --computer host --name L1 --parts "$(IFS=,; echo "${parts[*]}")" \
  --from "a Vera Rubin NVL72 compute tray, as NVIDIA published it" "$in/functions" "$in/paths"
{
  echo '# SPDX-License-Identifier: Apache-2.0'
  echo '# Copyright 2024-2026 NVIDIA CORPORATION. Changed: converted by third-party/nvidia-k8s-test-infra/make.sh'
  cat "$layout"
} > "$in/layout"
cat "$in/layout" > "$layout"
# roost keeps it to its owner, and the container of compose.yaml is another user
chmod 0644 "$layout"
