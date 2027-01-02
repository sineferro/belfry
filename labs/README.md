# Labs

| Lab | Tool | What it does | Free memory | Free disk |
|---|---|---|---|---|
| [nvl72](nvl72) | None: bring your own | Runs a modeled rack in the shape of an NVL72, with 72 GPUs, 1296 NVLinks and two power feeds, and takes parts of it away | 2 GB | 1 GB |
| [hardware](hardware) | ipmitool and curl | Changes the hardware of one modeled server: a MAC address, the BMC, a network card. Shows what Redfish, IPMI and GraphQL say of it | 1 GB | 2 GB |
| [gpu](gpu) | gpustat and nvtop | Boots Linux on a server in the shape of an HGX H100, with eight simulated GPUs to look at from inside, and breaks them | 3 GB | 4 GB |
| [ironic](ironic) | OpenStack Ironic, from Metal3's image | Enrols, inspects, cleans and installs two machines, one by virtual media and one by the network, raises a BIOS, and takes one machine back | 12 GB | 12 GB |
| [tinkerbell](tinkerbell) | Tinkerbell, by its Helm chart on k3s | Installs two machines with simulated GPUs by the network, breaks GPUs that a program inside sees, and finishes a machine after its rack lost its power and after its cable was out | 10 GB | 10 GB |
| [maas](maas) | Canonical MAAS, from its packages | Finds two machines on the network, looks at them, installs Ubuntu on both, and takes one back | 14 GB | 20 GB |
| [warewulf](warewulf) | Warewulf, from its project's package | Starts two machines from the network, which run Debian from memory, and gives both a new system by a restart | 6 GB | 5 GB |
| [infra-controller](infra-controller) | NVIDIA Infra Controller, built from its source | Finds two servers by their BMCs, changes their login, starts its agent in them from the network, and has both ready, with a simulated ConnectX-7 in each. Gives one to a tenant with Debian on it, takes it back and wipes it. Says so when their rack loses its power | 10 GB | 21 GB |
| [mpi](mpi) | Open MPI with UCX, and OpenSM | Runs a job between two machines over simulated InfiniBand cards, and pulls cables under it: it goes on by another switch, or ends when a card has no cable | 5 GB | 8 GB |
| [bluefield](bluefield) | bfb-install, with the driver rshim | Logs in to a server with a simulated BlueField-3 in it, and from there to the card. Pushes a new system to the card with new firmware, cuts a push off, pushes again, and puts in another card | 6 GB | 8 GB |
| [ethernet](ethernet) | lldpd, iperf3 and the bonding of Linux | Runs traffic between two machines with two simulated network cards each, at two switches. It goes on while a cable is out or a switch has no power, and LLDP finds two cables that were swapped | 3 GB | 4 GB |

