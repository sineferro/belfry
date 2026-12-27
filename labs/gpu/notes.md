# A server with eight GPUs: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The server, by parliament: a BMC, and a virtual machine |
| `owlet`, `disk` | Fetch owlet's packages and Debian's image, and end |
| `files` | Has owlet's packages for the machine |
| `dns` | Answers what the machine asks of DNS |

| File | What it says |
|---|---|
| `make.sh`, `roost/` | The server, with its BMC, GPUs, links and places on PCI. `make.sh` writes `roost/` |
| `vm.yaml` | What is added to the settings of the virtual machine: that it shows the places on PCI |
| `machine/gpus.yaml` | What owlet has programs see, and which value of the server each is |
| `machine/links` | Counts the links by NVML, as no free program that we know does |
| `machine/nvidia-smi`, `machine/motd` | What tells a person where to look |
| `user-data` | What the machine does at its first boot |

To have another number of GPUs, change `GPUS` and the list of buses in `make.sh`, the list in `machine/gpus.yaml` and the test.
Then run `make.sh`, and `common/generate.sh gpu` at the top of the repository.

## Tricks

- **gpustat is from PyPI, in a directory of its own.** Debian's package asks for one that has NVIDIA's library. nvtop looks for
  the library when it starts, and asks for no package.
- **owlet is installed after its library**, as its package starts it at once.
- **The GPUs on PCI are only places.** The kernel lists them, with the numbers of an H100. Debian's kernel has a driver for
  NVIDIA's cards, nouveau. It tries them, and the log of the kernel says that it failed.
- **NVML's places on PCI are those of `lspci`**, as both come from the server's data.
