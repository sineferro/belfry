# A PCI layout that NVIDIA published

[roost/platforms/vr-nvl72](../../roost/platforms/vr-nvl72) says which PCI functions the operating system of a Vera Rubin NVL72
compute tray sees, and how they hang together: 65 of them, among them 4 GPUs, 8 ConnectX-9 cards, 2 BlueField-4 cards and 5 NVMe
drives.

| | |
|---|---|
| Source | [NVIDIA/k8s-test-infra](https://github.com/NVIDIA/k8s-test-infra), at commit `b48f03a8ca189bd7aa6931b9206204f88d94a73c` |
| Files | `pci-all-functions.txt` and `host-pci-hierarchy.txt` in `tests/hardware-captures/vr-nvl72/node-a` |
| Taken | By NVIDIA, on 4 November 2026 |
| Copyright | 2024-2026 NVIDIA CORPORATION |
| Licence | Apache-2.0, in [LICENSE](LICENSE). The rest of belfry has [its own](../../LICENSE) |
| What we changed | Converted to the format of roost. Drivers are left out. Which function belongs to which part is added |

`make.sh` here does it again: it downloads the two files, checks them, and writes the layout.

**Only the layout is NVIDIA's.** `MACHINE=vr-nvl72` starts a machine around it whose BMC is invented and small: it can be read,
turned on and turned off, and it does not show the layout. A [virtual machine](#in-a-virtual-machine) does. The listings say
nothing about the tray's own BMC. The names of the parts, such as `nic0`, are ours too.

**What is not known is listed as `unsaid`** at each function: subsystem, revision, link, and the bus behind some bridges.

It matches what was published, and we have not seen the hardware. NVIDIA has no part in belfry.

## In a virtual machine

tyto can run the tray's host as a virtual machine that sees the layout. This takes tyto v0.9.0 or later, a disk with an operating
system, and a QEMU that has the device `pcie-placeholder`, which stands for each function of the layout. That is
[qemu-build](https://github.com/sineferro/qemu-build/releases) `11.1.3-sineferro-5`, or any 11.1.4 and later. In `vm.yaml`:

    qemu: /opt/qemu/bin/qemu-system-x86_64
    directory: vms
    pci-layout: true
    network: {}

Put the disk at `vms/node-1/disk0.raw`, start tyto in the root of belfry, and turn the machine on over Redfish. The login and the
token are examples:

    umask 077; echo admin:example-password:Administrator > accounts
    export TYTO_ADMIN_TOKEN=example-token-not-a-secret
    tyto serve --roost roost --platform vr-nvl72 --accounts accounts --vm vm.yaml

`lspci` in the guest then lists the 4 GPUs, the 8 ConnectX-9 cards and the BlueField-4 cards, behind the switches that they are
behind in the tray. **They are stand-ins: they are listed, and do not work.** Save two lists there, and compare them:

    lspci -nn -vv > functions; find /sys/devices > paths      # in the guest
    tyto roost pci --platform vr-nvl72 --computer host --against L1 --guest functions paths

In our run, on 2026-12-25 with a build of QEMU 11.1.4 and Debian 13, 57 of the 65 functions were there. tyto leaves out the 5
NVMe drives, the USB controller, and a bridge with the display behind it. So the comparison ends with 10, for "differs". Addresses
are others than in the tray, as the guest has one PCI domain. The guest was up after 12 seconds, and after 8 without the layout.
