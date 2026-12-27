# What the lab adds to parliament's image: ibsim and OpenSM, which its InfiniBand needs, and the disk of the machines. parliament
# starts the two programs itself, so they have to be beside it. Both are flightpath's, with their libraries. All is Debian 13's
ARG PARLIAMENT
ARG FLIGHTPATH

FROM ${FLIGHTPATH} AS flightpath

FROM ${PARLIAMENT}
USER 0:0
COPY --from=flightpath /usr/bin/ibsim /usr/bin/
COPY --from=flightpath /usr/sbin/opensm /usr/sbin/
COPY --from=flightpath /usr/lib/umad2sim/ /usr/lib/umad2sim/
COPY --from=flightpath /usr/lib/x86_64-linux-gnu/libibmad.so.5 /usr/lib/x86_64-linux-gnu/libibumad.so.3 \
  /usr/lib/x86_64-linux-gnu/libopensm.so.9 /usr/lib/x86_64-linux-gnu/libosmcomp.so.5 \
  /usr/lib/x86_64-linux-gnu/libosmvendor.so.5 /usr/lib/x86_64-linux-gnu/libwrap.so.0 /usr/lib/x86_64-linux-gnu/
COPY --from=flightpath /usr/share/doc/ibsim/ /usr/share/doc/ibsim/
# The disk that parliament makes the machines' from: Debian's cloud image `generic`, whose kernel has IP over InfiniBand
# too, which that of `genericcloud` has not
WORKDIR /guest
WORKDIR /
ADD --chmod=0444 --checksum=sha256:92a8719093c4412930e76414d0a45cda31015dad9a655654a7b30e5aa59ac745 \
  https://cloud.debian.org/images/cloud/trixie/20261217-2695/debian-13-generic-amd64-20261217-2695.qcow2 /guest/disk.img
USER 1000:1000
