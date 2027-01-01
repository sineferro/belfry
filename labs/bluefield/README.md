# A server with a BlueField card

A simulated server with a simulated BlueField-3 in its slot. The card has a computer of its own, and a BMC of its own. You log in
to the server, look at the card, log in to the card, and push a new system to it with `bfb-install`, as you would with a real one.

```
cd labs/bluefield
docker compose up -d --wait
./ssh 1
```

The first time `./ssh` waits for about a minute, while the server boots and installs Debian's `rshim`, `mstflint` and `lspci`.
You are root in the server then, and it says what to try:

```
root@server-1:~# lspci -d 15b3:
01:00.0 Ethernet controller: Mellanox Technologies MT43244 BlueField-3 integrated ConnectX-7 network controller
02:00.0 DMA controller: Mellanox Technologies MT43162 BlueField-3 Lx SoC Management Interface
root@server-1:~# ls /dev/rshim0
boot  console  misc  rshim
root@server-1:~# cat /dev/rshim0/misc
...
DEV_NAME        pcie-0000:02:00.0
DEV_INFO        BlueField-3(Rev 0)
OPN_STR         SIM-BF3-1R
```

The first of the two is the card's network port, which the kernel's driver `mlx5_core` has. The second is for the driver `rshim`,
by which a server reaches the card's computer.

`docker compose down -v` ends the lab.

## Log in to the card

From the server, over the network `tmfifo_net0` that the driver `rshim` makes. The card's computer has an Arm processor:

```
root@server-1:~# ssh card
debian@first:~$ uname -nm
first aarch64
```

If it does not answer yet, it still boots: it runs in software, and is slower than the server. Its console is there from the first
moment. Press Enter for its login. The user is `debian`, with the password `example-password-1`, and Ctrl-A, `k`
and `y` end it. The line `TIOCEXCL failed` at its start does no harm:

```
root@server-1:~# screen /dev/rshim0/console
```

## Push a new system

`belfry.bfb` is in the server already. It is [ours, of open parts](../../bfb), and `bf.cfg` tells it what to do: install Debian
with the name `second`, and give the card's network port and the card's BMC other firmware. **A push takes 5 to 8 minutes**, as
the card's computer runs in software:

```
root@server-1:~# bfb-install --bfb belfry.bfb --config bf.cfg --rshim rshim0
Checking if local host has root access...
Checking if rshim driver is running locally...
Pushing bfb + cfg
4.25MiB 0:00:24 [ 184KiB/s] [                     <=>                          ]
...
Collecting BlueField booting status. Press Ctrl+C to stop...
 INFO[MISC]: the stream is whole
 INFO[MISC]: The installer of belfry has started
 INFO[MISC]: Fetching the system
 INFO[MISC]: Writing the system to /dev/nvme0n1
 INFO[MISC]: Setting the system up
 INFO[MISC]: The system is installed
 INFO[MISC]: Burning the network card's firmware
 INFO[MISC]: The network card has new firmware, in use after its next cold start
 INFO[MISC]: Updating the BMC's firmware
 INFO[MISC]: The BMC has taken its firmware
 INFO[MISC]: The BMC starts again
 INFO[MISC]: Installation finished, warnings: 0. Rebooting...
```

Follow it from a second terminal, in the same directory. This is the card's console, where the new system starts:

```
./ssh 1 -t screen /dev/rshim0/console
```

While the file is on its way the card's computer is down, and the network port of the server has no link. Then the installer runs,
and at its end the card starts from its disk. About a minute later there is a new system:

```
root@server-1:~# ssh card hostname
second
```

**The network port's firmware** is written, and runs after the card's next cold start:

```
root@server-1:~# mstflint -d 01:00.0 q | grep FW
FW Version:            32.99.2000
FW Version(Running):   32.99.1000
FW Release Date:       31.3.2026
```

So take the server's power away and give it back, by its BMC, from your own computer. The card's computer runs on meanwhile, as
the slot keeps its power. Before the push the version was 32.99.1000, and now it is 32.99.2000 alone:

```
curl -sk -u admin:example-password-1 https://172.30.0.10:10001/redfish/v1/Systems/1/Actions/ComputerSystem.Reset \
  --json '{"ResetType": "PowerCycle"}'
./ssh 1 'mstflint -d 01:00.0 q | grep FW'
```

