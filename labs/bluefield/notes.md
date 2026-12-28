# A server with a BlueField card: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The site, by parliament, and the server: its BMC, and a virtual machine |
| `dpu` | The card's BMC, by tyto, and the card's computer: a virtual machine for arm64, which runs in software on any computer |
| `card` | The card itself, by cuckoo |
| `make` | Makes the BFB, fetches the card's system, and ends |
| `files` | Has the BFB, the system and the firmware for the server and for the installer |
| `dns` | Answers what the server asks of DNS |
| `disk` | Fetches Debian's image for the server, and ends |
| `cards` | Waits until the card is there, and ends |

The four functions of the card are Unix sockets in the volume `cards`, two at each computer:

| Socket | At | In that computer |
|---|---|---|
| `bf3` | The server | The network port, `enp1s0np0` |
| `bf3.rshim` | The server | The function for `rshim` |
| `bf3.port` | The card's computer | The port at the cable |
| `bf3.server` | The card's computer | The port at the server |

`bf3.console`, `bf3.log`, `bf3.net` and `bf3.net-peer` are what `rshim` has beside them: the console, the lines of
`/dev/rshim0/misc`, and the two ends of `tmfifo_net0`. `control` is used from both sides. The tyto of the card's computer learns
there that a push has begun or has come to its end. The tyto of the server says there which card is in the slot, before the server
gets it.

| File | What it says |
|---|---|
| `site.yaml` | The rack, the server, the card in its slot, and what the two share |
| `vm.yaml` | The two functions that the server has, and `control` |
| `card/card.yaml` | The card, for cuckoo |
| `card/vm.yaml`, `card/start.sh` | The card's computer, and its disk with the first system |
| `card/fetch.sh`, `card/nic.b64` | What `make` does, and an image for the network port that has no firmware in it |
| `machine/`, `user-data` | What the server gets at its first boot, with `bf.cfg` for the push |

## Tricks

- **The card's computer is beside parliament's half, not in it.** A lab of parliament's v0.6.0 gives all of its machines amd64 and
  a tap. So tyto runs the card in a container of its own, and `site.yaml` joins it by `attach`.
- **The serial number and the MAC address are said once,** in `tool.yaml`. cuckoo shows them to the server, tyto at the card's
  BMC, and parliament has the server's BMC show the serial number.
- **The MAC address is no free choice.** Of an address parliament tells the server only once the card has another than at the
  start. Until then the server has one that parliament draws from the names of the site and the address in the roost, and tells
  the card that one. If the card began with any other, it would become another card at the server's first start, for which its
  computer is held and reset. After a change of a name or of that address, `./test.sh` says that the card is not the same at three
  places. The new address is in the log of `card`, in the line with `card/identity`.
- **`control` is at one slot,** though the server has two functions of the card, as tyto takes it for one slot of a part.
- **Another card restarts the card's computer,** as that has two functions of the card, which cannot become another one while
  somebody has it. cuckoo has it held, is the other card then, and has it reset.
- **The first system has a second partition** with what cloud-init reads, as parliament gives its machines. A push
  overwrites both.
- **The matches of `network-config` go by name.** The port to the server has a name that also fits the one for all others, so it
  is `1-server`, which comes first.
- **The card's flash is in a volume,** as a push is a file there, and memory would hold it twice.
- **`net.unix.max_dgram_qlen`** is raised for `card` and `dpu`. Their network with the server is a socket that loses frames when
  more wait than Linux lets it have, 10 in a new container.
- **An image for the network port** is made by cuckoo's `mkimage`, which says how in [its
  guide](https://github.com/sineferro/cuckoo/blob/main/docs/guides/bluefield.md). This one has version 32.99.2000 for the board
  `SIM0000000006`. Another board's is refused.
- **bfb-install ends with 0** even if the installation failed, so the test reads its last line.

## The card's BMC on real firmware

We tried the installer's step for the BMC on Aspeed's public OpenBMC image for its evaluation board, v11.01, which tyto ran in
QEMU on 2026-12-28. The firmware took the file, the same image under another version, by its `HttpPushUri`. Then it started
itself again, and its task was gone with that. The installer took that for the end, asked the BMC for its version, and told both
the new one and the one before. In another trial, without the installer, the task said `Completed` two seconds after the file had
arrived, and the BMC went away 15 seconds later. So the installer now waits for that before it says how the update ended or starts
the BMC itself, which `bfb/test.sh` holds against an imitation of such a BMC alone. The lab has the simulated BMC all the same,
which is up sooner.
