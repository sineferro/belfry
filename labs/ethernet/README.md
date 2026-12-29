# Two servers, two switches, and cables that fail

Two servers have two simulated network cards each, and each card is cabled to another Ethernet switch. LLDP says if the cables
are where the plan has them. Then traffic runs while a cable comes out, a switch loses its power, and two cables are swapped,
and last a cable loses frames. Nothing of the simulation is installed in the machines: the cards' driver and the bond are the
Linux kernel's own, and lldpd and iperf3 are Debian's.

```
cd labs/ethernet
docker compose up -d --wait
./ssh 1 lldpcli show neighbors
```

The first time `./ssh` waits for about a minute, while the machines boot and install lldpd. Then you see which switch each card is
cabled to. Now [break something](#try-it). `./test.sh` does it all by itself and checks it, and `docker compose down -v` ends the
lab.

[mpi](../mpi) has InfiniBand in the place of the Ethernet.

## The network

```
  server-1 ------ leaf-1
            \  /        \
             \/          spine-1
             /\         /
            /  \       /
  server-2 ------ leaf-2
```

| Card | Switch and port |
|---|---|
| `server-1`, `enp1s0np0` | `leaf-1`, `swp1` |
| `server-1`, `enp2s0np0` | `leaf-2`, `swp1` |
| `server-2`, `enp1s0np0` | `leaf-1`, `swp2` |
| `server-2`, `enp2s0np0` | `leaf-2`, `swp2` |

`enp1s0np0` is the card in slot 1, as Linux names it, and `enp2s0np0` the one in slot 2. In each machine the two are one bond,
`bond0`, with the address `10.80.0.1` or `10.80.0.2`. One card has all the traffic: the first, as long as it has a link. If the
two machines use different leaves, their traffic goes by the spine.

The rack has two feeds of power. `leaf-1` hangs on `feed-1` and `leaf-2` on `feed-2`. The servers and the spine hang on both.

## What the test does

| Step | What happens | What we saw |
|---|---|---|
| Cabling | The test asks lldpd in each machine which switch and port each card is at, and compares that with `site.yaml` | All four are right |
| Traffic | iperf3 sends from `server-2` to `server-1` over the bonds, held to 50 Mbit/s. The first card counts the bytes | It has them all |
| A cable | The first cable of `server-1` comes out, and goes back in | The card has no link, and the bond takes the second one. The machines are at different leaves then, and the traffic goes on by the spine. Once the cable is back, so is the bond. The gap was 0.1 to 0.6 s |
| A switch | `feed-1` fails, and `leaf-1` with it. Then the feed comes back | Both servers go on, by `leaf-2`, and come back to `leaf-1`. The gap was 0.1 to 0.5 s |
| A swap | The plug of the second card of `server-1` changes places with that of the first card of `server-2`, so that each server has both cards at one leaf | All links are up and the traffic goes on, so nobody would notice, but a leaf that fails would now cut off a server. LLDP finds two cards at the wrong port. The plugs change places again, and all four are right. The gap was 0.1 to 0.6 s |
| A bad cable | The first cable of `server-1` loses a tenth of the frames, each way. Then the test tells the bond to take the other card | The link stays up, so the bond stays with the bad cable: 162 of 200 echoes came back. By the other card all 200 did |

In each of the three steps in the middle one TCP connection has to hold from the begin to the end. A gap is the longest time in
which nothing arrived, in tenths of a second, here of three runs. **The gaps come from the settings of the bond and from your
computer, and say nothing about real networks.** Nor does any rate here.

## Try it

Log in to the first machine, and look at what an engineer would look at:

```
./ssh 2 true      # waits until the second one is ready too
./ssh 1
lldpcli show neighbors
cat /proc/net/bonding/bond0
ping 10.80.0.2
```

`./ssh 2` is the second machine. In another terminal, break things while the ping runs. `./api` asks parliament, which has
the cables and the power:

```
./api facts/path '{"path": "server-1-cable-1", "out": true}'                 # pull a cable. false puts it back
./api facts/feed '{"feed": "feed-1", "on": false}'                           # leaf-1 loses its power. true gives it back
./api facts/link '{"link": "server-1/enp1s0np0", "loss": 0.1}'               # lose a tenth of the frames. 0 ends it
./api facts/link '{"link": "server-1/enp1s0np0", "delay": "5ms"}'            # 5 ms more each way. "0s" ends it
./api facts/link '{"link": "server-1/enp1s0np0", "to": "leaf-1/swp3"}'       # move the plug to a free port. It was at leaf-1/swp1
```

The other cables are `server-1-cable-2`, `server-2-cable-1`, `server-2-cable-2`, `leaf-1-spine-1` and `leaf-2-spine-1`.

**A switch that hangs** is worse than one without power, as the link stays up:

```
./api networks/fault '{"network": "lan", "kind": "switch-stop", "of": "leaf-1", "on": true}'       # false ends it
```

The bond looks at the link alone, so it stayed with the first card, and no echo came back. It can ask the other machine by ARP
instead. End the fault, and say this in the first machine, and in the second the same with `10.80.0.1`:

```
ip link set bond0 type bond miimon 0
ip link set bond0 type bond arp_interval 200 arp_ip_target 10.80.0.2
```

With that, 35 of 40 echoes came back while the switch hung, and both machines had gone to the second card.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab.

| What | Where |
|---|---|
| The servers | `./ssh 1` and `./ssh 2`, as root |
| Their BMCs | `https://172.30.0.10:10003` for `server-1`, and `:10004` for `server-2`, user `admin`, password `example-password-1` |
| What the switches tell | `./ssh 1 lldpcli show neighbors` |

## What it needs

- What [every lab](../../README.md#run-a-lab) needs.
- The internet. The machines' disk and packages come from Debian, the disk at each `up`.
- 3 GB of free memory, of which the machines have 1 GiB each, and 4 GB of free disk.
- Time: from `up` to the first look inside it took 1.5 minutes with KVM, and about 2.5 minutes
  [without](../../README.md#without-kvm). `up` took 17 s, and `test` 2.5 minutes, of which 98 s were the first boot of the
  machines.

## Tricks

[notes.md](notes.md) says what runs in which container, and what the lab does so that it works, and why.

## Versions and licences

Run on 2026-12-29 with the released images, parliament v0.6.0 and its tyto v0.16.0 among them, on Ubuntu 24.04 with docker 29.1.3
and compose 2.40.3, in a virtual machine with 6 processors and 14 GB.

| What | Version | Licence |
|---|---|---|
| Debian's cloud image | 13, of 2026-12-17, by its SHA-256. Its Linux is 6.12.122 | Many free ones, in `/usr/share/doc` of the machine |
| lldpd and iperf3 in the machines, from Debian's archive | 1.0.18 and 3.18. **Not pinned**: a machine takes the newest of Debian 13 | ISC, and BSD-3-Clause |

Nothing here needs an account or a key.
