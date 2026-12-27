# Two H100 servers whose answers NVIDIA published

These machines answer Redfish as NVIDIA's dumps of real ones do:

- `MACHINE=dgx-h100` is a DGX H100: 8 GPUs, 4 NVSwitches, 6 power supplies, 36 fans, 264 sensors in the main chassis, and the
  lists of its firmware and its PCIe devices.
- `MACHINE=hgx-h100` is a Supermicro SYS-821GE-TNHR with an HGX H100 baseboard: 8 GPUs, 8 ConnectX-7 cards and a BlueField-2, 8
  NVMe drives, 8 power supplies, and the lists of its firmware and its BIOS settings.

| | |
|---|---|
| Source | [NVIDIA/libredfish](https://github.com/NVIDIA/libredfish), at commit `348f5dc8bc0bb402cff23b97777493af59d208a9`, v0.48.7 |
| Files | `nvidia_viking`, some 5,000, and `supermicro`, some 900, in `tests/mockups` |
| Taken | On 10 July 2024 and on 30 November 2023, with DMTF's Redfish-Mockup-Creator |
| Copyright | 2018 Chris Holcombe, 2023 NVIDIA |
| Licence | MIT, in [LICENSE](LICENSE). The rest of belfry has [its own](../../LICENSE) |

`make.sh NAME` here makes `roost/machines/NAME.yaml` again. It needs roost v0.6.0 or later, `python3`, `openssl` and `curl`. It
downloads the dump and checks it, replays it as a BMC, captures that with roost, sanitizes the capture, and writes the
machine. `make.sh NAME compare` also has tyto serve it, and holds each answer to the capture.

## What we changed

- **Serial numbers, MAC addresses, UUIDs, names of hosts and users and the like** are made up. The same goes for some words that
  are no secret, such as the city in a certificate or a time zone.
- **Entries of the logs are left out**, as the sanitizer always does, and so are the sessions.
- **The JSON schemas are left out**, and four registries of messages that the Supermicro's BMC has beside its Redfish service.
  They describe the data and not the machine. The lists of them are there, and their links answer 404.
- **Long lists of the DGX come in pages of 75 again**, as the links in the dump show that the BMC gave them. The tool that made
  the dump had joined the pages.

## What is ours and not NVIDIA's

A dump holds only what the BMC answered to reads. All else is tyto's or our own, and says nothing about the real machines:

- the headers of its answers, its errors, its logins and its sessions
- what a write does. You can turn them on and off, restart them, and set what they boot from. The DGX takes that last one at
  `Systems/DGX`, while NVIDIA's own library writes it to `Systems/DGX/SD`, which is only read here
- how long they take to start: a few seconds here
- what moves. The power state, the two versions of the firmware, the health of the GPUs and what the power supplies give follow
  the simulated machine. So do the temperature and power of each GPU in the DGX, and in the other one the fans, the health of
  the power supplies and four temperatures. All other values stay as they were read, also while it is off
- IPMI, which they do not have here

We have not seen the hardware. NVIDIA and Supermicro have no part in belfry.
