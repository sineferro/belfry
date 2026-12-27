"""A small SNTP server (RFC 4330) that gives the time of this machine; for a lab without NTP."""
import socket, struct, sys, time


def stamp(t):
    t += 2208988800
    return struct.pack("!II", int(t), int(t % 1 * 2**32))


s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind((sys.argv[1], 123))
while True:
    q, peer = s.recvfrom(512)
    now = stamp(time.time())
    if len(q) >= 48:
        version = q[0] & 0x38
        s.sendto(bytes([version | 4, 2, q[2], 0xEC]) + struct.pack("!II", 0, 66) + socket.inet_aton("127.127.1.0")
                 + now + q[40:48] + now + stamp(time.time()), peer)
