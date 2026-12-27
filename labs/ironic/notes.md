# Ironic: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## Tricks

These are the places where the lab does not use Ironic as it comes, and why:

| Trick | Why | Whose |
|---|---|---|
| `firmware_update_post_reboot_wait` of 60 s, not 600 | After the update Ironic wants to see the machine start, in the `BootProgress` of the BMC. It looks every 15 s, and a simulated machine starts in about 2 s, so Ironic does not see it. It waits for this long, and goes on with a warning in its log. We tried to have it look every second (`firmware_update_status_interval`). Then it restarts the machine before the BMC has all of the image, and waits for good | The simulated machine's, as it starts so fast |
| One more restart of machine 2 while its BIOS is raised, in `lib.sh`, if it is needed | Ironic looks at the BMC's task every 15 s, and restarts the machine as soon as the task runs. The BMC needs 3 s to take and check the image. If Ironic looks in these 3 s, its restart comes too early, and the new BIOS waits for another one. That is about one run in five. The test then prints a line and restarts the machine by Redfish | Ironic's, as it does not wait for the BMC to have the image |
| `ipa-lldp-timeout=5` and `ipa-inspection-dhcp-wait-timeout=0` for the agent | The second network card of a simulated machine has no cable. The agent waits there for a switch and for an address, and an inspection took 3 minutes or more | The simulated machine's |
| The test waits until the first start of Debian is done and calls `sync`, before the BIOS is raised | Ironic restarts the machine hard for the new BIOS. In one run this came seconds after the first start, and the ssh keys of the machine were empty files after it | The test's, as it is so quick |
| The disk to install to is named by its serial number, in `root_device` | Each machine has two NVMe disks, and Linux can swap the names `nvme0n1` and `nvme1n1` at each start. The test takes the first disk by its place, from what the inspection found | Linux's |
| `--pxe-enabled` for the card of machine 1, in `faults.sh` | The inspection saw this machine start by virtual media, and Ironic then marked its cards as not for the network. Without the trick the machine gets the agent for an inspection, and the installation waits | Ironic's |
| `IRONIC_FAST_TRACK=false` | Metal3 turns it on. Ironic then looks for an agent that still runs from before, and it may be gone | Metal3's |
| 5 minutes until Ironic starts a silent machine again, and 20 until it gives up | So that `faults.sh` ends soon. Metal3 has 20 and 80 | The lab's |

## Good to know

The test does not update the firmware of a BMC. In a trial with Ironic 39.1 on 2026-12-24 Ironic waited for the BMC to
restart by itself, but the simulated one restarts only when it is told to. After some minutes Ironic said that all was
done, while the old version still ran. It helped to send `Manager.Reset` by hand while Ironic waited. That is a gap in
the simulator.

In the same trial, where [Bifrost](https://opendev.org/openstack/bifrost) had installed Ironic, we saw things that do not happen
here:

- A node in Bifrost's inventory needs a UUID of yours. Bifrost sends an empty one, and Ironic refuses it.
- Where Ironic runs the DHCP server itself (`dhcp_provider = dnsmasq`), a machine that is given back gets no address
  any more. If it
  starts by virtual media, its cleaning then has no network. Metal3 has `dhcp_provider = none`. With Bifrost, wait until the
  node is in `clean wait`, and write `MAC,set:lab` into `/etc/dnsmasq.d/bifrost.dhcp-hosts.d/ironic-MAC.conf`, where MAC is that
  of the machine. Or have such a node start by `ipxe`.
- Bifrost's agent waited two minutes at each start for the second card. `systemd.mask=dhcp-interface@enp0s16f1.service` and
  `systemd.mask=systemd-networkd-wait-online.service` in both `kernel_append_params` of `ironic.conf` ended that.

**An inspection by Redfish** finds the memory that the simulated BMC shows, which is not that of the machine. The lab inspects by
the agent, which finds the real one.
