# An NVL72-shaped rack

A whole rack on your computer: 18 compute trays with 4 GPUs each, 9 NVLink switch trays, 8 power shelves and two power feeds.
Each of the 35 has a BMC that answers Redfish. All 72 GPUs are linked to all 18 switches, two in each switch tray. Pull a
cartridge, turn off a switch, or cut the power, and see what every GPU has left.

Nothing here runs an operating system. The rack is modeled, so it starts in seconds and needs no KVM.

```
cd labs/nvl72
docker compose up -d --wait
./rack
```

```
feeds       feed-1 on   feed-2 on
shelves     on on on on on on on on
busbar      on, 97.2 kW of 150
cartridges  in in in in
nvswitches  on on on on on on on on on

tray        host  NVLinks up, of 18: GPU 0  1  2  3
tray-1      on                        18  18  18  18
tray-2      on                        18  18  18  18
...
GPUs with all 18 links: 72 of 72
```

Keep it on the screen in a second terminal with `watch -n 1 ./rack`.

## Break it

**Pull a cable cartridge.** The first GPU of every tray loses all its links:

```
./api facts/path '{"path": "cartridge-1", "out": true}'      # false puts it back
```

**Turn off a switch tray**, by its BMC, as a tool would. Every GPU goes from 18 links to 16:

```
bmc() { curl -sk -u admin:example-password-1 "https://127.0.0.1:$1/redfish/v1/$2" "${@:3}"; }
bmc 10001 Systems/1/Actions/ComputerSystem.Reset --json '{"ResetType": "ForceOff"}'     # "On" turns it on again
```

**Cut one feed.** Four shelves go dark, and the other four carry the rack:

```
./api facts/feed '{"feed": "feed-1", "on": false}'           # true gives it back
```

**Cut both feeds, and give them back.** The shelves come up by themselves. The trays do not: somebody has to turn them on. Does
your automation?

## Point your tool at it

| Port of 127.0.0.1 | BMC |
|---|---|
| 10001 to 10009 | `nvswitch-1` to `nvswitch-9` |
| 10010 to 10017 | `shelf-1` to `shelf-8` |
| 10018 to 10035 | The trays, in the order of their names as text: `tray-1`, `tray-10`, `tray-11` and so on |

The login is `admin` with `example-password-1`, and the certificates are self-signed. The first GPU of `tray-1`, and one of its
links:

```
bmc 10018 Systems/1/Processors/GPU_0 | jq
bmc 10018 Systems/1/Processors/GPU_0/Ports/NVLink_0 | jq .ActiveWidth
```

A width of 0 is a link that is down. `./test.sh` does all of the above and checks what the BMCs say. `docker compose down -v` ends
the lab.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab. No machine
here has a system to log in to.

| What | Where |
|---|---|
| The BMCs | `https://172.30.0.10:10001` to `:10035`, or the same ports of `127.0.0.1`. [Which is which](#point-your-tool-at-it) |
| The rack as a table | `./rack` |
| The rack as a graph | `./api site`, and questions in GraphQL |

## What is real about it

**The shape is, and nothing else.** The numbers of trays, GPUs, switches, links and power shelves are those of a GB200 NVL72, by
NVIDIA's [user guide][1], [page on NVLink][2] and [reference architecture][3]. Names, models, readings, power, the two feeds,
and which link is in which cartridge are invented. This is no model of a product, and says nothing about how one behaves. NVIDIA
has no part in it.

## What it needs

- docker with compose 2.24.7 or later on an amd64 computer, `curl` and `jq`. No KVM.
- 2 GB of free memory, and 1 GB of free disk for the image of parliament.
- Time: `up` took 4 s once the image was there, and the test 39 s.

[notes.md](notes.md) says how it is made.

Run on 2026-12-31 with parliament v0.7.0 and its tyto v0.17.0, on Ubuntu 24.04 with docker 29.1.3 and compose 2.40.3, in a virtual
machine with 8 processors and 26 GB. On a computer that was busy with other work the test took 84 s.

[1]: https://docs.nvidia.com/dgx/dgxgb200-user-guide/hardware.html
[2]: https://docs.nvidia.com/base-command-manager/product-manuals/nvidia-mission-control/nvlinkinfo
[3]: https://docs.nvidia.com/dgx-superpod/reference-architecture-scalable-infrastructure-gb200/latest/dgx-superpod-components.html
