#!/usr/bin/env bash
# In the container `make`, once: our BFB by its recipe, the system that it installs, which the card has at first too, and two
# files in the place of firmware. All of it goes to /out, which a web server gives to the server and the card
set -euo pipefail
[[ ! -e /out/made ]] || exit 0
/recipe/make.sh # leaves curl and xz here too
# shellcheck source=../../../bfb/versions.env
. /recipe/versions.env
curl -fsSL --retry 3 -o /out/system.tar.xz "$IMAGE_URL"
echo "$IMAGE_SHA512  /out/system.tar.xz" | sha512sum --quiet -c -
rm -rf /tmp/first # of a start that failed
mkdir /tmp/first
tar -C /tmp/first -xJf /out/system.tar.xz
cp --sparse=always /tmp/first/*.raw /out/first.raw
base64 -d /card/nic.b64 | gunzip > /out/nic.bin
echo 'example BMC 1' > /out/bmc.bin
chmod 0644 /out/*
touch /out/made
