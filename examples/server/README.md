# One server

An ordinary 2U server that does not exist: two processors, four memory modules, two disks, a network card with two ports, three
fans, two power supplies, and a BMC. The BMC answers Redfish and IPMI as a BMC does, so you can try a tool, a script or an idea
on it, and break it as often as you like.

At the top of this repository:

```
docker compose up -d --wait
```

You need docker with compose 2.24 or later. For what follows you also need `curl` 7.82 or later, `jq` and `ipmitool`.

The first start fetches the image of [tyto](https://github.com/sineferro/tyto) v0.16.1, which plays the server.

## Five things to try

Some short names first. The login is an example that everybody knows, and both ports are open to your own computer only.

```
R=https://127.0.0.1:8443/redfish/v1
bmc() { curl -sk -u admin:example-password "$@"; }
ipmi() { ipmitool -I lanplus -H 127.0.0.1 -p 8623 -U admin -P example-password "$@"; }
act() { docker compose exec -T machine act "$@" < /dev/null; }
```

`bmc` and `ipmi` ask the BMC, as a tool does. `act` is you, standing at the machine: it pulls parts and breaks things.

### 1. Read it by Redfish

```
$ bmc $R/Systems/1 | jq -c '[.Model, .SerialNumber, .PowerState]'
["Example 2U Server","EXAMPLE-SYS-0001","Off"]
```

### 2. Turn it on

```
$ bmc $R/Systems/1/Actions/ComputerSystem.Reset --json '{"ResetType": "On"}'
$ bmc $R/Systems/1 | jq -c '[.PowerState, .BootProgress.LastState]'
["PoweringOn","None"]
```

It starts as a server does, but in seconds. Ask again a little later:

```
$ bmc $R/Systems/1 | jq -c '[.PowerState, .BootProgress.LastState]'
["On","OSRunning"]
```

No operating system runs on it. The server only says so.

### 3. Read its sensors by IPMI

```
$ ipmi sdr
Inlet Temp       | 22 degrees C      | ok
CPU1 Temp        | 54 degrees C      | ok
CPU2 Temp        | 51 degrees C      | ok
Fan1             | 7200 RPM          | ok
...
```

### 4. Break something

Hold a processor at 97 degrees. A second later it is past its critical threshold (`ucr`), and Redfish reads the same:

```
$ act machine/hold '{"signal": "cpu1.temp", "value": "97"}'
$ ipmi sdr type temperature
Inlet Temp       | 01h | ok  | 55.1 | 23 degrees C
CPU1 Temp        | 02h | ucr |  3.1 | 97 degrees C
CPU2 Temp        | 03h | ok  |  3.2 | 51 degrees C
$ bmc $R/Chassis/1/Sensors/CPU1Temp | jq -c '[.Reading, .Thresholds.UpperCritical.Reading]'
[97,95]
```

The health of a part does not follow its sensors here: you set it apart.

```
$ act machine/condition '{"component": "cpu1", "health": "critical"}'
$ bmc $R/Systems/1/Processors/CPU1 | jq -c .Status
{"State":"Enabled","Health":"Critical"}
```

Now let the Redfish service of the BMC hang for 20 seconds. A client gets no answer, while IPMI goes on:

```
$ act surface/set '{"controller": "bmc", "surface": "redfish", "state": "stuck", "for": "20s"}'
$ curl -sSk -m 3 $R
curl: (28) Connection timed out after 3002 milliseconds
$ ipmi power status
Chassis Power is on
```

### 5. Go back

Half a minute later, when the service has started again, take a snapshot, pull a disk, and go back:

```
$ act snapshot > before.json
$ act machine/remove '{"component": "disk2"}'
$ bmc $R/Systems/1/Storage/1/Drives/2 | jq -c .Status
{"State":"Absent","Health":"OK"}
$ docker compose exec -T machine act restore - < before.json
$ bmc $R/Systems/1/Storage/1/Drives/2 | jq -c .Status
{"State":"Enabled","Health":"OK"}
```

`docker compose restart` gives you the server as it was at first, and `docker compose down` ends it.

## Change it

The server is a few files in [roost](../../roost), and each says in its first lines what it holds. To make a server of
your own, copy `roost/machines/server.yaml` and `roost/platforms/server` under another name, write that name for `server` in the
copies (at `platform` in the first, at `captures` in `L1.yaml`), and start it with `MACHINE=NAME docker compose up -d`.

| File | What it holds |
|---|---|
| [roost/machines/server.yaml](../../roost/machines/server.yaml) | What Redfish shows: each resource with its first values. It is long, but simple |
| [roost/platforms/server/hardware.yaml](../../roost/platforms/server/hardware.yaml) | The machine behind that: its parts, what the sensors measure, how long it takes to start |
| [.../controllers/bmc/L1.yaml](../../roost/platforms/server/controllers/bmc/L1.yaml) | What the BMC can do, the sensors of IPMI, and which values of Redfish follow the machine |
| [.../images.yaml](../../roost/platforms/server/images.yaml) and [bundles/b1.yaml](../../roost/platforms/server/bundles/b1.yaml) | The firmware images that the BMC takes, and the versions it starts with |
| [.../topology.yaml](../../roost/platforms/server/topology.yaml) | That it has one BMC |

Try a third disk. In `roost/machines/server.yaml`, add a line below the two in `Drives`:

```
        - {"@odata.id": /redfish/v1/Systems/1/Storage/1/Drives/3}
```

Copy the resource of disk 2 below itself, with a 3 in its `path`, `Name` and `SerialNumber`. Then check the files and start
again:

```
$ docker compose exec -T machine tyto roost check /roost < /dev/null
roost sha256:...
$ docker compose restart && docker compose up -d --wait
$ bmc $R/Systems/1/Storage/1/Drives/3 | jq -c '[.Name, .SerialNumber]'
["Disk 3","EXAMPLE-DISK-0003"]
```

A mistake in a file is named with its place. To pull that disk as you pulled disk 2, name it in `hardware.yaml` and in the last
rows of `L1.yaml` too.

## Where to go next

- **Your own tool.** Point it at `https://127.0.0.1:8443` or at UDP port 8623, with the login `admin` and `example-password`. The
  certificate is made at each start, so tell the tool not to check it. If a port is taken, set `REDFISH_PORT` or `IPMI_PORT`.
- **More to break.** tyto's guide to its [operator
  API](https://github.com/sineferro/tyto/blob/main/docs/guides/operator.md) lists all that `act` can do, such as late and wrong
  answers, a power cut, or a firmware update that fails.
- **A machine like yours.** [Make a machine from a capture](../capture) copies this server as you would a real one.
- **A whole lab.** In the [labs](../../labs) real tools install systems on simulated machines.

`./test.sh` does the five things with a server of its own beside yours, checks each answer, and deletes that server again.

Run on 2026-12-30 on Ubuntu 24.04 with docker 29.1.3, compose 2.40.3, ipmitool 1.8.19 and tyto v0.16.1. Every value of the server
is invented. It is like no product, and says nothing about one.