`./ssh` says that the machine does not answer yet, and waits some 20 seconds until it does. A login in the server from
before hangs, and ends with `Broken pipe` once you press Enter. `./ssh 1` logs in anew.

## The card's own BMC

A BlueField has a BMC beside that of the server, with an address of its own. It is simulated, too:

```
$ dpu() { curl -sk -u admin:example-password-1 "https://172.30.0.11:10001/redfish/v1/$1" "${@:2}"; }
$ dpu Systems/Bluefield | jq -c '[.PowerState, .BootProgress.LastState]'
["On","OSRunning"]
$ dpu Managers/Bluefield_BMC | jq .FirmwareVersion
"BF-99.99-1"
```

Before the push the version was `BF-23.10-4`. The installer gave the BMC its firmware by Redfish, and started it again. That file
says `example BMC 1` and nothing else. The simulated BMC knows it by its sum.

The server's BMC sees the card from its side. Both have the serial number that `lspci -vv` reads in the server, and the MAC
address of its network port:

```
$ host() { curl -sk -u admin:example-password-1 "https://172.30.0.10:10001/redfish/v1/$1" "${@:2}"; }
$ host Chassis/1/NetworkAdapters/DPU1 | jq .SerialNumber
"EXAMPLE-DPU-0001"
$ host Chassis/1/NetworkAdapters/DPU1/NetworkDeviceFunctions/P1 | jq .Ethernet.MACAddress
"02:00:00:0c:f9:60"
$ ./ssh 1 cat /sys/class/net/enp1s0np0/address
02:00:00:0c:f9:60
```

## Cut a push off

Press Ctrl-C while the bar of `bfb-install` moves. It says `Error: Failed to push boot stream via local rshim`. Or push only a
part:

```
root@server-1:~# head -c 8M belfry.bfb > part.bfb
root@server-1:~# bfb-install --bfb part.bfb --rshim rshim0
...
 INFO[MISC]: the stream is over
 ERR[MISC]: CRITICAL ERROR: the stream is refused: the stream ends before its last image does
```

The card has power, and its computer waits: nobody can log in. That stays so if you switch the server off and on. Push the whole
file, as above, and it comes back.

## Put in another card

This is you at the server, with a screwdriver. The card's computer loses its power for it, so have it write what is still in its
memory first, or files that are seconds old may be empty afterwards:

```
$ ./ssh 1 ssh card sync
$ ./api operator/machine-replace '{"enclosures": ["dpu-1"], "body": {"component": "card", "serial": "EXAMPLE-DPU-0002",
    "identity": {"mac.P1": "02:00:00:00:b7:02"}}}' | jq -c '.enclosures["dpu-1"].done'
true
```

The server has the other card some seconds later, so wait for its address first:

```
$ until ./ssh 1 'grep -s 02:00:00:00:b7:02 /sys/class/net/enp1s0np0/address'; do sleep 1; done
02:00:00:00:b7:02
$ ./ssh 1 'lspci -s 01:00.0 -vv | grep Serial'
			[SN] Serial number: EXAMPLE-DPU-0002
	Capabilities: [150 v1] Device Serial Number 02-00-00-03-00-0c-f9-60
```

The server ran on, and both BMCs have the new numbers too. The `Device Serial Number` is another number, made of the GUID of the
card's port. It is still that of the first card, as only the two numbers that you gave became others.

The card's computer starts again meanwhile, and `ssh card` answers after a minute. It is the new card's in name only: its disk is
the one of before, with the system on it, and so is the firmware.

`./test.sh` does all of this and checks each side. It begins with the first card and the first versions, so run it in a lab that
had no push and no other card.

## Another BFB

If you have the right to use a BFB of a vendor's, copy it to the server and name it in place of ours:
`./ssh 1 'cat > mine.bfb' < mine.bfb`, and there `bfb-install --bfb mine.bfb --rshim rshim0`. We have not tried any, it may well
not start on a computer that is QEMU's, and whether your agreement allows this use is yours to read.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs and the APIs of any lab. Here there are:

