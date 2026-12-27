# Ironic

[Ironic](https://opendev.org/openstack/ironic) is OpenStack's software for real servers. In this lab it installs two
simulated machines over their BMCs. Ironic runs here without the rest of OpenStack, from the image that
[Metal3](https://github.com/metal3-io/ironic-image) publishes.

## Run it

```
cd labs/ironic
docker compose up -d --wait
./test.sh
./faults.sh               # 20 minutes, if you want to see what Ironic does when hardware fails
docker compose down -v
```

On a fast line the start took 67 s, most of it downloads, and the test 8.4 minutes. The test ends with `== all:` and the
seconds, and with exit code 0, when all is well. Run it once for each start: to run it again, begin with the last command.
That one deletes everything but the images that docker pulled.

The times above and below are from one run each, of the test on 2026-12-26 and of `faults.sh` on 2026-12-24, in a virtual
machine with 10 processors and 24 GB. So the lab's machines ran inside a virtual machine too. On 2026-12-27 both were run with
the versions [below](#what-is-in-it), with 8 processors and 18 GB: the test took 7 minutes, twice, and `faults.sh` 20. By
rootless docker, without that virtual machine, the test took 5.6 and 6.1 minutes on 2026-12-26.

After the test `./ssh 2` logs in to the second machine, and you can [look around](#look-around).

## What it shows

`test.sh` has Ironic do the usual work on a new server, step by step:

| Step | What happens | Time |
|---|---|---|
| `enrol` | Ironic gets the address and the login of both BMCs, and the MAC address of each machine | 10 s |
| `inspect` | Ironic starts a small Linux, its agent, on both machines. The agent reports the hardware. The test checks that its serial number is the one that the BMC shows | 85 s |
| `clean` | The agent deletes the partition tables of the disks | 71 s |
| `install` | The agent writes Debian 13 to one disk of each machine. Machine 1 gets the agent by virtual media, machine 2 by the network (iPXE). Then the test logs in to both by ssh, and checks that each runs on the right machine and from the right disk | 116 s |
| `raise the BIOS` | Machine 2 gets BIOS 1.1 by Redfish `SimpleUpdate`. Its Debian stays | 102 s |
| `give back` | Ironic takes machine 1 back, cleans it, and has it ready for the next user | 72 s |

`faults.sh` then breaks machine 1 in three ways while Ironic installs it. [Below](#what-ironic-did-in-the-faults) is
what Ironic did.

## What Ironic did in the faults

Each time, `faults.sh` has Ironic install machine 1 by the network, and makes one fault. It prints a line for each
change that Ironic or the BMC shows. The seconds count from the order to install.

| Fault | What Ironic did | Installed after |
|---|---|---|
| The power is away for 10 s, while the machine loads the agent | The machine stayed off when the power came back. Ironic did not see it, and showed `power on` and `wait call-back` for 5 minutes, while the BMC said `Off`. Then it took the machine for silent, saw that it was off, and turned it on. After that the installation went through | 429 s |
| The network cable is out for 60 s, while the machine loads the agent | Ironic showed nothing. iPXE began to load again by itself soon after the cable was back | 154 s |
| Redfish does not answer for 3 minutes, while the agent writes the image | Ironic showed nothing, and no error. It waited, and went on when the BMC answered again | 262 s |

So the machine was installed every time, and nobody had to help. The 5 minutes in the first row are [a setting of this
lab](#tricks). With Metal3's own setting it is 20.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab.

| What | Where |
|---|---|
| Ironic | `docker compose exec client baremetal node list`, and `node show r1-tray-02` |
| Ironic's API | <http://10.79.0.2:6385/v1/>, with no login. It has no web pages here |
| What Ironic does | `docker compose logs -f ironic` |
| The machines | `./ssh 2`, as root, after `./test.sh`. The test takes the first one back |
| Their BMCs | `https://172.30.0.10:10001` for `r1-tray-01`, and `:10002` for `r1-tray-02`, user `admin`, password `example-password-1` |

## What you need

- What [all labs need](../../README.md#run-a-lab): Linux, best with KVM, docker, some small tools, and the image of
  parliament.
- 12 GB of free memory. Each machine has 4 GB. At most 6 GB were in use in our run.
- 12 GB of free disk. About 7 GB were in use in our run, and 1.5 GB of that is downloaded.
- The internet, for the start. It gets the images, Ironic's agent (352 MB) and Debian (437 MB).

You need no account and no key.

## Tricks

[notes.md](notes.md) says where the lab does not use Ironic as it comes, and why, and what we saw besides.

## What is in it

| Part | Version | Licence |
|---|---|---|
| Ironic, its web server, and dnsmasq for DHCP and TFTP: `quay.io/metal3-io/ironic` | release-40.0 of 2026-12-23, by digest. Ironic 40.0.1.dev1, sushy 5.14.0 | Apache-2.0. The CentOS Stream 9 packages in it have their own |
| The command `baremetal`: `quay.io/metal3-io/ironic-client` | release-40.0 of 2026-12-23, by digest | Apache-2.0 |
| The download of the agent: `quay.io/metal3-io/ironic-ipa-downloader` | 2026-12-03, by digest | Apache-2.0 |
| Ironic's agent, from tarballs.opendev.org | `ipa-centos9-stable-2026.2`, built on 2026-12-23. **Not pinned**: OpenStack replaces the file under the same name, and has none with a date | Apache-2.0, on CentOS Stream 9 |
| Debian's cloud image | 13, 20261217-2695, by its SHA-256 | Many, mostly GPL |
| The simulated hardware: parliament and tyto | parliament v0.4.0, with tyto v0.14.0 | See their repositories |
