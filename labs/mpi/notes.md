# MPI over simulated InfiniBand: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The rack, by parliament: two servers with a BMC and a machine each, four switches, and the computer with the subnet manager. The InfiniBand between them runs inside parliament too: it moves the packets of the cards by the cables that are in, with [ibsim](https://github.com/linux-rdma/ibsim) and OpenSM |
| `card-1`, `card-2` | cuckoo, one for each machine. It is a PCI card of the ConnectX-7 family to the machine's kernel. `cards` waits until both are there, and ends |

| File | What it says |
|---|---|
| `site.yaml`, `roost/` | The rack and its cables, and the three kinds of hardware in it. All of it is invented |
| `networks.yaml` | The InfiniBand, and which ports in it are cards of machines, with their GUIDs |
| `card.yaml` | The cards. The serial number, MAC and GUID of each are in `tool.yaml` |
| `image/` | What is added to parliament's image: ibsim and OpenSM, taken from flightpath's, and the disk of the machines. parliament starts both programs itself, so they have to be in one container with it |
| `user-data` | What the machines do at their first boot: they install packages, get the files of `machine/`, and build the program |
| `machine/beat.c`, `machine/job` | The program, and how `mpirun` starts it |

## Tricks

**The tools' behaviour:**

- **`mpirun` talks by Ethernet**, by `oob_tcp_if_include`. When it had only the InfiniBand card, it could not tell the
  other machine to end once that cable was out, and it hung.
- **The build in `user-data` sets `HOME`.** cloud-init does not, and without it `mpicc` ends with `opal_init failed`.
- **Open MPI is told to take UCX for `any` device**, as by itself it does so only for cards with a name that it knows.
- **The disk is Debian's image `generic`.** The kernel of its smaller `genericcloud` has the driver of the card too, but
  no IP over InfiniBand, should you want to try that.

**Gaps in the simulator:**

- **The GUID of each card is in two files**, `tool.yaml` for the card and `networks.yaml` for the switch. If you change one,
  change both, and leave out the number before it, which the simulated adapter takes.
- **The cards have to be there before the machines.** If a card's container ends, its machine loses the card until it is
  switched off and on.
- The BMCs do not show the InfiniBand cards, nor the switches their ports.
