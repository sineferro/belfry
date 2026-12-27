#!/usr/bin/env bash
# versions.sh: writes common/versions.env from the two files in which Dependabot raises our images
set -euo pipefail
cd "$(dirname "$0")/.."
{
  echo "# Written by common/generate.sh, from compose.yaml and common/images/compose.yaml. A variable of your shell with the same"
  echo "# name comes before these"
  sed -nE 's/.*image: "?\$\{([A-Z]+):-([^}]+)\}.*/\1=\2/p' compose.yaml common/images/compose.yaml
} > common/versions.env
