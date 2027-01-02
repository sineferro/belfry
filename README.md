# belfry

<img src="docs/belfry.svg" alt="" width="150" align="right">

[![ci][ci badge]][ci] [![integration][integration badge]][integration] [![Belfry Nightly][nightly badge]][nightly]

[ci badge]: https://github.com/sineferro/belfry/actions/workflows/ci.yml/badge.svg?branch=main
[ci]: https://github.com/sineferro/belfry/actions/workflows/ci.yml?query=branch%3Amain
[integration badge]: https://github.com/sineferro/belfry/actions/workflows/integration.yml/badge.svg?branch=main
[integration]: https://github.com/sineferro/belfry/actions/workflows/integration.yml?query=branch%3Amain
[nightly badge]: https://github.com/sineferro/belfry/actions/workflows/nightly.yml/badge.svg?branch=main
[nightly]: https://github.com/sineferro/belfry/actions/workflows/nightly.yml?query=branch%3Amain

**Test the tools that install and manage servers, without the servers.** belfry starts simulated machines on your computer, in
containers. Each has a BMC, the small computer by which a server is managed over the network, and it answers Redfish and IPMI as a
BMC does. You can turn a machine on, read its sensors, pull its disks, and have it fail when you say so.

In the [labs](#labs) there is more: a rack of 72 GPUs whose NVLink you can pull apart, an MPI job over simulated InfiniBand, and
real tools such as Ironic, MAAS and Tinkerbell, which install the machines while you cut their power.

The data that says what a machine is and how it behaves is called a **roost**. belfry is one, with machines ready to start.

## Start a machine

You need docker with compose 2.24 or later, `curl` 7.82 or later, and `jq`. The first start downloads about 200 MB.

```
git clone https://github.com/sineferro/belfry && cd belfry
docker compose up -d --wait
```

That is an ordinary server, and it is off. Ask its BMC, and turn it on:

```
$ bmc() { curl -sk -u admin:example-password "https://127.0.0.1:8443/redfish/v1/$1" "${@:2}"; }
$ bmc Systems/1 | jq -c '[.Model, .PowerState]'
["Example 2U Server","Off"]
$ bmc Systems/1/Actions/ComputerSystem.Reset --json '{"ResetType": "On"}'
```

Some ten seconds later it is on. Now overheat a processor, and read its sensor a second later:

```
$ bmc Systems/1 | jq -c '[.PowerState, .BootProgress.LastState]'
["On","OSRunning"]
$ docker compose exec -T machine act machine/hold '{"signal": "cpu1.temp", "value": "97"}' < /dev/null
$ bmc Chassis/1/Sensors/CPU1Temp | jq -c '[.Reading, .Thresholds.UpperCritical.Reading]'
[97,95]
```

`docker compose down` ends it.

**Next:** [One server](examples/server) goes on from here: IPMI, a BMC that hangs, a disk that is pulled, and how to change the
machine. To try a tool of your own, point it at `https://127.0.0.1:8443`, or for IPMI at UDP port 8623, with the login `admin` and
`example-password`. Tell it not to check the certificate.

## Machines

`MACHINE=NAME docker compose up -d --wait` starts another one:

| Name | What it is | Its data |
|---|---|---|
| `server` | A 2U server with two processors and two disks. The one above | Invented |
| `gpu-server` | A server with two GPUs | Invented |
| `bench-server` | A small server to change the hardware of. It is on from the start, and its BMC has accounts, a network port and a log. [The lab hardware](labs/hardware) swaps its parts | Invented |
| `dpu-server` | A server that shows a DPU, a network card with a computer of its own, in its slot | Invented |
| `dgx-h100` | An NVIDIA DGX H100 with 8 GPUs | [Published by NVIDIA](third-party/nvidia-libredfish) |
| `hgx-h100` | A Supermicro server with an HGX H100 baseboard | [Published by NVIDIA](third-party/nvidia-libredfish) |
| `bluefield-3` | A BlueField-3 DPU with no server around it, for tools that manage DPUs | [Published by NVIDIA](third-party/nvidia-infra-controller) |
| `vr-nvl72` | The PCI layout of a Vera Rubin NVL72 tray. Its BMC is invented, and does not show the layout yet. For a whole rack see [the lab nvl72](labs/nvl72) | [Published by NVIDIA](third-party/nvidia-k8s-test-infra) |

`dgx-h100`, `hgx-h100` and `bluefield-3` answer reads as the real ones did when they were read. What they do on a write is ours,
or follows NVIDIA's manual, and each page says which. NVIDIA has no part in belfry, and nothing here says how a real
product behaves.

[Make a machine from a capture](examples/capture) shows how one like a server of yours comes to be, on the simulated server.
[A server with a DPU in its slot](examples/server-with-dpu) joins two machines, each with its own BMC, which share power and a
link. It runs without containers.
[Two servers in a room](examples/plant) adds the air and the power: a load warms the aisle, and a PDU switched from outside takes
a server's power.

[In a GitHub workflow](examples/github-actions) shows how the tests of your own project can start a server or a lab.

## Labs

Pick how much of the machine you want to be real. The further down, the more really runs, and the longer it takes to start:

| What runs | Start with | You see something after |
|---|---|---|
| **One modeled server.** Its BMC answers, and no system runs | [The commands above](#start-a-machine) | Seconds |
| **A modeled server whose parts change** | [hardware](labs/hardware): swap its BMC and its network card, and see what a tool sees | Seconds |
| **A modeled rack** of 72 GPUs with its NVLink and power | [nvl72](labs/nvl72): pull a cable cartridge, cut a feed | Seconds |
| **Linux boots, and has GPUs** to look at | [gpu](labs/gpu): log in to a server with eight of them, and overheat one | 1 minute |
| **Linux boots**, with a real driver on simulated network cards | [ethernet](labs/ethernet): break the network under a bond. [mpi](labs/mpi): pull InfiniBand cables under an Open MPI job | 2 minutes |
| **Linux boots, and a card in the server has a computer of its own** | [bluefield](labs/bluefield): log in to a server, from there to its BlueField card, and push a new system to it | 2 minutes |
| **A real tool installs the machines** over their BMCs and the network | [warewulf](labs/warewulf), [tinkerbell](labs/tinkerbell), [ironic](labs/ironic), [maas](labs/maas), [infra-controller](labs/infra-controller) | 3 to 26 minutes |

The times are without the first download. For example the rack, with one of its four NVLink cartridges pulled:

```
$ cd labs/nvl72 && docker compose up -d --wait
$ ./api facts/path '{"path": "cartridge-1", "out": true}'
$ ./rack
...
tray        host  NVLinks up, of 18: GPU 0  1  2  3
tray-1      on                        0   18  18  18
tray-2      on                        0   18  18  18
```

Or Tinkerbell, after it has installed a server with two GPUs, and [they break](labs/tinkerbell#break-a-gpu):

![A program in the server shows both GPUs, then one at 91 degrees, and then the other one lost](docs/tinkerbell.svg)

| Lab | What you see | Test |
|---|---|---|
| [nvl72](labs/nvl72) | A rack in the shape of an NVL72: 72 GPUs lose NVLinks when a cartridge, a switch or the power goes | 1 minute |
| [hardware](labs/hardware) | A server gets another MAC address, another BMC and another network card, and you ask what is not as it was at first | 20 seconds |
| [gpu](labs/gpu) | You log in to a server and see eight GPUs. One gets hot, one loses an NVLink, one is pulled out | 1 to 2 minutes |
| [ethernet](labs/ethernet) | Bonded traffic goes on while a cable is out or a switch has no power, and LLDP finds swapped cables | 3 minutes |
| [bluefield](labs/bluefield) | You push a new system to a simulated BlueField-3 with `bfb-install`, from the server that it is in, and cut a push off | 19 minutes |
| [mpi](labs/mpi) | An Open MPI job runs over simulated InfiniBand while cables are pulled | 2 to 4 minutes |
| [warewulf](labs/warewulf) | Warewulf starts two machines that run from memory, and gives them a new system by a restart | 2 to 4 minutes |
| [tinkerbell](labs/tinkerbell) | Tinkerbell installs two GPU servers from Kubernetes, and a program inside sees their GPUs break | 3 minutes |
| [ironic](labs/ironic) | OpenStack Ironic inspects, cleans and installs two machines, and raises a BIOS | 8 minutes |
| [maas](labs/maas) | Canonical MAAS finds two machines on the network and installs Ubuntu on them | 10 to 15 minutes |
| [infra-controller](labs/infra-controller) | NVIDIA Infra Controller takes in two servers, gives one to a tenant, and takes it back | 22 to 26 minutes |

Each lab's page says what it needs, how it works, and what the tool did. [The page of all labs](labs) has their memory and disk.

[The file that the server pushes](bfb) to the card in `bluefield` is made here, of open parts.

## Run a lab

You need an amd64 computer with Linux, docker with compose 2.24.7 or later, `curl`, `jq` and an ssh client. [KVM](#without-kvm) is
highly recommended. If you have no such computer, [take a virtual machine](#in-a-virtual-machine).

```
cd labs/mpi
docker compose up -d --wait   # start the simulated machines, and the tool if there is one
./ssh 1                       # log in to the first machine. It waits until that is ready
./test.sh                     # run all of the lab, and check it
docker compose down -v        # stop all of it and delete what it made
```

In the labs where a tool installs the machines, `./test.sh` is what has it do so. Run it first, and then `./ssh 1`. The test of
`infra-controller` ends with empty disks, and `nvl72` and `hardware` have no machine to log in to.

Everything in a lab is there to be looked at while it runs: the machines, their BMCs, the web pages of the tools, and the APIs of
the simulation. [Look around in a lab](docs/look-around.md) says how, and each lab's page has its own addresses and logins.

`./api` breaks things. `./logs` saves all logs in `local/logs/`, as a test that fails does by itself, and needs `ipmitool` for the
consoles of the machines. All labs have the same networks, `172.30.0.0/24` and `10.79.0.0/24`, so run one at a time.

### Without KVM

`docker compose up` stops at `/dev/kvm: no such file or directory` where there is none. `nvl72`, `hardware` and a single server do
not need it. For another lab, have its machines run in software, which works anywhere and is slower:

```
KVM=no common/generate.sh mpi          # git checkout -- labs/mpi/parliament takes it back
```

On 2026-12-27, on 4 processors, the first look into `ethernet` took 2.5 minutes in place of 1.5, and the job of `mpi` ran after
4.5 minutes in place of 2. The tests of `warewulf` and `tinkerbell` passed too, in 3 and 5 minutes, and on 8 processors that
of `gpu`, in 2.4. The other three were not tried.

### In a virtual machine

`common/vm/start.sh` makes one with docker in it, from Ubuntu's cloud image and [cloud-init.yaml](common/vm/cloud-init.yaml), and
logs in. It needs QEMU, and your user in the group `kvm`. Clone belfry inside and go on as above:

```
MEMORY=16 common/vm/start.sh
```

It was run on 2026-12-27 with Ubuntu's QEMU 8.2.2, inside a virtual machine, and took a minute. It ran too with
[qemu-build](https://github.com/sineferro/qemu-build/releases) 11.2.0-sineferro-3, the first of ours with the driver `vvfat` that
it needs. Any other way to an Ubuntu virtual machine will do too, as `cloud-init.yaml` is ordinary user data. On a Mac or a BSD
the modeled server runs as it is, and the labs need such a virtual machine with an amd64 processor, or one in a cloud. For KVM
inside it, the computer below has to allow nested virtualization.

## What you need

| | One machine | A lab |
|---|---|---|
| System | Any that runs docker with compose 2.24 or later | Linux, and compose 2.24.7 or later |
| Processor | amd64 or arm64 | amd64 only, as the images of parliament and flightpath are |
| KVM | No | Not for `nvl72` and `hardware`. Highly recommended for the others, [and not required](#without-kvm) |
| Root | Only what docker itself needs | The same. Some containers get more rights: `NET_ADMIN`, or in `tinkerbell` `privileged` |
| Memory | About 40 MB, and 170 MB for `dgx-h100` | 1 to 14 GB, [by lab](labs) |
| Disk | About 1 GB, of which 200 MB are downloaded | 1 to 21 GB, [by lab](labs) |
| Network | The internet at the first start | The internet, in most labs at each start |

**Without root.** One machine runs by rootless docker, and by nerdctl, which has no `--wait`. Of the labs, `ironic`,
`infra-controller`, `mpi` and `ethernet` ran by rootless docker 29.10.2. `warewulf` and `maas` do not start there, as it refuses
`writable-cgroups`. `tinkerbell` needs the control group `cpuset`, which our system does not give to a user. No lab runs by
`nerdctl compose` 2.4.5.

## How it fits together

belfry is where to begin. Its machines are data, and these projects bring them to life:

| Project | What it does |
|---|---|
| [tyto](https://github.com/sineferro/tyto) | Simulates one machine from a roost. A single machine needs nothing else |
| [roost](https://github.com/sineferro/roost) | Defines and checks that data, and makes it from a BMC of your own |
| [parliament](https://github.com/sineferro/parliament) | Runs many machines as one site, with shared power, cooling, cables and time. All labs use it |
| [flightpath](https://github.com/sineferro/flightpath) | Simulates the networks between them. It is built into parliament |
| [updraft](https://github.com/sineferro/updraft) | Simulates the room: the air, the cooling and the power that the machines get. [Two servers in a room](examples/plant) uses it |
| [cuckoo](https://github.com/sineferro/cuckoo) | Simulates a network card for a virtual machine. Some labs use it |
| [owlet](https://github.com/sineferro/owlet) | Shows programs in a virtual machine the state of its simulated hardware, such as GPUs. `gpu` and `tinkerbell` use it |

In [roost](roost), `machines/` has what each BMC shows, `platforms/` the hardware behind it, and `families/` and `scenarios/` what
machines have in common and the tests of what they do. [The page of all labs](labs) has the versions that
were run together.

## Crash reports

Nothing is sent to anybody. To have the crashes and internal errors of the programs told to a Sentry of your own, set the DSN
for each program that you want it from before `docker compose up`: `TYTO_SENTRY_DSN`, `PARLIAMENT_SENTRY_DSN`,
`FLIGHTPATH_SENTRY_DSN` or `UPDRAFT_SENTRY_DSN`. A variable `SENTRY_DSN` is never read, as it may be meant for something else.
In a lab, parliament starts tyto without these variables, so only
parliament and flightpath report there. The words of an error are not sent:
[libhootl's page](https://github.com/sineferro/libhootl/blob/main/docs/guides/watching.md) says what is. Our own CI sets them
from the repository's variable `SENTRY_DSN`.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) says what a machine or a lab needs to be added, [design decisions](docs/design-decisions.md)
why belfry is as it is, and [SECURITY.md](SECURITY.md) how to report a vulnerability. The licence is [BSD-3-Clause](LICENSE),
but for the data from `third-party/`, which has its own.
