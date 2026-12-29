#!/bin/busybox sh
# What udhcpc runs: takes what the network offers. It gives subnet, router, dns and the others by their names
# shellcheck disable=SC2154
[ "$1" = bound ] || exit 0
ip addr add "$ip/${mask:-24}" dev "$interface"
for r in $router; do ip route add default via "$r" dev "$interface" 2> /dev/null; done
for d in $dns; do echo "nameserver $d" >> /etc/resolv.conf; done
: > "/run/lease.$interface"
