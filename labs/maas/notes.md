# MAAS: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The rack, by parliament: two trays with a BMC and a machine each, a switch and a feed |
| `maas` | MAAS, region and rack in one, with its own DHCP, DNS, proxy and web server |
| `db` | PostgreSQL, for MAAS |

**Why the lab builds an image.** The project of MAAS publishes a snap and Debian packages, and no image. The images of
MAAS on Docker Hub are other people's. So [image/Dockerfile](image/Dockerfile) installs the project's packages on
Ubuntu 26.04, for which alone it has MAAS 3.8. `systemd` runs in the container, because MAAS starts and stops its DHCP
server and others by it. It does not need `privileged`.

| File | What it says |
|---|---|
| `image/Dockerfile` | Which Ubuntu and which packages. Both archives are taken as they were on one day |
| `image/setup.sh` | Makes MAAS's tables in the database and its first user |
| `maas.sh` | What `test.sh` and `faults.sh` share |

## Tricks

**To have MAAS in a container:**

- **The container may write its own cgroups and set up networks**: `writable-cgroups`, `NET_ADMIN` and `NET_RAW` in
  `tool.yaml`. The first is for systemd, the others for MAAS's DHCP server and its look at the network.
- **`setup.sh` does the work of the package `maas-region-controller`.** That package wants PostgreSQL in the same place.
  The lab installs the packages below it, and does its few steps when the container first starts.
- **`sudo` is installed by name, and `tmp.mount` is off.** MAAS's packages use `sudo` but do not ask for it, as every
  Ubuntu server has it. The other would have systemd mount a `/tmp`, which it may not do here.
- **chrony is told to start.** Ubuntu does not start it in a container. It cannot set the clock of your computer, as
  the container has no right to do so. It only tells the machines the time.

**The tool's behaviour:**

- **MAAS may restart itself when it first starts.** Its service `maas-apiserver` fails if `maas-regiond` has not yet
  made a
  certificate for it, and when it starts again, systemd restarts `maas-regiond` too. `up` waits until both answer.
- **MAAS does not learn the BMC of a machine that enlists itself here.** The test sets it, by the MAC. MAAS looks for a
  BMC from inside the machine, but not in a virtual one.
- **`testing_scripts=none`** leaves out the disk tests when MAAS commissions a machine, to save time.
- **`disable_root: false`** goes to each machine with its installation. MAAS gives your key to the user `ubuntu`, and
  the
  scripts of these labs log in as `root`.
- **MAAS says that it is ready before it can answer a machine.** What a machine asks as it starts goes to MAAS's rack
  controller, at port 5248, and that answered 404 or not at all for up to two minutes after the API was there, in two of six
  starts. A machine that asks then gives up, and MAAS never learns of it. So `up` waits for that answer too.
- **MAAS's proxy refuses the machines for up to two minutes after MAAS is ready.** It answers 403 until MAAS has told it of their
  network. A machine that enlists itself then gets no packages. The program that MAAS runs in it ends with an error (`KeyError:
  'runtime'`), and MAAS shows the machine as `Commissioning` for good. So the test waits until the proxy hands something out.

**To switch the machines by IPMI**, which this lab does not do, give MAAS these settings in the place of those of Redfish. We
tried them by hand:

| Setting | Value |
|---|---|
| `power_type` | `ipmi` |
| `power_address` | `ipmi` of parliament's inventory, with the port |
| `power_driver` | `LAN_2_0` |
| `cipher_suite_id` | `17` |
| `power_boot_type` | `efi` |
