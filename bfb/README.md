# A BFB of our own

A BFB is the file by which a server gives the computer on a BlueField card a new system. The server pushes it through the
function rshim of the card, and the card's computer starts from what is in it. This directory makes one of open parts, for
simulated cards: Debian's kernel for arm64, and an installer of ours, which is a shell script.

**What it is not:** it is no image of NVIDIA's, has nothing of one in it, and says nothing of how one behaves. It has none of
the firmware of a card, and Debian's kernel has no drivers for the devices of a real card's computer, so it is not for a real
card. Whoever has the right to use an image of NVIDIA's may push that to a simulated card. We have not tried it, and do not
expect it to start on devices that are QEMU's.

## Make it

```
bfb/build.sh        # writes local/belfry.bfb
```

It takes docker, podman or rootless nerdctl, no root, and about a minute the first time. `nerdctl` 2.4.4 and docker 29.1.3 were
tried. It fetches:

| What | From | Checked by |
|---|---|---|
| Kernel, busybox, curl, jq, mstflint, tar and xz | Debian's archive as it was on one day | The archive's signature |
| `mlx-mkbfb`, which writes the file | [Mellanox/bfscripts](https://github.com/Mellanox/bfscripts), three-clause BSD by its first lines | Its SHA-256 |
| The system, by the installer or with `--with-system` | [Debian's cloud images](https://cloud.debian.org/images/cloud/) | Its SHA-512 |

The licences of what goes into the file, as Debian states them for most of each program. The library files that these need go in
too, and each has its own in Debian's package:

| Program | Licence |
|---|---|
| The Linux kernel | GPL-2.0-only |
| busybox | GPL-2.0-only |
| curl | curl |
| jq | MIT |
| mstflint | BSD-2-Clause or GPL-2.0 |
| tar | GPL-3.0-or-later |
| xz | 0BSD |

The versions are in [versions.env](versions.env). Nothing for arm64 is run for it, so it needs no emulation. Two runs give the
same bytes.

The system is not in the file, as a push is slow: the installer fetches it by the network of the card's computer. `--with-system`
puts it in, for a card without a network:

| | Size | Its push took |
|---|---|---|
| `belfry.bfb`: a kernel of 12 MB, and an initramfs of 13 MB | 25 MB | 34 to 52 seconds |
| With the system | 240 MB | 5 minutes |

That was on 2026-12-28, with Debian's `bfb-install` in a virtual server with KVM, and cuckoo's card, by builds from shortly before
cuckoo v0.5.0 and tyto v0.16.0. The card's computer ran in software, on a computer with 32 processors that did other work too. It
answered by ssh 4 to 7 minutes after the push of `belfry.bfb` began, and 9 with the system in the file. Writing the system took
some 2 to 4 of them, and 45 seconds in QEMU alone. The network `tmfifo_net0` is no faster than a push: 0.6 MB/s.

On 2026-12-29 both were pushed with the released cuckoo v0.5.0 and tyto v0.16.0, in [the lab](../labs/bluefield). There the server
was a virtual machine inside another, which makes a push slower: the file with the system took 17 minutes, and 3 minutes later the
card started from its disk.

## Push it

In the server, with Debian's package `rshim`:

```
bfb-install --bfb belfry.bfb --config bf.cfg --rshim rshim0
```

It shows each step, and ends when the installer has. Then the card's computer starts from its disk, and
`ssh debian@192.168.100.2` goes there, over the network `tmfifo_net0` that the server has with it. The server needs an address
there, `ip address add 192.168.100.1/30 dev tmfifo_net0`.

`bf.cfg` is read as a shell script. This one installs the system and nothing else, as no file with firmware is named:

```
SSH_KEY="ssh-ed25519 AAAA... me@example"
```

These names and defaults are those of [NVIDIA's documentation of
bf.cfg](https://networking-docs.nvidia.com/bsp/480/customizing-bluefield-software-deployment-using-bf-cfg):

| Name | Default | |
|---|---|---|
| `UPDATE_DPU_OS` | `yes` | With anything else the disk is not touched |
| `WITH_NIC_FW_UPDATE` | `yes` | With anything else the network card keeps its firmware |
| `UPDATE_BMC_FW` | `yes` | With anything else the BMC keeps its firmware |
| `BMC_REBOOT` | `no` | With `yes` the BMC is started again after it got new firmware, which is in use only then |
| `device` | the first disk, NVMe before others | The disk that is written, such as `/dev/nvme0n1`. All on it is lost |
| `BMC_USER`, `BMC_PASSWORD` | `root`, none | The login at the BMC. Without a password it is not updated |
| `BMC_IP_TIMEOUT`, `BMC_TASK_TIMEOUT` | `600`, `1800` | Seconds that the BMC has to answer at all, and to end the update. Each request may take 30 more, and that with the file 15 minutes |
| `NET_RSHIM_MAC` | the first port that gets no address by DHCP | The MAC address of the card's end of the network with the server, in small letters or capital ones |
| `bfb_modify_os` | none | A function that you define, called with the new system at `/mnt` |

And these are ours. A `FILE` is a URL, or a path in the BFB:

| Name | Default | |
|---|---|---|
| `SSH_KEY` | none | A public key with which `debian` may log in. `sudo` asks for nothing |
| `debian_PASSWORD` | none | The hash of a password for `debian`, as `openssl passwd -6` makes it. In single quotes, as it has a `$` |
| `HOST_NAME` | `bluefield` | |
| `CONSOLES` | `ttyAMA0 hvc0` | The kernel's consoles. The server reads the second at `/dev/rshim0/console`. One may have a speed, as `ttyAMA0,115200` |
| `NIC_FW_FILE` | none | An image for the network card, which `mstflint` burns |
| `BMC_FW_FILE` | none | A file for the BMC, which its Redfish `UpdateService` gets by `HttpPushUri` |
| `BMC_ADDRESS` | none | The address of the BMC, with a port if it is another than 443. Its certificate is not checked |
| `IMAGE_URL`, `IMAGE_SHA512` | [versions.env](versions.env) | Another system |
| `LOG_PORT` | `log` | The name of the virtio serial port whose other end is the card's log, as a server reads it in `/dev/rshim0/misc` |

`build.sh --files DIR` puts the files of a directory into the BFB, as `/files/NAME`. No firmware is part of belfry.

## What the installer does

1. It reads `bf.cfg`, checks the timeouts, `CONSOLES` and `NET_RSHIM_MAC`, and asks for an address at each network port.
2. It fetches the system, checks its sum, writes it to the disk, and has cloud-init set it up at its first start: the name, the
   key and the network. It asks no cloud for anything.
3. It burns the firmware of the network card. The card uses it after its next cold start, so once the server's power was off.
4. It gives the BMC its firmware and waits until the task of the update is over, and 45 seconds more: some firmware then starts
   again by itself, and forgets the task. If it does, the installer waits until it is back and says which version it has. The same
   one as before is a warning. If it does not, the installer starts the BMC again if it is to.
5. It says that it is done, and starts the computer from the disk.

It tells each step on the console, and at the port `LOG_PORT` if the computer has that. Without the port `bfb-install` sees no
end, and has to be stopped by hand.

**When a step fails:** that of the network card or the BMC is a warning, and the last line counts them. If a setting is wrong or
the system cannot be installed, the last line is a `CRITICAL ERROR` with the reason, nothing more is done, and the computer waits
with a shell of root's on its console. `bfb-install` ends with 0 then too. Until the sum of the system is right, the disk is as
it was. If the writing itself fails, the start of the disk is cleared, so that no half system starts.

## Change what it installs

- **A package more, or a file:** define `bfb_modify_os` in `bf.cfg`. The new system is at `/mnt` then, and
  [cloud-init](https://cloudinit.readthedocs.io/) reads what is in its `/etc/cloud/cloud.cfg.d` at the first start:

  ```
  bfb_modify_os() { echo 'packages: [tcpdump]' > /mnt/etc/cloud/cloud.cfg.d/98-mine.cfg; }
  ```

- **Another system:** `IMAGE_URL` and `IMAGE_SHA512`. It is a `tar.xz` with one image of a disk in it, that starts by UEFI and
  has cloud-init, GRUB and its root on ext4. It is held in memory first, as it was fetched: 215 MB for the one of Debian.
- **The installer itself:** [install.sh](initramfs/install.sh). `./test.sh` tests what it does by itself, in seconds, by bash.
  `./build.sh` runs the same by the shell and the programs of busybox, which is what the installer has. `./test-machine.sh` has a
  virtual machine install itself from the BFB, in two minutes, with QEMU for arm64.
