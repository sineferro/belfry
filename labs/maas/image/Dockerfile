# MAAS from the packages of its project, on Ubuntu with systemd, as its service files and the control of its DHCP server need it.
# Both archives are taken as they were at SNAPSHOT, so the same packages come each time
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd
ARG SNAPSHOT=20261220T000000Z
ARG KEY=3AB6DCF1F234E78DAA9C104204E7FDC5684D4A1C
ENV container=docker
RUN set -eux; \
  export DEBIAN_FRONTEND=noninteractive; \
  apt-get update; \
  apt-get install -y --no-install-recommends ca-certificates curl gpg; \
  curl -sSfL --retry 3 "https://keyserver.ubuntu.com/pks/lookup?op=get&options=mr&search=0x$KEY" \
    | gpg --dearmor > /usr/share/keyrings/maas.gpg; \
  gpg --show-keys --with-colons /usr/share/keyrings/maas.gpg | grep -q "^fpr:*$KEY:$"; \
  sed -i "s|^URIs: .*|URIs: https://snapshot.ubuntu.com/ubuntu/$SNAPSHOT|" /etc/apt/sources.list.d/ubuntu.sources; \
  echo "deb [signed-by=/usr/share/keyrings/maas.gpg] \
https://snapshot.ppa.launchpadcontent.net/maas/3.8/ubuntu/$SNAPSHOT resolute main" > /etc/apt/sources.list.d/maas.list; \
  apt-get update; \
  apt-get install -y --no-install-recommends systemd-sysv dbus sudo jq maas-region-api maas-dns maas-rack-controller; \
  rm -rf /var/lib/apt/lists/*
COPY setup.sh /usr/local/sbin/
COPY setup.service /etc/systemd/system/
# chrony does not start in a container by itself. Without the right to set the clock it only tells the time, to the machines
RUN systemctl enable setup.service && systemctl mask tmp.mount && mkdir /etc/systemd/system/chrony.service.d \
  && printf '[Unit]\nConditionVirtualization=\n' > /etc/systemd/system/chrony.service.d/container.conf
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