| What | Where |
|---|---|
| The server | `./ssh 1`, as root |
| The card's computer, by ssh | `./ssh 1 -t ssh card`. In the server it is `192.168.100.2`, user `debian`, with the lab's key |
| Its console | `./ssh 1 -t screen /dev/rshim0/console`, user `debian`, password `example-password-1` |
| The card's BMC, by Redfish | `https://172.30.0.11:10001`, user `admin`, password `example-password-1` |
| The server's BMC, by Redfish | `https://172.30.0.10:10001`, the same login |
| The server's BMC, by IPMI | The same address and port, over UDP. The server's console, which `~.` ends: `ipmitool -I lanplus -H 172.30.0.10 -p 10001 -U admin -P example-password-1 sol activate` |
| What the simulation knows of both | `./api status \| jq .facts.enclosures` |
| What the server pushes | `http://172.30.0.5/belfry.bfb`, and `/root/bf.cfg` in the server |

## What is real about it

- **Real:** Linux in the server and on the card, its driver for the card, and `rshim`, `bfb-install`, `mstflint` and `lspci` from
  Debian.
- **Simulated:** the card, by [cuckoo](https://github.com/sineferro/cuckoo), both BMCs, and the slot that joins them. The card's
  computer is a virtual machine of QEMU's, with none of a BlueField's own devices.
- **Invented:** versions, serial numbers and firmware. No firmware here holds a program.
- **Published by NVIDIA:** what the card's BMC [answered once](../../third-party/nvidia-infra-controller), the names of fields and
  settings, and the numbers by which `lspci` knows the card.
- **Not the same everywhere:** Redfish on the card's BMC has another version of the network port's firmware than `mstflint`, as
  the two are not tied together. The server's BMC has the MAC address of the card's port at the card, and another one at
  `Systems/1/EthernetInterfaces/DPU1`: that is of a second network card of the virtual machine, which stands for the interface.
- **Not told by the card's BMC:** that a push is on its way or was cut off. It goes on to say `OSRunning`. The server's
  BMC goes by that, so its `Systems/1/EthernetInterfaces/DPU1` says `LinkUp` while the port in the server has no link.
- **Not there:** DOCA, which is NVIDIA's libraries and services for programs on the card, and traffic. Nothing is at the other
  end of the card's cable.

No firmware, BFB or software for the card of NVIDIA's is fetched, but for the free script that [writes our
BFB](../../bfb#make-it). The lab says nothing about how a real card behaves.

## What it needs

- What [every lab](../../README.md#run-a-lab) needs, and for `./test.sh` `ipmitool` and `script`, which is of util-linux.
- The internet. The systems and packages come from Debian, and a script for the BFB from GitHub.
- 6 GB of free memory, of which the server and the card have 2 GiB each, and 8 GB of free disk.
- Time: `up` took 58 s with the images there, the login at the server was ready about a minute later, and that at the card half
  a minute after this. `./test.sh` took 18 minutes, of which its two pushes took 8 and 7 until one could log in to the new
  system.
- Without KVM it was not run.

## Tricks

[notes.md](notes.md) says what runs in which container, and what the lab does so that it works, and why.

## Versions and licences

Run on 2026-12-31 with the released images, parliament v0.7.0, its tyto v0.17.0 and cuckoo v0.5.3 among them, on Ubuntu 24.04
with docker 29.1.3 and compose 2.40.3, in a virtual machine with 8 processors and 26 GB. On a computer that was very busy with
other work `./test.sh` took 27 and 34 minutes, and once it gave up after the first push, as the card's new system did not answer
within 5 minutes. Older ones do not do for this lab: such a tyto cannot give a card's computer its orders, and such a
cuckoo has no `rshim`.

| What | Version | Licence |
|---|---|---|
| Debian's cloud images, for the server and the card | 13, of 2026-12-17, by their sums | Many free ones, in `/usr/share/doc` of the machine |
| rshim with `bfb-install`, mstflint, pciutils | 2.2.2, 4.31.0 and 3.13.0, from Debian. **Not pinned**: the server takes the newest of Debian 13 | BSD-3-Clause or GPL-2.0, BSD-2-Clause or GPL-2.0, GPL-2.0-or-later |
| nginx | 1.29.5, by its digest | BSD-2-Clause |
| What the BFB is made of | [versions.env](../../bfb/versions.env) | [Its page](../../bfb) |

Nothing here needs an account or a key.
