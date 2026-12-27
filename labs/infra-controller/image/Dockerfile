# syntax=docker/dockerfile:1
# NVIDIA's Infra Controller from its public source, compiled once, and what its agent starts from. The project's own Dockerfiles
# begin at images of a registry that is not public, and its image for the agent has programs of NVIDIA's that are not open source,
# so these are ours:
#   controller  the controller and its command line. Also certificates, and a BMC's address
#   pxe         the project's HTTP server for machines, with what they start: iPXE, scout's system, and the installer of a disk
#   dhcp        Kea with the project's library, which asks the controller for each address
FROM rust:1.100.0-slim-trixie@sha256:24516ae4487ab804e3db145c93f7240e58e225587ab9b7c62ea31a218727bf67 AS src
ARG COMMIT=effa78de44079bc120d05ef52ce5831dbeb6c7ca
ARG IPXE_COMMIT=bbd7821bd42da5456ee068a471ef73d525ea26a1
RUN apt-get update && apt-get install -y --no-install-recommends \
  ca-certificates cmake g++ git libboost-dev liblzma-dev libprotobuf-dev libssl-dev libtss2-dev libudev-dev make perl pkg-config \
  protobuf-compiler
WORKDIR /src
RUN git init -q && git fetch -q --depth 1 https://github.com/dsx-ai-factory/infra-controller "$COMMIT" \
  && git checkout -q FETCH_HEAD
RUN git init -q /ipxe && cd /ipxe && git fetch -q --depth 1 https://github.com/ipxe/ipxe "$IPXE_COMMIT" \
  && git checkout -q FETCH_HEAD

FROM src AS build
ARG KEA_VERSION=3.0.5-isc20261026134027
RUN sh dev/docker/setup-kea-repository.sh && apt-get update && apt-get install -y --no-install-recommends \
  isc-kea-common=$KEA_VERSION isc-kea-hooks=$KEA_VERSION isc-kea-dev=$KEA_VERSION isc-kea-dhcp4=$KEA_VERSION \
  isc-kea-dhcp6=$KEA_VERSION
# the queries are checked against files in the source, not against a database
ENV SQLX_OFFLINE=true CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0
RUN --mount=type=cache,target=/usr/local/cargo/registry --mount=type=cache,target=/usr/local/cargo/git \
  --mount=type=cache,target=/target \
  cargo build --locked --target-dir /target -p carbide-api -p nico-admin-cli -p bmc-driver-validator \
    -p carbide-scout -p carbide-libmlx -p carbide-pxe -p carbide-dhcp --lib --bins \
  && cd /target/debug && install -s -D -t /out/controller carbide-api nico-admin-cli bmc-validate \
  && install -s -D -t /out/scout forge-scout mlx-firmware-supervisor \
  && install -s -D -t /out/pxe carbide && install -s -D -t /out/dhcp libdhcp.so

