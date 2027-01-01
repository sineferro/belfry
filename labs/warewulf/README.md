# Warewulf

[Warewulf](https://warewulf.org) starts the machines of a cluster from the network and installs nothing. A machine loads
its whole system into memory at each start, and has forgotten all of it at the next. In this lab two machines of a rack
run Debian 12 in this way. Then both get Debian 13 and a new file, by a restart.

```
cd labs/warewulf
docker compose up -d --wait
./test.sh
./faults.sh               # if you like: what happens when something fails
docker compose down -v
```

To log in to the first machine, to look at what Warewulf has, and to watch a machine start:

```
./ssh 1
docker compose exec warewulf wwctl node status
docker compose exec warewulf wwctl node console r1-tray-01      # Enter, ~ and . end it
```

The console shows the start up to Warewulf's menu. To see the kernel there too, add `--kernelargs console=ttyS0` by
`wwctl profile set default`.

## What the test does

| Step | What happens | Time |
|---|---|---|
| Set up | `wwctl configure --all` starts DHCP and TFTP, and makes the keys | 1 s |
| Import | Warewulf fetches the image of Debian 12 that its project publishes, and packs it | 13 s |
| Enrol | It gets the names, the MACs and the BMCs of the machines, from parliament's inventory | 1 s |
| Start | `wwctl power on`, by IPMI. The machines start by UEFI PXE. The test logs in to both, and checks the name, the serial number, that the root is in memory, and that no disk is in use | 48 s |
| Change | It fetches Debian 13, and makes an overlay, which is a set of files that are laid over the image | 10 s |
| Restart | `wwctl power cycle`. Both run Debian 13 and have the new file. A file that was written by hand before is gone | 43 s |

Run the test once for each start of the lab.

## When something fails

`faults.sh` does each of these to the first machine:

| What fails | What happened |
|---|---|
| The rack loses its power while the machine loads the image, and gets it back | Warewulf did not notice. The machine stayed off. `wwctl node status` went on saying `KERNEL`, the last that was sent, and `wwctl power status` said `off`. The switch started again by itself. `wwctl power on` was enough: 39 s later the machine ran, as if nothing had been. There is no half-written disk to repair |
| The cable is out for 30 s while the machine loads the image | It waited, went on by itself, and ran about 50 s after the cable was back |
| Warewulf's server is away for 60 s while the machine loads the image | It came back by itself in five of nine rounds. In the others it stayed on and did not: not in the 4 minutes that we waited in three of them, nor in the 2 minutes that `faults.sh` waits now. Then `wwctl power cycle` was enough. After the restart of the server `wwctl node status` shows `--` for the machine until it asks again |

The first two came out the same in four rounds, with Debian 13. The last one was tried in three rounds on 2026-12-24, when the
machine never came back, and in five on 2026-12-26, when it did in four.

**Why it may not come back when the server was away.** The console of such a round shows that the firmware goes through its ways
to start one after the other, about a minute each. PXE by IPv4, the one that works here, had its turn while the server was still
away, and gave up 7 s after it was back. So a few seconds decide it. The next is PXE by IPv6, which nobody answers. Then comes
HTTP by IPv4, which does ask for an address, but Warewulf's answer names no file for it, so the firmware does not go on: `Could
not retrieve NBP file size`. After that come HTTP by IPv6 and the same four for the second card, which has no cable. We did not
see whether it begins anew after the last. A machine that missed it needs somebody to restart it.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab.

| What | Where |
|---|---|
| Warewulf | `docker compose exec warewulf wwctl node status`. It has no web pages here |
| A machine that starts | `docker compose exec warewulf wwctl node console r1-tray-01`. Enter, `~` and `.` end it |
| The machines | `./ssh 1` and `./ssh 2`, as root |
| Their BMCs | `https://172.30.0.10:10001` for `r1-tray-01`, and `:10002` for `r1-tray-02`, user `admin`, password `example-password-1` |

## What it needs

- What [every lab](../../README.md#run-a-lab) needs, and docker 28 or later.
- The internet. Warewulf and the images come from their own projects each time.
- 6 GB of free memory. In our run at most 3 GB more than before the lab were in use. The machines have 2.5 GiB each.
- 5 GB of free disk. In our run about 3 GB were in use, without the images of docker.
- Time: `test` took 2 to 3.5 minutes, as it fetches two images, and `up` 21 s, of which docker's build of the image is the most.

## Tricks

[notes.md](notes.md) says what runs in which container, where the lab does not use Warewulf as it comes, and why, and how much
memory a machine needs for which image.

## Versions and licences

Run on 2026-12-31, with `faults.sh`, on Ubuntu 24.04 with docker 29.1.3 and compose 2.40.3, in a virtual machine with 8
processors and 26 GB, with the released images, parliament v0.7.0 and its tyto v0.17.0 among them. The test took 1.8 minutes, and
`faults.sh` 6. On a computer that was busy with other work the test took 4.4.

| What | Version | Licence |
|---|---|---|
| Warewulf, its package for Enterprise Linux 9 | 4.7.3 of 2026-12-22, by its SHA-256 | BSD-3-Clause |
| Rocky Linux in the container | 9.9, by digest | Many free ones, in `/usr/share/licenses` of the container |
| dhcpd, tftp-server, iPXE, ipmitool and systemd, from Rocky Linux's archive | 4.4.2, 5.2, 2020-08-23, 1.8.18 and 252. **Not pinned**: the build takes the newest of Rocky Linux 9 | ISC, BSD, GPL-2.0 with BSD, BSD, LGPL-2.1 |
| Debian 12 and 13 for the machines, from `ghcr.io/warewulf/warewulf-debian` | By digest, the tags `12` and `13` of 2026-12-24 | Many free ones, in `/usr/share/doc` of the machine |

Nothing here needs an account or a key.
