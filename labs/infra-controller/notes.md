# Infra Controller: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The rack, by parliament: two servers with a BMC and a machine each, and a feed |
| `card-1`, `card-2` | cuckoo, one for each server. It is a PCI card of the ConnectX-7 family to the server's kernel. `cards` waits until both are there, and ends |
| `controller` | The controller, `carbide-api`. Its command line `nico-admin-cli` is in the same image |
| `pxe` | The project's `nico-pxe`: asks the controller what a server is to start, and gives it the files |
| `dhcp` | Kea with the project's library, which asks the controller for each address |
| `relay` | dnsmasq, from parliament's image, which hands on what the servers ask by DHCP, and answers for names |
| `time` | A small time server of ours, `sntp.py` |
| `image`, `files` | Fetch Debian's image and check its digest, and serve it to the servers |
| `openbao` | [OpenBao](https://openbao.org), in place of a Vault: signs the certificate of each server's agent |
| `postgres` | The controller's database |
| `keys` | Makes the certificates and a key for this lab, and ends |
| `bmc-1`, `bmc-2` | Give each BMC an address of its own |

| File | What it says |
|---|---|
| `controller.toml` | The site, as the controller knows it |
| `roost/` | The server: what its BMC shows and how it acts |
| `site.yaml` | The rack |
| `card.yaml` | The ConnectX-7 cards. The serial number, MAC and GUID of each are in `tool.yaml` |
| `kea-dhcp4.conf`, `openbao.sh` | DHCP and the certificates |
| `image/` | How all of it is built, and the systems that the servers start |

## The server

The controller knows a BMC by the maker's name in its Redfish, and leaves alone every maker that it does not know. Beside
real makers it knows two names of simulators, and `Contoso`, the company in the examples of DMTF, who publish Redfish. So
the server of this lab says `Contoso`. For `Contoso` the controller uses its drivers for plain Redfish.

The server is the one of parliament's own labs, with more in it that the controller reads or sets: accounts, a clock, BIOS
settings, secure boot, and a boot option for HTTP.

**The ConnectX-7** is simulated too. Its PCI numbers are those of the real family, as Linux's driver `mlx5_core` goes by
them, and `scout` names it by them. Its product name, serial number, firmware and MAC are invented. One cable joins the
two cards. The servers start from their other two cards.

## The agent's system: ours, not the project's

The project has an image for `scout` too. That one has programs of NVIDIA's that are not open source: the driver,
`nvidia-smi`, DCGM, the firmware tools. This lab fetches none of them. Its image is made of Debian 13's free packages, the
project's `scout` from the same source as the controller, and the project's scripts and service files as they are. So it lacks
those programs, and the container runtime for the tests of machines, and its kernel is Debian's. iPXE has the project's patches
and its script.

## What is off

All of it is in `controller.toml` and `tool.yaml`:

| Off | Why |
|---|---|
| DPUs: `dpu_policy = "ignore"`, `[dpf]` | The servers have none |
| Attestation, and `tpm_required` | The servers have no TPM |
| Tests of the machines: `[machine_validation_config]` | They are containers, which our image has nothing to run with |
| Updates of firmware | This lab has no firmware files |
| Time servers for the BMCs | The simulated BMC refuses a list of them, see below |
| Who may ask the controller what: `bypass_rbac`, `permissive_mode`, no login for the web pages | To keep the lab small. `pxe`, `dhcp` and the agents have certificates with the names that the controller looks for, but it does not refuse those without |

The controller also looks each 10 s for what there is to do, where its defaults are 30 s and 2 minutes.

## Tricks

**The tool's behaviour:**

- **A rule picks the driver for the boot order.** The drivers for plain Redfish have none, and the controller goes no further
  without one. The rule at the end of `controller.toml` takes `ami-ingrasys-vera-rubin-boot-order`. It is named after real
  servers, but it writes the standard `BootOrder`, and finds the boot option by its UEFI device path. The server of this
  lab has nothing else of those.
- **OpenBao is the Vault.** The controller keeps the passwords in its database, sealed with a key from `keys`. It gets the
  certificates for its agents from a Vault, or from Kubernetes. OpenBao answers the same requests. It runs in its development
  mode, in memory and without TLS, with a token that is in `tool.yaml`.
- **DHCP goes by a relay.** The controller finds the network of a server by the address of the relay that asked. So the
  relay has an address there, though Kea is in the same network.
- **The network card is told beforehand.** The controller sets no boot order before it knows from which card a server
  boots. So `test.sh` gives the MAC and a fixed address with the server. Before this lab had DHCP both servers stayed in
  `SetBootOrder` without them. We have not tried it since.
- **The test does not try a password again and again.** The BMC locks its account for 30 s after three wrong ones, also for
  the controller. So the test waits until the controller has read the BMC, and then logs in once.

- **The tenant's image is Debian's `generic`, not `genericcloud`.** The kernel of the smaller one has no driver for the
  network cards of this lab. It was written to the disk and started, and could not be reached.
- **The tenant's calls have `--cloud-unsafe-op`.** The project wants them from its cloud part, which this lab does not have. Its
  command line does them with that option.
- **Which disk gets Debian changes.** The controller takes a disk's name in Linux, and a server has two, which Linux names as they
  answer. In one of three runs it was the second.
- **Once in 32 runs the tenant did not get its server.** The controller took the request, and five minutes later the server was
  still `Ready`. We do not know why. The test then prints what the controller says of it. Run `down` and `up` to begin again.
- **After the install the server tries the network six times before its disk.** The project's installer puts all entries of
  network cards first in the boot order. Nothing answers at most of them here, and the firmware waits about a minute at each.
  That was 6.5 of the 10 minutes. We leave it, as it is what the installer does.
- **To give a server back takes minutes of waiting.** The controller switches it off, and waits 2 minutes before it switches it
  on. In our run it did so twice. `power_down_wait` of the controller would shorten that, and this lab leaves it as it is.
- **No BIOS password is set.** The BIOS of this server has no action for it. The controller says so in its log and goes on, as
  it does for all but three makers.

**Gaps in the simulator:**

- **`card: e1000e` in `lab.yaml`.** By default the servers have virtio cards. `scout` leaves out a card that Linux does
  not show as a PCI device itself, and virtio's are one step below it. So it would tell of a server without its first two
  cards.
- **The BMC does not show the ConnectX-7.** Only `scout` finds it, in the server.
- **The cards have to be there before the servers.** If a card's container ends, its server loses the card until it is switched
  off and on.
- **`image/nvme-qemu` stands before the program `nvme`.** QEMU's drives say that namespaces can be deleted, and refuse it. `scout`
  believes them, and the wipe fails. We saw that with QEMU 10.0, and the drives of this lab's 11.1.4 say and refuse the same.
  The wrapper takes that one claim out of the answer, for QEMU's drives alone. `scout` then formats the namespaces
  and does not make them anew.
- **`bmc-1` and `bmc-2`.** The controller wants each BMC at its own address, with Redfish at port 443 and IPMI at 623. By
  compose parliament has all of them at one address, with a port each. The two containers pass on what they get.
- **The BMC takes no list of time servers.** It answers a `PATCH` of `NTPServers` with status 400 and
  `PropertyNotWritable`. With time servers in `controller.toml` the controller tried that three times in 90 s, and went on.