FROM src AS ipxe
RUN apt-get update && apt-get install -y --no-install-recommends patch \
  && cd /ipxe && cp /src/pxe/ipxe/local/*.h src/config/local/ \
  && for p in 0001-efi-Add-TPM-measurement-API-via-TCG-v1-and-TCG-v2-EF 0003-efi-prevent-load-image-watchdog-timeout \
    0004-http-ipv6-source; do patch --batch -p1 --forward -i "/src/pxe/ipxe/local/$p.patch" || exit 1; done \
  && cd src && make -j "$(nproc)" bin-x86_64-efi/snponly.efi EMBED=/src/pxe/ipxe/local/embed.ipxe VERSION=lab

# Debian's free packages alone, of one day. Of these are three systems for the machines, each in memory:
#   scout.efi        starts first, and fetches scout.squashfs
#   scout.squashfs   the system with the project's agent and its scripts as they are
#   qcow-imager.efi  writes a system to the disk by the project's script
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS base
ARG SNAPSHOT=20261220T000000Z
ENV DEBIAN_FRONTEND=noninteractive
RUN rm -f /etc/apt/sources.list.d/* && for s in "debian trixie" "debian trixie-updates" "debian-security trixie-security"; do \
      set -- $s; echo "deb [check-valid-until=no] http://snapshot.debian.org/archive/$1/$SNAPSHOT/ $2 main"; done \
      > /etc/apt/sources.list \
    && printf 'path-exclude=/usr/share/doc/*\npath-include=/usr/share/doc/*/copyright\npath-exclude=/usr/share/man/*\n%s\n' \
      'path-exclude=/usr/share/locale/*' > /etc/dpkg/dpkg.cfg.d/90small \
    && printf 'Acquire::Retries "5";\n' > /etc/apt/apt.conf.d/90retries \
    && ln -s /bin/true /usr/local/sbin/update-initramfs && apt-get update \
    && apt-get install -y --no-install-recommends linux-image-amd64 systemd systemd-sysv systemd-resolved systemd-timesyncd \
      libnss-resolve udev dbus kmod iproute2 procps util-linux login curl ca-certificates cpio zstd tpm2-tools

FROM base AS loader
COPY --from=src /src/pxe/mkosi.profiles/scout-loader-x86_64/mkosi.extra/ /
COPY --from=src /src/pxe/mkosi.extra/etc/systemd/network/ /etc/systemd/network/
COPY --from=src /src/pxe/common_files/scout-loader-rclocal /etc/rc.local
COPY --from=src /src/pxe/common_files/forge-scout-network.sh /opt/forge/
COPY rc-local.service /etc/systemd/system/
RUN chmod 755 /etc/rc.local /opt/forge/forge-scout-network.sh \
    && systemctl enable systemd-networkd systemd-resolved systemd-timesyncd rc-local

FROM base AS scout
RUN apt-get install -y --no-install-recommends cloud-init dmidecode efibootmgr file freeipmi-tools ipmitool iputils-ping jq \
      lldpd hdparm nvme-cli sg3-utils openssh-client pciutils smartmontools lshw rdma-core ibverbs-utils ibverbs-providers \
      bind9-host net-tools fdisk parted e2fsprogs mdadm lvm2 libtss2-esys-3.0.2-0t64 libtss2-tctildr0t64 libssl3t64
COPY --from=src /src/pxe/mkosi.extra/etc/systemd/network/ /etc/systemd/network/
COPY --from=src /src/pxe/mkosi.profiles/scout-oss-x86_64/mkosi.extra/etc/systemd/ /etc/systemd/
COPY --from=src /src/pxe/mkosi.profiles/scout-oss-x86_64/mkosi.extra/etc/modprobe.d/ /etc/modprobe.d/
COPY --from=src /src/pxe/mkosi.profiles/scout-oss-x86_64/mkosi.extra/usr/local/ /usr/local/
COPY --from=src /src/pxe/mkosi.profiles/scout-oss-x86_64/mkosi.extra/opt/forge/ /opt/forge/
COPY --from=src /src/pxe/common_files/load_modules.sh /src/pxe/common_files/forge-scout-network.sh /opt/forge/
COPY --from=src /src/crates/scout/misc/forge-scout.service /usr/lib/systemd/system/
COPY --from=build /out/scout/ /opt/forge/
COPY 99-nico-scout.cfg /etc/cloud/cloud.cfg.d/
COPY nvme-qemu /tmp/nvme-qemu
RUN dpkg-divert --local --rename --divert /usr/sbin/nvme.distrib --add /usr/sbin/nvme \
    && install -m 755 /tmp/nvme-qemu /usr/sbin/nvme
RUN rm /opt/forge/dcgmi-pre.sh && chmod 755 /opt/forge/*.sh /opt/forge/forge-scout \
    && sed -i -E '/^[[:space:]]*-[[:space:]]*(power_state_change|resizefs)[[:space:]]*$/d' /etc/cloud/cloud.cfg \
    && echo 'DAEMON_ARGS="-M 1"' > /etc/default/lldpd \
    && systemctl enable systemd-networkd systemd-resolved systemd-timesyncd lldpd forge-scout \
    && ! ldd /opt/forge/forge-scout | grep "not found"

FROM base AS imager
RUN apt-get install -y --no-install-recommends cloud-guest-utils dmidecode e2fsprogs xfsprogs efibootmgr fdisk file gdisk jq \
      lvm2 nvme-cli parted pciutils qemu-utils
COPY --from=src /src/pxe/mkosi.profiles/qcow-imager/mkosi.extra/ /
COPY --from=src /src/pxe/mkosi.extra/etc/systemd/network/ /etc/systemd/network/
COPY --from=src /src/pxe/common_files/disk_imaging.sh /opt/forge/
RUN chmod 755 /opt/forge/disk_imaging.sh \
    && systemctl enable systemd-networkd systemd-resolved systemd-timesyncd systemd-time-wait-sync disk-imaging

FROM base AS pack
RUN apt-get install -y --no-install-recommends squashfs-tools systemd-ukify systemd-boot-efi binutils
COPY --from=loader / /loader/
COPY --from=scout / /scout/
COPY --from=imager / /imager/
COPY pack.sh /pack.sh
RUN sh /pack.sh

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS controller
RUN apt-get update && apt-get install -y --no-install-recommends \
  ca-certificates curl ipmitool jq libtss2-mu-4.0.1-0t64 openssl socat \
  && rm -rf /var/lib/apt/lists/*
COPY --from=build /out/controller/ /usr/local/bin/

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS pxe
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl libssl3t64 libudev1 \
  libtss2-esys-3.0.2-0t64 libtss2-tctildr0t64 libtss2-mu-4.0.1-0t64 && rm -rf /var/lib/apt/lists/*
COPY --from=src /src/pxe/templates/ /opt/carbide/pxe/templates/
COPY --from=src /src/pxe/scout-firmware-scripts/ /opt/carbide/scout-firmware-scripts/
COPY --from=pack /out/ /forge-boot-artifacts/blobs/internal/x86_64/
COPY --from=ipxe /ipxe/src/bin-x86_64-efi/snponly.efi /forge-boot-artifacts/blobs/internal/x86_64/ipxe.efi
COPY --from=build /out/pxe/carbide /opt/carbide/carbide
WORKDIR /opt/carbide
ENTRYPOINT ["/opt/carbide/carbide", "-s", "/forge-boot-artifacts"]

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS dhcp
ARG KEA_VERSION=3.0.5-isc20261026134027
COPY --from=src /src/dev/docker/ /tmp/kea/
RUN sh /tmp/kea/setup-kea-repository.sh && apt-get update && apt-get install -y --no-install-recommends \
  isc-kea-common=$KEA_VERSION isc-kea-hooks=$KEA_VERSION isc-kea-dhcp4=$KEA_VERSION \
  && rm -rf /var/lib/apt/lists/* \
  && mkdir -p /run/kea /var/lib/kea && sh /tmp/kea/configure-kea-runtime.sh && rm -rf /tmp/kea
COPY --from=build /out/dhcp/libdhcp.so /usr/lib/kea/hooks/libdhcp.so
RUN ! ldd /usr/lib/kea/hooks/libdhcp.so | grep "not found"
ENV KEA_HOOKS_PATH=/usr/lib/kea/hooks
ENTRYPOINT ["/usr/sbin/kea-dhcp4", "-c", "/etc/kea/kea-dhcp4.conf"]
