# Warewulf: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## Memory

A machine needs memory for the image twice when it starts: as it was sent, and unpacked. Linux gives the unpacked one at
most half of the memory that is free then. So the size of the image says how much memory a machine must have. We tried
both of Debian's and both of Rocky Linux's, all from Warewulf's project:

| Image | As sent | Unpacked | Started with | Did not start with | In use once it ran |
|---|---|---|---|---|---|
| Debian 13 | 173 MB | 301 MB | 1280 MiB | 1024 MiB | 503 of 1212 MiB |
| Debian 12 | 195 MB | 639 MB | 2048 MiB | 1536 MiB | 838 of 1960 MiB |
| Rocky Linux 10 | 548 MB | 770 MB | 2560 MiB, the least that we tried | - | 1570 of 2459 MiB |
| Rocky Linux 9 | 930 MB | 1136 MB | 4096 MiB | 3072 MiB | 1419 of 3905 MiB |
| Rocky Linux 9, in two stages | 930 MB | 1194 MB | 2560 MiB, the least that we tried | - | 1610 of 2458 MiB |

Each is one try, and the two stages needed some work by hand on the image. What is in use is what `free` says, and has the
system in it, as that is in memory.

**The lab has 2560 MiB for each machine**, for Debian 12, which fits into 2048 MiB with only 111 MiB left on its root.

**With too little memory a Debian says why, but only on its console**, and only with `console=ttyS0`:

```
Initramfs unpacking failed: write error
Kernel panic - not syncing: VFS: Unable to mount root fs on unknown-block(0,0)
```

Then it stands still. Warewulf does not tell you: it has sent all by then, and `wwctl node status` shows only what was sent
last. Look at `LASTSEEN` there, which starts anew each minute when a machine runs, and grows when it does not.
Rocky Linux 9 with 3072 MiB stood still too, after all was sent, and we saw nothing on its console.

**Ways to load the image.** The lab uses Warewulf's default, a single stage: iPXE loads the kernel and the packed image,
and the kernel unpacks it into its first root, which stays (`rootfs`). Warewulf's script for iPXE would rather have iPXE
unpack the image, but the iPXE of Rocky Linux 9 does not know that command (`imgextract`), and the script goes on without.
With two stages iPXE loads only a small system made by dracut, 65 MB here, which fetches the image and unpacks it into a
`tmpfs` as it comes. So the packed image is never in memory. That is why Rocky Linux 9 started with 2560 MiB, though only
42 MiB were left on its root. It needs the package `warewulf-dracut` in the image, which the published images do not have.

## What runs

| Container | What it is |
|---|---|
| `lab` | The rack, by parliament: two trays with a BMC and a machine each, a switch and a feed |
| `warewulf` | Warewulf's server, with dhcpd and TFTP, all started by systemd |

**Why the lab builds an image.** Warewulf's project publishes packages, and no image of the server. Its repository has a
`Dockerfile` that compiles it on openSUSE Tumbleweed, and wants `--privileged` and the network of the computer. So
[image/Dockerfile](image/Dockerfile) installs the project's package on Rocky Linux 9, as its guide does on a server. It
does not need `privileged`.

What differs from a normal installation:

- **No NFS.** Warewulf usually has the machines mount `/home` and `/opt` from the server. The NFS server is in the kernel
  of your computer, and a container would have to change it. So `nfs` is off in `warewulf.conf`, and the overlay `fstab`,
  which mounts both, is left out of the profile.
- **`wwctl image exec` and `wwctl image shell` do not work**, as the container may not make the namespaces that they
  need. The lab changes the machines by an overlay and by another image.

## Tricks

**To have Warewulf in a container:**

- **The container may write its own cgroups**: `writable-cgroups` in `tool.yaml`, for systemd.
- **`cpio`, `openssh-clients` and `initscripts-service` are installed by name.** Warewulf needs their programs `cpio`,
  `ssh-keygen` and `service`, and its package does not ask for them. A usual Rocky Linux server has them, the image of
  Rocky Linux has not. `pigz` only makes it faster.

**The tool's behaviour:**

- **IPMI has its port by `--ipmiport`**, as the BMCs of the lab share one address. Warewulf calls `ipmitool`, and all of
  `wwctl power` that the lab uses worked.
- **The images are named by their digest alone.** Warewulf refuses a name with a tag and a digest.
- **`--netdev eth0`.** Warewulf's guide for Debian says it too. Without a name for the network card, Debian starts but has
  no address.
- **Your key goes to root of the server**, in `authorized_keys`. Warewulf's overlay `ssh.authorized_keys` gives that file to
  each machine.

**Gaps in the simulator:**

- **A power command is tried again for a minute if it fails.** The simulated BMC refuses it while the machine is on its way
  on or off.