All of them need [an amd64 computer with Linux](../README.md#what-you-need), and all but `nvl72` and `hardware` are
[slower without KVM](../README.md#without-kvm). The figures are from each lab's page, and
many of the pages say how much was in use in our run. Run one lab at a time.

A lab runs by compose on one computer. parliament can also write a lab [for a
cluster](https://github.com/sineferro/parliament/blob/main/docs/guides/lab.md#in-a-cluster). We tried this by hand
[with Tinkerbell](tinkerbell#in-a-cluster-of-your-own), and no test does it.

## What is in a lab

| File | What it is |
|---|---|
| `compose.yaml` | What `docker compose` starts. It joins the three below, of which each lays over the one before |
| `parliament/` | The simulated machines and their network, as parliament writes them from `lab.yaml`. Never changed by hand |
| `../common/compose.yaml` | What all labs share: the networks, and a container that makes keys and passwords at the first start |
| `tool.yaml` | The tool, and what else the lab lays over parliament's half. Its paths begin at `parliament/` |
| `lab.yaml` | The simulated machines, stated once |
| `networks.yaml` | Only where parliament runs a network other than the machines' Ethernet, as InfiniBand. `lab.yaml` names it. In `ethernet` it is `ethernet.yaml` |
| `test.sh` | Has the tool do its work, and ends with 0 only when the machines are as they should be |
| `numbers` | Only in `hardware`: what is not as it was at first |
| `site.yaml` | Only in `bluefield`: two machines, of which one is in a slot of the other. `lab.yaml` names it |
| `vm.yaml` | Only in `bluefield` and `gpu`: what `common/generate.sh` adds to the settings of the virtual machine |
| `README.md` | What it shows, how to look around in it, what it needs, and what we saw |
| `notes.md` | What runs in it, and each trick with its reason |
| `ssh`, `api`, `logs` | Log in to a machine, ask parliament, and save the logs |

After a change of `lab.yaml`, or of what it names, `common/generate.sh LAB` has parliament write its half again. It takes the
version of [common/images/compose.yaml](../common/images/compose.yaml), and `make check` says if somebody forgot. For a build of
your own, set `PARLIAMENT` to its image for `common/generate.sh` and for `docker compose`.

`docker compose down -v` leaves the images. With `--rmi local` it deletes those that a lab built, too.

The machines of `bluefield`, `ethernet`, `gpu` and `mpi` install packages. What they ask of DNS goes to the server that your
computer asks. To have them ask another: `NAMESERVER=192.0.2.53 docker compose up -d --wait`.

The machines of the labs are invented, and a lab says nothing about how a product behaves.

## What a lab takes of the other projects

| Program | Labs | What a lab takes | To have it take another |
|---|---|---|---|
| [parliament](https://github.com/sineferro/parliament) | All | The image `ghcr.io/sineferro/parliament:v0.8.0` | `export PARLIAMENT=NAME` |
| [cuckoo](https://github.com/sineferro/cuckoo) | `bluefield`, `ethernet`, `infra-controller`, `mpi` | The image `ghcr.io/sineferro/cuckoo:v0.5.3` | `export CUCKOO=NAME` |
| [flightpath](https://github.com/sineferro/flightpath) | `mpi` | The image `ghcr.io/sineferro/flightpath:v0.3.0` | `export FLIGHTPATH=NAME` |
| [updraft](https://github.com/sineferro/updraft) | None, only [examples/plant](../examples/plant) | The image `ghcr.io/sineferro/updraft:v0.3.0` | `export UPDRAFT=NAME` |
| [owlet](https://github.com/sineferro/owlet) | `gpu`, `tinkerbell` | Its packages of v0.3.3, from its release | `export OWLET_DIR=DIRECTORY`, with `owlet_*_amd64.deb` and `owlet-nvml_*_amd64.deb` |
| [tyto](https://github.com/sineferro/tyto) | All | The one in parliament's image | `common/own-tyto.sh NAME-OF-ITS-IMAGE && export PARLIAMENT=belfry-parliament` |

After another parliament or tyto, run `common/generate.sh LAB`, and when you are done, `git checkout -- labs/LAB/parliament`,
which puts back only what that wrote.

A lab reuses these images, and those that a tool's own project publishes. It builds one only for what nobody publishes.

## Versions that were run together

| Project | Version |
|---|---|
| tyto | v0.18.0 |
| roost | v0.11.0 |
| parliament | v0.8.0 |
| qemu-build, in parliament's image | 11.2.0-sineferro-6 |
| flightpath | v0.3.0 |
| updraft | v0.3.0 |
| cuckoo | v0.5.3 |
| owlet | v0.3.3 |

Each lab's page has the day of its last run, and says where a part of it was last run with an older tyto.

With another tyto, these need at least:

| What | tyto |
|---|---|
| owlet, by the setting `state-port` | v0.6.0 |
| cuckoo's card in a slot, by the setting `slots` | v0.7.0 |
| Virtual functions of a card in a slot | v0.10.0 |
| `bench-server`, `bluefield-3` and the lab `infra-controller`, by the alarms that say when their logs are written | v0.17.0 |
