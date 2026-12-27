# Warewulf from the package of its project, on Rocky Linux with systemd, as `wwctl configure` starts its services by it
FROM rockylinux/rockylinux:9.9.20261112.0@sha256:bb5755f96bec05ff26165e779ec843d7167544be9e50770508f307019a6d05c4
ARG VERSION=4.7.3
ARG SHA256=f6654578a3129c0ca901455076004b28f3dced9d124c7800d38173a4925bfd70
ENV container=docker
RUN set -eux; \
  curl -sSfLo /tmp/warewulf.rpm --retry 3 \
    "https://github.com/warewulf/warewulf/releases/download/v$VERSION/warewulf-$VERSION-1.el9.x86_64.rpm"; \
  echo "$SHA256  /tmp/warewulf.rpm" | sha256sum -c -; \
  dnf install -y systemd dhcp-server tftp-server cpio openssh-clients initscripts-service pigz /tmp/warewulf.rpm; \
  dnf clean all; \
  rm /tmp/warewulf.rpm; \
  systemctl enable warewulfd
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
