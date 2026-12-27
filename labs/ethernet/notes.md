# Two servers, two switches, and cables that fail: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The rack, by parliament: two servers with a BMC and a machine each, and three switches. [flightpath](https://github.com/sineferro/flightpath) runs inside parliament and carries the frames of the cards by the cables that are in. Each of its switches speaks LLDP |
| `card-1-1` to `card-2-2` | cuckoo, one for each card: `card-2-1` is the one in slot 1 of `server-2`. It is a PCI card of the ConnectX-7 family to the machine's kernel |
| `disk`, `cards` | They end before the machines start. The first fetches the machines' disk, and the second waits for the cards |

| File | What it says |
|---|---|
| `site.yaml`, `roost/` | The rack with its feeds and cables, and the two kinds of hardware in it. All of it is invented |
| `ethernet.yaml` | The Ethernet, and the sockets that the cards' cables are |
| `card.yaml` | The cards. The serial number, MAC and GUID of each are in `tool.yaml` |
| `user-data` | The bond, and what is installed in the machines at their first boot |

## Tricks

**The tools' behaviour:**

- **The ports in `site.yaml` have Linux's names for the cards**, so what lldpd says can be compared as it is. A card in another
  slot has another name.
- **The first card is the bond's primary.** Without that the bond of `server-1` had taken the second card, which came up first.

**Gaps in the simulator:**

- **The bond has one active card.** The switches have no LACP and no MLAG, so a bond that uses both cards at once has nobody to
  agree with.
- **`tool.yaml` sets `net.unix.max_dgram_qlen` to 512** for the lab and the cards. The cable between a card and its switch is
  a pair of sockets, and in a new container Linux lets 10 frames wait at each. A card sends more than that at once. Without the
  setting `ethtool -S` counted what was lost as `tx_discards_phy`, and iperf3 sent some 500 segments again in 5 s.
- **A cable that loses frames shows in no counter of the card.** flightpath loses them, and cuckoo does not know. What you see
  is echoes that are missing.
- The BMCs do not show the cards, nor the switches their ports.
