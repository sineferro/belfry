#!/usr/bin/env bash
# Writes site.yaml and roost/. A rack in the shape of an NVL72: 18 compute trays with 4 GPUs each, 9 switch trays with 2 switches
# each, a link from every GPU to every switch, and 8 power shelves. The counts are those that NVIDIA publishes of the GB200 NVL72.
# All else is invented: names, readings, power, how the links are shared out to ports and cartridges, and what a BMC shows
set -euo pipefail
cd "$(dirname "$0")"
rm -rf roost
mkdir -p roost/machines
printf 'apiVersion: roost/v1\nkind: Roost\n' > roost/roost.yaml
R=/redfish/v1

one() { # one PATH TYPE VERSION BODY: a resource that is read
  printf -- '  - path: %s\n    style: bmc\n    allow: GET\n    build: %s\n    version: %s\n    body: {%s}\n' \
    "$R/$1" "$2" "$3" "$4"
}
many() { # many PATH TYPE NAME MEMBER...: a collection, whose members are below it
  local at=$1 type=$2 name=$3; shift 3
  printf -- '  - path: %s\n    style: bmc\n    allow: GET\n    collection:\n      type: %sCollection\n      name: %s\n' \
    "$R/$at" "$type" "$name"
  printf '      members:\n'
  printf "        - $R/$at/%s\n" "$@"
}
machine() { # machine NAME CHASSIS-TYPE WATTS RESETS LINKS: what the BMCs of all three have
  cat <<END
# Written by make.sh. Every value is invented
apiVersion: roost/v1
kind: Machine
family: dmtf
platform: $1
styles:
  bmc:
    etag: {digits: 20, quoted: true}
    contentType: application/json
    headers:
      - [Content-Type, "\${type}"]
      - [Content-Length, "\${length}"]
      - [ETag, "\${etag}"]
      - [Allow, "\${allow}"]
      - [Date, "\${date}"]
resources:
  - path: $R
    style: bmc
    allow: GET
    build: ServiceRoot
    version: v1_22_0
    body:
      Id: RootService
      Name: Root Service
      Systems: {"@odata.id": $R/Systems}
      Chassis: {"@odata.id": $R/Chassis}
      Managers: {"@odata.id": $R/Managers}
$([[ $1 != nvswitch ]] || echo "      Fabrics: {\"@odata.id\": $R/Fabrics}")
      Links: {Sessions: {"@odata.id": $R/SessionService/Sessions}}
  - path: $R/SessionService/Sessions
    style: bmc
    allow: GET, POST
    collection: {type: SessionCollection, name: Sessions}
  - path: $R/Systems/1
    style: bmc
    allow: GET
    build: ComputerSystem
    version: v1_29_0
    body:
      Name: System
      Manufacturer: Example Maker
      Model: Example $1
      SerialNumber: EXAMPLE-0001
      PowerState: "On"
$([[ $1 != tray ]] || echo "      Processors: {\"@odata.id\": $R/Systems/1/Processors}")
      Actions:
        "#ComputerSystem.Reset":
          target: $R/Systems/1/Actions/ComputerSystem.Reset
          ResetType@Redfish.AllowableValues: [$4]
END
  many Systems ComputerSystem Systems 1
  many Managers Manager Managers 1
  one Managers/1 Manager v1_25_0 'Name: Manager, ManagerType: BMC, FirmwareVersion: "1.0"'
  many Chassis Chassis Chassis 1
  one Chassis/1 Chassis v1_29_0 "Name: Chassis, ChassisType: $2, Manufacturer: Example Maker, Model: Example $1,
      SerialNumber: EXAMPLE-0001, EnvironmentMetrics: {\"@odata.id\": $R/Chassis/1/EnvironmentMetrics}"
  one Chassis/1/EnvironmentMetrics EnvironmentMetrics v1_5_0 "Name: Environment Metrics, PowerWatts: {Reading: $3}"
}
port() { # port PATH NAME COMPONENT: an NVLink port, and in STATED where its width comes from
  one "$1" Port v1_14_0 "Name: $2, PortProtocol: NVLink, Width: 2, ActiveWidth: 2"
  STATED+="  - {at: \"$R/$1#/ActiveWidth\", source: $3.link-width}"$'\n'
}
platform() { # platform NAME COMPUTER WATTS IDLE: the hardware, of COMPONENTS and LINKS, and what the BMC states of it
  local dir=roost/platforms/$1 power="$2: {}"
  mkdir -p "$dir/bundles" "$dir/controllers/bmc"
  local restore=propagate more=$',\n      host-reset: propagate, dc-cycle: propagate' regions='power, boot-progress' graph=
  [[ $2 == host ]] || { restore=power-on more='' regions=power graph='psu1, psu2'; }
  {
    printf '# Written by make.sh. Every value is invented\napiVersion: roost/v1\nkind: Hardware\nsku: example-%s\n' "$1"
    printf 'computers:\n  %s\ncomponents:\n%s  chassis: {kind: chassis}\n' "$power" "$COMPONENTS"
    [[ -z $LINKS ]] || printf 'links:\n%s' "$LINKS"
    printf 'power:\n  sources: {feed: {external: true}}\n  graph: {feed: [%s]}\n' "$graph"
    printf 'signals:\n  chassis.power: {from: "on(%s.power, %s, %s)"}\n' "$2" "$3" "$4"
    printf 'wiring:\n  bmc: {sensors: ["chassis.*"], power: %s, boot: 10s}\nstatechart:\n  %s:\n    regions: [%s]\n' \
      "$2" "$2" "$regions"
    printf '    parentEvents: {ac-loss: propagate, ac-restore: %s, standby: propagate, ac-cycle: propagate%s}\n' \
      "$restore" "$more"
    [[ $2 != host ]] || printf 'hosts:\n  host: {complete: OSRunning}\n'
  } > "$dir/hardware.yaml"
  printf 'apiVersion: roost/v1\nkind: Topology\ncontrollers:\n  bmc: {family: dmtf, exposed: [oob], levels: [L1]}\n' \
    > "$dir/topology.yaml"
  printf 'apiVersion: roost/v1\nkind: Bundle\ncontrollers: {bmc: L1}\n' > "$dir/bundles/b1.yaml"
  {
    printf 'apiVersion: roost/v1\nkind: ControllerSet\ncaptures: [{machine: %s}]\ncapabilities:\n  reset: {}\nstated:\n' "$1"
    printf '  - {at: "%s/Systems/1#/PowerState", source: %s.power}\n' "$R" "$2"
    printf '  - {at: "%s/Chassis/1/EnvironmentMetrics#/PowerWatts/Reading", source: "q:chassis.power"}\n%s' "$R" "$STATED"
  } > "$dir/controllers/bmc/L1.yaml"
}

COMPONENTS='' LINKS='' STATED=''
{
  machine tray Sled 5000 '"On", ForceOff, GracefulShutdown'
  many Systems/1/Processors Processor Processors GPU_{0..3}
  for g in {0..3}; do
    COMPONENTS+="  gpu$g: {kind: gpu}"$'\n'
    at=Systems/1/Processors/GPU_$g
    one "$at" Processor v1_20_0 "Name: GPU $g, ProcessorType: GPU, Manufacturer: Example Maker, Model: Example GPU,
      SerialNumber: EXAMPLE-GPU-000$((g + 1)), Ports: {\"@odata.id\": $R/$at/Ports},
      Oem: {Nvidia: {MNNVLinkTopology: {IBGUID: \"100000000000000$((g + 1))\"}}}"
    many "$at/Ports" Port Ports NVLink_{0..17}
    for l in {0..17}; do
      COMPONENTS+="  gpu$g-nvlink$l: {kind: port, board: gpu$g}"$'\n'
      LINKS+="  gpu$g-nvlink$l: {width: 2}"$'\n'
      port "$at/Ports/NVLink_$l" "NVLink $l" "gpu$g-nvlink$l"
    done
  done
} > roost/machines/tray.yaml
platform tray host 5000 200

COMPONENTS='' LINKS='' STATED=''
{
  machine nvswitch Sled 800 '"On", ForceOff, GracefulShutdown'
  many Fabrics Fabric Fabrics 1
  one Fabrics/1 Fabric v1_3_0 "Name: Fabric, FabricType: NVLink, Switches: {\"@odata.id\": $R/Fabrics/1/Switches}"
  many Fabrics/1/Switches Switch Switches 0 1
  for s in 0 1; do
    at=Fabrics/1/Switches/$s
    one "$at" Switch v1_9_0 "Name: Switch $s, SwitchType: NVLink, Ports: {\"@odata.id\": $R/$at/Ports}"
    many "$at/Ports" Port Ports {0..71}
    for p in {0..71}; do
      COMPONENTS+="  sw$s-p$p: {kind: port}"$'\n'
      LINKS+="  sw$s-p$p: {width: 2}"$'\n'
      port "$at/Ports/$p" "Port $p" "sw$s-p$p"
    done
  done
} > roost/machines/nvswitch.yaml
platform nvswitch host 800 60

COMPONENTS=$'  psu1: {kind: psu}\n  psu2: {kind: psu}\n' LINKS='' STATED=''
machine shelf Shelf 30000 '"On", ForceOff' > roost/machines/shelf.yaml
platform shelf output 30000 50

{
  cat <<'END'
# Written by make.sh. Every tray hangs on one busbar, which four of the eight shelves can hold up, and each of the two feeds has
# four of them. The first link of a GPU goes to the first switch of nvswitch-1, the second to the other there, and so on. The
# links of the first GPU of each tray are in cartridge-1, those of the second in cartridge-2, and so on
apiVersion: parliament/v0
kind: Site
places:
  r1: {kind: rack}
networks:
  nvl: {technology: NVLink}
kinds:
  tray:
    platform: tray
    powered: {host.power: "on"}
    load: "q:chassis.power"
    ports: {"gpu0-nvlink{0..17}": 2, "gpu1-nvlink{0..17}": 2, "gpu2-nvlink{0..17}": 2, "gpu3-nvlink{0..17}": 2}
    network:
      "gpu0-nvlink{0..17}": {of: nvl}
      "gpu1-nvlink{0..17}": {of: nvl}
      "gpu2-nvlink{0..17}": {of: nvl}
      "gpu3-nvlink{0..17}": {of: nvl}
  nvswitch:
    platform: nvswitch
    powered: {host.power: "on"}
    load: "q:chassis.power"
    ports: {"sw0-p{0..71}": 2, "sw1-p{0..71}": 2}
    network:
      "sw0-p{0..71}": {of: nvl, joins: hosts}
      "sw1-p{0..71}": {of: nvl, joins: hosts}
  shelf:
    platform: shelf
    delivers: {output.power: "on"}
    load: "q:chassis.power"
feeds:
  "feed-{1..2}": {at: r1, capacity: 150000}
buses:
  busbar: {at: r1, from: ["shelf-{1..8}"], need: 4, capacity: 150000}
enclosures:
  "shelf-{1..4}": {kind: shelf, at: "r1/{1..4}", feeds: {from: [feed-1]}}
  "shelf-{5..8}": {kind: shelf, at: "r1/{5..8}", feeds: {from: [feed-2]}}
  "tray-{1..18}": {kind: tray, at: "r1/{11..28}", feeds: {from: [busbar]}}
  "nvswitch-{1..9}": {kind: nvswitch, at: "r1/{31..39}", feeds: {from: [busbar]}}
links:
END
  for g in {0..3}; do
    for l in {0..17}; do
      printf '  - {a: "tray-{1..18}/gpu%s-nvlink%s", b: "nvswitch-%s/sw%s-p{%s..%s}", path: cartridge-%s}\n' \
        "$g" "$l" "$((l / 2 + 1))" "$((l % 2))" "$((g * 18))" "$((g * 18 + 17))" "$((g + 1))"
    done
  done
} > site.yaml
