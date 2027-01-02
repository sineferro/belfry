# Two servers in a room

Two servers that do not exist, each with four GPUs and two power supplies, in a room with an air handler. Each supply has a
cord on a switched PDU of its own. [tyto](https://github.com/sineferro/tyto) plays the two servers, and
[updraft](https://github.com/sineferro/updraft) the room, the air and the PDUs. updraft tells each server how warm its air is
and which of its cords has power, and the server answers with what it draws and how fast its fans turn. Every value is
invented.

Here:

```
docker compose up -d --wait
```

You need docker with compose 2.24.7 or later, and `curl`, `jq` and `snmpset` of [net-snmp](http://www.net-snmp.org/)
(`apt install snmp`). The first start fetches the images of tyto v0.19.0 and updraft v0.3.0.

## What to try

Some short names first. `act` is you at the first server, and `plant` is you in the room, both by an operator API. `see` shows the
air in the aisle behind the rack, the first server's inlet, watts and fan speed, and what each of its cords draws.

```
bmc() { curl -sk -u admin:example-password "$@"; }
act() { docker compose exec -T machine act "$@" < /dev/null; }
second() { docker compose exec -T -e ACT_PORT=9444 machine act "$@" < /dev/null; }
plant() { docker compose exec -T -e ACT_PORT=9600 -e ACT_BASE=/v0/ machine act "$@" < /dev/null; }
see() {
  plant plant | jq -c 'def r: . * 10 | round / 10; .plant.devices["r1/n1"] as $n |
    {aisle: (.plant.rooms["gpu-room"].aisles["row/rear"].temperature | r), inlet: ($n.inlet | r), watts: ($n.watts | r),
     fans: (($n.speed // 0) * 100 | round), cords: .told["r1/n1"].feeds}'
}
R=https://127.0.0.1:8443/redfish/v1
sensor() { bmc "$R/Chassis/1/Sensors/$1" | jq -c '[.Reading, .ReadingUnits]'; }
```

The plant goes 20 times as fast as real time from here on, and so do the servers. The rack has two more servers, which updraft
works out itself, busy all the time. Wait some 15 seconds after each step. Your numbers
will differ a little, as they move all the time.

```
$ plant clock/scale '{"scale": 20}'
$ see
{"aisle":33.2,"inlet":22,"watts":564,"fans":30,"cords":[282,282]}
```

**Load** both servers' GPUs. Redfish shows that the server draws more and its fans turn faster, and updraft that the aisle warms:

```
$ gpus='{"inputs": [{"signal": "gpu1.load", "value": "1"}, {"signal": "gpu2.load", "value": "1"},
    {"signal": "gpu3.load", "value": "1"}, {"signal": "gpu4.load", "value": "1"}]}'
$ act machine/inputs "$gpus"
$ second machine/inputs "$gpus"
$ see
{"aisle":37.4,"inlet":22,"watts":2410,"fans":51,"cords":[1205,1205]}
$ sensor Fan1
[6120,"{rev}/min"]
```

**Switch the air handler off.** The room warms, so the server's inlet does, and its fans follow:

```
$ plant airHandler/off '{"of": "gpu-room/crah1"}'
$ see
{"aisle":41.4,"inlet":26.9,"watts":2418,"fans":54,"cords":[1209,1209]}
$ sensor Inlet_Temp          # some 15 seconds later
[29,"Cel"]
$ sensor Fan1
[6840,"{rev}/min"]
$ sensor Total_Power
[2428,"W"]
$ plant airHandler/on '{"of": "gpu-room/crah1"}'
```

**Switch an outlet off** by SNMP: the first one of PDU `r1-a`. The server runs on with its other cord:

```
$ snmpset -v2c -c private -On 127.0.0.1:1161 .1.3.6.1.4.1.32473.1.1.3.1.6.1 i 2
$ see
{"aisle":37.4,"inlet":22.1,"watts":2439,"fans":52,"cords":[0,2439]}
$ act machine/power
[{"computer":"host","power":"on"}]
```

Then the same outlet of `r1-b`, by Redfish. The server is dark and draws nothing, and its BMC answers no more:

```
$ outlet=https://127.0.0.1:8446/redfish/v1/PowerEquipment/RackPDUs/1/Outlets/1/Actions/Outlet.PowerControl
$ bmc "$outlet" --json '{"PowerState": "Off"}' -w '%{http_code}\n'
204
$ see
{"aisle":37.5,"inlet":22.1,"watts":0,"fans":0,"cords":[0,0]}
$ bmc -m 3 $R || echo "no answer"
no answer
```

**Switch both on again.** The BMC boots, and the host starts by itself, as its hardware file says of a return of power:

```
$ snmpset -v2c -c private -On 127.0.0.1:1161 .1.3.6.1.4.1.32473.1.1.3.1.6.1 i 1
$ bmc "$outlet" --json '{"PowerState": "On"}' -w '%{http_code}\n'
204
$ see
{"aisle":37.4,"inlet":22.1,"watts":2410,"fans":51,"cords":[1205,1205]}
$ act machine/power
[{"computer":"host","power":"on"}]
```

`docker compose down -v` ends it.

## What is where

| What | Where |
|---|---|
| Server 1's BMC, Redfish | `https://127.0.0.1:8443`, login `admin` and `example-password` |
| Server 2's BMC, Redfish | `https://127.0.0.1:8444`, the same login |
| PDU `r1-a`, and `r1-b`, by Redfish | `https://127.0.0.1:8445` and `:8446`, the same login |
| PDU `r1-a`, and `r1-b`, by SNMP 2c | UDP ports 1161 and 1162, community `private` writes |

If a port is taken, set `REDFISH_PORT`, `REDFISH2_PORT`, `PDU_A_PORT`, `PDU_B_PORT`, `SNMP_A_PORT` or `SNMP_B_PORT`, and
`IPMI_PORT` for the port of the first server's IPMI.

The plant is `gpu` of updraft's [example roost](https://github.com/sineferro/updraft/tree/main/examples/roost), which also has
the servers' platform. Both are in updraft's image, and a volume shares them with tyto. The files here say who may ask the PDUs,
and where. updraft asks a server over plain HTTP only at its own address, so the two containers share one.

`./test.sh` does all of this with a plant of its own beside yours, checks each answer, and deletes that plant again.

Run on 2027-01-02 with tyto v0.19.0 and updraft v0.3.0, both built from their sources, and nerdctl 2.4.5 in the place of docker.
