#!/usr/bin/env bash
# What build.sh runs in a container of Debian's. No program for arm64 is run: packages are fetched and unpacked, and that is all
set -euo pipefail
recipe=$(dirname "$0")
. "$recipe/versions.env"
# from the start, as a container that failed is started again as it is
rm -rf /work
mkdir /work
cd /work
export DEBIAN_FRONTEND=noninteractive
dpkg --configure -a
stamp=$(date -u -d "${SNAPSHOT%T*}" +%s)

# the archive of that day, for this container and for arm64
from=http://snapshot.debian.org/archive
signed='check-valid-until=no signed-by=/usr/share/keyrings/debian-archive-keyring.gpg'
rm -f /etc/apt/sources.list.d/*
for s in "debian trixie" "debian trixie-updates" "debian-security trixie-security"; do
  # shellcheck disable=SC2086 # two words
  set -- $s
  echo "deb [$signed] $from/$1/$SNAPSHOT/ $2 main"
done > /etc/apt/sources.list
printf 'Acquire::Retries "5";\nAPT::Install-Recommends "false";\nDir::Log::Terminal "";\n' > /etc/apt/apt.conf.d/90-build
apt-get update -qq
apt-get install -qq -y ca-certificates curl binutils cpio python3 xz-utils zstd kmod > /dev/null
# the installer's test by the shell and the programs of busybox, of the same version as those for arm64 that go into the BFB
if [[ -n ${TEST:-} ]]; then
  apt-get install -qq -y busybox-static jq > /dev/null
  busybox sh "$recipe/test.sh"
fi

# As if for a computer with nothing on it, so that apt fetches all that the programs need
apt=$PWD/apt
mkdir -p "$apt/lists/partial" "$apt/archives/partial"
: > "$apt/status"
arm=(-o APT::Architecture=arm64 -o APT::Architectures=arm64 -o Dir::State::status="$apt/status" -o Dir::State::lists="$apt/lists"
  -o Dir::Cache::archives="$apt/archives" -o Dir::Cache::pkgcache= -o Dir::Cache::srcpkgcache= -o APT::Sandbox::User=root)
apt-get "${arm[@]}" update -qq
apt-get "${arm[@]}" install -qq -y --download-only linux-image-cloud-arm64 busybox-static curl jq mstflint tar xz-utils \
  > /dev/null
all=$PWD/all root=$PWD/root
mkdir "$all" "$root"
for p in "$apt"/archives/*.deb; do dpkg-deb --extract "$p" "$all"; done

mkdir -p "$root"/{bin,sbin,etc/ssl/certs,dev,proc,sys,run,tmp,mnt,files,lib/modules,usr/lib/aarch64-linux-gnu}
ln -s ../usr/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1 "$root/lib/ld-linux-aarch64.so.1"
install -m 755 "$all/usr/bin/busybox" "$root/bin/"
# with the libraries that each names, and that those name
add() {
  local from=$1 to=$2 lib
  [[ ! -e $root/$to ]] || return 0
  cp -L "$all/$from" "$root/$to"
  for lib in $(readelf -d "$root/$to" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do
    add "usr/lib/aarch64-linux-gnu/$lib" "usr/lib/aarch64-linux-gnu/$lib"
  done
}
for p in curl jq mstflint tar xz; do add "usr/bin/$p" "bin/$p"; done
# What the kernel does not have in it. The order is that in which they are loaded
version=$(ls "$all/usr/lib/modules")
depmod -b "$all/usr" "$version"
n=10
for m in virtio_net virtio_blk; do
  while read -r _ file; do
    name=$(basename "$file" .xz)
    # one that is in the kernel has no file, and one that two others need is there already
    if [[ $file != *.ko* ]] || compgen -G "$root/lib/modules/*-$name" > /dev/null; then continue; fi
    xz -dc "$file" > "$root/lib/modules/$n-$name"
    n=$((n + 1))
  done < <(modprobe -d "$all/usr" -S "$version" --show-depends "$m")
done
cp /etc/ssl/certs/ca-certificates.crt "$root/etc/ssl/certs/"
install -m 755 "$recipe/initramfs/init.sh" "$root/init"
cp "$recipe"/initramfs/{install,lease}.sh "$root/"
chmod 755 "$root/lease.sh"
printf 'IMAGE_URL=%s\nIMAGE_SHA512=%s\n' "$IMAGE_URL" "$IMAGE_SHA512" > "$root/etc/system.env"
if [[ -d /files ]]; then cp -RL /files "$root/"; fi
if [[ -n ${WITH_SYSTEM:-} ]]; then
  curl -fsSL --retry 3 -o "$root/files/system.tar.xz" "$IMAGE_URL"
  echo "$IMAGE_SHA512  $root/files/system.tar.xz" | sha512sum --quiet -c -
  sed -i 's,^IMAGE_URL=.*,IMAGE_URL=/files/system.tar.xz,' "$root/etc/system.env"
fi

find "$root" -exec touch -hd "@$stamp" {} +
(cd "$root" && find . | LC_ALL=C sort | cpio -o -H newc --reproducible -R 0:0 --quiet) | gzip -9n > initramfs.gz
# QEMU unpacks a kernel for arm64 before the firmware starts it. As it is it has 31 MB, which are pushed for a minute
gzip -9n < "$all/boot/vmlinuz-$version" > kernel.gz
curl -fsSL --retry 3 -o mlx-mkbfb "$MKBFB"
echo "$MKBFB_SHA256  mlx-mkbfb" | sha256sum --quiet -c -
# the = says that the arguments themselves follow, and not a file with them
python3 -I mlx-mkbfb --image kernel.gz --initramfs initramfs.gz --boot-args '=console=ttyAMA0 console=hvc0 panic=30' belfry.bfb
ls -l kernel.gz initramfs.gz
install -m 644 -o "$(stat -c %u /out)" -g "$(stat -c %g /out)" belfry.bfb /out/
