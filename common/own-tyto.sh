#!/usr/bin/env bash
# own-tyto.sh TYTO: an image of parliament's whose tyto is that of the image TYTO, under the name belfry-parliament. A lab has its
# tyto in parliament's image, so this tries another: PARLIAMENT=belfry-parliament
set -euo pipefail
. "$(dirname "$0")/versions-or-own.sh"
docker build -q -t belfry-parliament - <<EOF
FROM $PARLIAMENT
COPY --from=$1 /usr/local/bin/tyto /usr/local/bin/tyto
EOF
