# Infra Controller

NVIDIA's [Infra Controller](https://github.com/dsx-ai-factory/infra-controller) looks after servers from their first start
to their last. It finds them by their BMCs, sets them up, tests them and hands them out. In this lab it takes in two
simulated servers without a DPU, starts its agent in them from the network, and hands one of them out to a tenant and takes it
back.

```
cd labs/infra-controller
docker compose up -d --wait
./test.sh
./faults.sh               # if you like: what happens when the rack loses its power
docker compose down -v
```

**How far it goes:** both servers get to the state `Ready`, which is where the controller has a server that it can hand out.
Nothing in between is skipped by hand: the servers really start by HTTP from their network card, and the project's agent,
`scout`, runs in them, tells the controller what is in them, and wipes their disks. Then a tenant gets one of them with
Debian on its disk, logs in, and gives it back.

## What it shows

| Step | What happens | Time |
|---|---|---|
| Checker | `bmc-validate`, the project's own program to try a BMC, reads the first one: 11 checks passed, none failed, and 10 are not supported on this server | under 1 s |
| Passwords | The controller is told which password every BMC of the site is to have | 1 s |
| Servers | It is told of both: MAC, address and first login of the BMC, serial number of the chassis, MAC and address of the first network card | under 1 s |
| Login | It finds the BMCs and gives them the site's password. The test checks that the first one is refused after that. The controller also switches off that a BMC locks an account after wrong passwords | 18 s |
| Machines | It reads the BMCs, restarts each once, looks at its clock, and makes a machine of each | 92 s |
| Setting up | It switches the servers on, looks at their BIOS settings, puts HTTP over the first card first in the boot order, and restarts them | 1 minute |
| Agent | Each server asks for an address and starts iPXE, then a small system, then `scout` in it. `scout` registers, gets a certificate, wipes both disks, and the controller restarts the server | 1 minute |
| Ready | `scout` tells what is in the server. The controller tries to set a BIOS password and a lockdown, restarts the server, and hears from `scout` again | 1 minute |
| Cards | The controller is asked what it knows of the servers. It lists a ConnectX-7 for each, with the MAC that `tool.yaml` gives it, as `scout` found it in the server | under 1 s |
| BMCs | They are asked whether it is so: both servers are on, and boot first by HTTP from the first card | under 1 s |
| Tenant | The controller is told of an image of Debian, a network for the tenant, and that the first server is to be its. It restarts the server | 26 s |
| Debian | The server starts the project's installer from the network, which writes the image to the disk that Linux calls `nvme0n1` with the tenant's user data, and restarts from the disk. The test logs in by SSH. Two thirds of the time [the firmware waits](#tricks) | 10 minutes |
| Back | The tenant gives the server back. `scout` wipes the disks, and the server is `Ready` again. The test looks that both disks are empty | 6.7 minutes |

Run the test once for each start of the lab.

To look at it yourself:

```
LAB_DIR=$PWD; . ../../common/lib.sh; . ./nico.sh
nico managed-host show
nico site-explorer drivers 172.30.0.11
site_bmc 1 Systems/1 | jq .Boot
```

The controller has web pages too, at `https://172.30.0.2:1079/admin`, with no login. Only this computer and the lab's
networks reach them.

## When the rack loses its power

`faults.sh` cuts the feed of the rack, and gives it back. The times are of three runs, of which the first
two were before the servers got to `Ready`:

| When | What the controller did |
|---|---|
| The power is gone | After 4 to 11 s it had the alert `BmcExplorationFailure` for both servers |
| The power is back | After 39 to 43 s it read both BMCs again, with the site's password, and had the alert `PoweredOff`. It did not switch the servers on |
| Its command line switches them on | After 9 to 25 s both were on, and the alerts were gone |

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab. The
machines have no system once the test has ended.

| What | Where |
|---|---|
| The controller's pages | <https://172.30.0.2:1079/admin>, with no login |
| The BMCs | `https://172.30.0.11` and `https://172.30.0.12`, user `admin`. The password is `example-password-1` until the controller gives them its own, which is `example-password-2` |

## What it needs

- What [every lab](../../README.md#run-a-lab) needs.
- The internet, for the first start. It builds the controller, its agent and the agent's system from source, as the
  project's own images need an account.
- Time: the first `up` took 6 minutes with 8 processors, on a computer that had built nothing of it, and `test` 22 to 26 minutes.
  Later `up` takes about 10 s. Docker keeps what it built. `docker builder prune` deletes that, of all your builds.
- About 21 GB of free disk: 18 GB for the build, and 3 GB for the servers' disks.
- 10 GB of free memory, of which the servers may take 4 GiB each. In our run they had 1.7 GB each when they were ready. The
  most that all of it took was 7 GB, the build included.

## Tricks

[notes.md](notes.md) says what runs in which container, what is switched off, and where the lab does not use the controller as it
comes, and why.

## Versions and licences

Run on 2026-12-31, with `faults.sh`, on Ubuntu 24.04 with docker 29.1.3 and compose 2.40.3, in a virtual machine with 8
processors and 26 GB, with the released images, parliament v0.7.0 and its tyto v0.17.0 among them. The test took 23 minutes. On a
computer that was very busy with other work it took 28, and once it gave up after the 15 minutes in which
the tenant's Debian has to answer: the installer had only just written it.

| What | Version | Licence |
|---|---|---|
| Infra Controller | Commit `effa78de4407` of its public source, without a patch, as a debug build without symbols | Apache-2.0 |
| The Rust packages in it | Those of its `Cargo.lock` | Mostly MIT and Apache-2.0, and a few of BSD, ISC, Zlib, Unicode, CC0, CDLA-Permissive and MPL-2.0 |
| Rust, which builds it | 1.100.0 | MIT and Apache-2.0 |
| PostgreSQL | 17.7 | PostgreSQL |
| OpenBao | 2.4.4 | MPL-2.0 |
| Kea, from ISC's packages | 3.0.5 | MPL-2.0 |
| iPXE | Commit `bbd7821bd42d`, with three patches of the project's | GPL-2.0, parts of it UBDL too |
| Python, for the time server | 3.14.11 | PSF-2.0 |
| dnsmasq, in parliament's image | Debian's 2.91 | GPL-2.0 or GPL-3.0 |
| The tenant's Debian | 13, `generic` image of 2026-12-17 | Free ones |
| nginx | 1.29.5 | BSD-2-Clause |
| Linux and all else in the agent's system | Debian 13 of 2026-12-20, `main` alone | Free ones. The list of packages is beside the system, at `http://10.79.0.3:8080/public/blobs/internal/x86_64/scout.packages` |
| Debian, with socat, ipmitool and curl | 13 | Many free ones, in `/usr/share/doc` of the image |

The source comes by its commit, and the images by their digests. Nothing here needs an account or a key, and no driver or
program of NVIDIA's that is not open source is fetched.
