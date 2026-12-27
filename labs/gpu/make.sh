#!/usr/bin/env bash
# Writes roost/: a server in the shape of an HGX H100, with 8 GPUs of 18 NVLinks each. The counts are those that NVIDIA publishes.
# All else is invented: names, numbers, readings, places on PCI, and what the BMC shows. It needs roost v0.8.0 or later
set -euo pipefail
cd "$(dirname "$0")"
rm -rf roost
P=roost/platforms/gpus
mkdir -p roost/machines $P/bundles $P/controllers/bmc
printf 'apiVersion: roost/v1\nkind: Roost\n' > roost/roost.yaml
R=/redfish/v1 S=/redfish/v1/Systems/1 C=/redfish/v1/Chassis/1
HEAD='# Written by make.sh. Every value is invented'
GPUS=({0..7}) LINKS=({0..17})

one() { # one PATH TYPE VERSION BODY: a resource that is read
  printf -- '  - path: %s\n    style: bmc\n    allow: GET\n    build: %s\n    version: %s\n    body: {%s}\n' "$1" "$2" "$3" "$4"
}
many() { # many PATH TYPE NAME MEMBER...: a collection, whose members are below it
  local at=$1 type=$2 name=$3; shift 3
  printf -- '  - path: %s\n    style: bmc\n    allow: GET\n    collection:\n      type: %sCollection\n      name: %s\n' \
    "$at" "$type" "$name"
  printf '      members:\n'
  printf "        - $at/%s\n" "$@"
}

{
  cat <<END
$HEAD
apiVersion: roost/v1
kind: Machine
family: dmtf
platform: gpus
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
      Links: {Sessions: {"@odata.id": $R/SessionService/Sessions}}
  - path: $R/SessionService/Sessions
    style: bmc
    allow: GET, POST
    collection: {type: SessionCollection, name: Sessions}
  - path: $S
    style: bmc
    allow: GET, PATCH
    build: ComputerSystem
    version: v1_29_0
    body:
      Name: System
      Manufacturer: Example Maker
      Model: Example Server with 8 GPUs
      SerialNumber: EX-SYS-0001
      UUID: 00000000-0000-4000-8000-000000000004
      BiosVersion: "1.0"
      PowerState: "Off"
      BootProgress: {LastState: None}
      Links:
        ManagedBy: [{"@odata.id": $R/Managers/1}]
        Chassis: [{"@odata.id": $C}]
      Processors: {"@odata.id": $S/Processors}
      Storage: {"@odata.id": $S/Storage}
      EthernetInterfaces: {"@odata.id": $S/EthernetInterfaces}
      Boot:
        BootSourceOverrideEnabled: Disabled
        BootSourceOverrideMode: UEFI
        BootSourceOverrideTarget: None
        BootSourceOverrideTarget@Redfish.AllowableValues: [None, Pxe, UefiHttp, Hdd, BiosSetup, UefiBootNext]
        BootNext: null
        BootOptions: {"@odata.id": $S/BootOptions}
        BootOrder: [Boot0001, Boot0002]
      Actions:
        "#ComputerSystem.Reset":
          target: $S/Actions/ComputerSystem.Reset
          ResetType@Redfish.AllowableValues: ["On", ForceOff, ForceRestart, GracefulShutdown, GracefulRestart, PowerCycle]
END
  many $R/Systems ComputerSystem Systems 1
  many $S/BootOptions BootOption "Boot Options" Boot0001 Boot0002
  one $S/BootOptions/Boot0001 BootOption v1_0_5 "Name: Boot Option, BootOptionReference: Boot0001, DisplayName: Disk,
      UefiDevicePath: \"PciRoot(0x1)/Pci(0x2,0x0)/NVMe(0x1,00-00-00-00-00-00-00-01)\""
  one $S/BootOptions/Boot0002 BootOption v1_0_5 "Name: Boot Option, BootOptionReference: Boot0002, DisplayName: Network,
      UefiDevicePath: \"PciRoot(0x0)/Pci(0x1C,0x0)/MAC(020000000401,0x1)/IPv4(0.0.0.0)\""
  many $S/EthernetInterfaces EthernetInterface Interfaces 1
  one $S/EthernetInterfaces/1 EthernetInterface v1_12_4 'Name: Interface, MACAddress: "02:00:00:00:04:01", LinkStatus: LinkUp'
  many $S/Storage Storage Storage 1
  one $S/Storage/1 Storage v1_18_0 "Name: Storage, Drives: [{\"@odata.id\": $S/Storage/1/Drives/1}]"
  one $S/Storage/1/Drives/1 Drive v1_20_0 'Name: Drive 1, SerialNumber: EX-DISK-0001, Status: {State: Enabled}'
  many $R/Managers Manager Managers 1
  one $R/Managers/1 Manager v1_25_0 'Name: Manager, ManagerType: BMC, FirmwareVersion: "1.0"'
  many $R/Chassis Chassis Chassis 1
  one $C Chassis v1_29_0 "Name: Chassis, ChassisType: RackMount, Manufacturer: Example Maker, Model: Example Server with 8 GPUs,
      SerialNumber: EX-CHS-0001, Sensors: {\"@odata.id\": $C/Sensors}"
  many $C/Sensors Sensor Sensors "${GPUS[@]/#/GPU_Temp_}" "${GPUS[@]/#/GPU_Power_}"
  many $S/Processors Processor Processors "${GPUS[@]/#/GPU_}"
  for g in "${GPUS[@]}"; do
    one "$C/Sensors/GPU_Temp_$g" Sensor v1_11_0 \
      "Name: GPU $g Temperature, ReadingType: Temperature, ReadingUnits: Cel, Reading: 34"
    one "$C/Sensors/GPU_Power_$g" Sensor v1_11_0 "Name: GPU $g Power, ReadingType: Power, ReadingUnits: W, Reading: 95"
    at=$S/Processors/GPU_$g
    one "$at" Processor v1_20_0 "Name: GPU $g, ProcessorType: GPU, Manufacturer: Example Maker, Model: Example GPU,
      SerialNumber: EX-GPU-000$g, UUID: 00000000-0000-4000-8000-0000000001$g$g, Status: {State: Enabled, Health: OK},
      Ports: {\"@odata.id\": $at/Ports}"
    many "$at/Ports" Port Ports "${LINKS[@]/#/NVLink_}"
    for l in "${LINKS[@]}"; do
      one "$at/Ports/NVLink_$l" Port v1_14_0 "Name: NVLink $l, PortProtocol: NVLink, Width: 2, ActiveWidth: 2"
    done
  done
} > roost/machines/gpus.yaml

{
  printf '%s\napiVersion: roost/v1\nkind: Hardware\nsku: example-gpus\ncomputers:\n  host: {}\ncomponents:\n' "$HEAD"
  printf '  bios: {kind: bios, firmware: [fw]}\n  bmc: {kind: bmc, firmware: [image]}\n  chassis: {kind: chassis}\n'
  for g in "${GPUS[@]}"; do
    printf '  gpu%s: {kind: gpu}\n' "$g"
    for l in "${LINKS[@]}"; do printf '  gpu%s-nvlink%s: {kind: nvlink, board: gpu%s}\n' "$g" "$l" "$g"; done
  done
  echo 'links:'
  for g in "${GPUS[@]}"; do for l in "${LINKS[@]}"; do printf '  gpu%s-nvlink%s: {width: 2}\n' "$g" "$l"; done; done
  printf 'power:\n  sources: {feed: {external: true}}\n  graph: {feed: []}\n'
  echo '# temp0 is in degrees and power0 in watts, of a GPU that does nothing. noise(A, B) moves around A by up to B'
  echo 'signals:'
  for g in "${GPUS[@]}"; do
    printf '  gpu%s.temp0: {from: "noise(%s, 1)"}\n' "$g" "$((32 + g * 5 % 8))"
    printf '  gpu%s.power0: {from: "on(gpu%s.power, noise(%s, 2), 0)"}\n' "$g" "$g" "$((90 + g * 3 % 8))"
    printf '  gpu%s.module: {from: "%s"}\n' "$g" "$((g + 1))"
  done
  cat <<'END'
wiring:
  bmc: {power: host, flash: [bios, bmc], sensors: ["gpu*.*"]}
firmwareRules:
  bios.fw: {realisedBy: host-reset}
  bmc.image: {realisedBy: controller-reset}
statechart:
  host:
    regions: [power, boot-progress]
    parentEvents: {ac-loss: propagate, ac-restore: propagate, standby: propagate, host-reset: propagate,
      dc-cycle: propagate, ac-cycle: propagate}
END
  for g in "${GPUS[@]}"; do
    printf '  gpu%s: {parent: host, regions: [power], parentEvents: {ac-loss: propagate, ac-restore: propagate,\n' "$g"
    printf '    standby: propagate, power-on: propagate, power-off: propagate, dc-cycle: propagate, ac-cycle: propagate}}\n'
  done
  cat <<'END'
hosts:
  host:
    post:
      - {state: PrimaryProcessorInitializationStarted, for: 1s}
      - {state: OSBootStarted, for: 1s}
    complete: OSRunning
    noBoot: SetupEntered
    shutdownTime: 2s
    powerTime: 1s
END
} > $P/hardware.yaml

printf '%s\napiVersion: roost/v1\nkind: Topology\ncontrollers:\n  bmc: {family: dmtf, exposed: [oob], levels: [L1]}\n' "$HEAD" \
  > $P/topology.yaml
printf '%s\napiVersion: roost/v1\nkind: Bundle\ncontrollers: {bmc: L1}\ncomponents: {bios.fw: "1.0", bmc.image: "1.0"}\n' \
  "$HEAD" > $P/bundles/b1.yaml
{
  cat <<END
$HEAD
apiVersion: roost/v1
kind: ControllerSet
captures: [{machine: gpus}]
capabilities:
  reset: {acts: {"On": on, ForceOff: off, ForceRestart: host-reset, GracefulShutdown: shutdown, GracefulRestart: restart,
    PowerCycle: dc-cycle}}
  boot-override: {modes: [UEFI], enablements: [Disabled, Once, Continuous]}
  boot-order: {}
  network-links: {}
ipmi:
  sol: {}
stated:
  - {at: "$S#/PowerState", source: host.power}
  - {at: "$S#/BiosVersion", source: bios.fw.active}
  - {at: "$R/Managers/1#/FirmwareVersion", source: bmc.image.active}
END
  for g in "${GPUS[@]}"; do
    at=$S/Processors/GPU_$g
    cat <<END
  - {at: "$C/Sensors/GPU_Temp_$g#/Reading", source: "q:gpu$g.temp0"}
  - {at: "$C/Sensors/GPU_Power_$g#/Reading", source: "q:gpu$g.power0"}
  - {at: "$at#/SerialNumber", source: "q:gpu$g.serial"}
  - {at: "$at#/UUID", source: "q:gpu$g.uuid"}
  - {at: "$at#/Status/State", source: "c:gpu$g"}
  - {at: "$at#/Status/Health", source: gpu$g.health}
END
    for l in "${LINKS[@]}"; do
      printf '  - {at: "%s/Ports/NVLink_%s#/ActiveWidth", source: gpu%s-nvlink%s.link-width}\n' "$at" "$l" "$g" "$l"
    done
  done
} > $P/controllers/bmc/L1.yaml

# On PCI each GPU is behind a port of a root bus of its own, and the four switches of the NVLink are behind one root bus
listing=$(mktemp)
trap 'rm -f "$listing"' EXIT
function_() { # function_ ADDRESS ROOT ID CLASS [BUS]: one that is there, and for a bridge the bus on its far side
  printf '%s vendor=0x%s device=0x%s class=0x%s root=pci%s%s\n' \
    "$1" "${3%:*}" "${3#*:}" "$4" "$2" "${5:+ secondary_bus_number=$((16#$5))}"
}
{
  for n in {0..3}; do
    function_ "0000:04:0$n.0" 0000:04 1b36:000c 060400 "0$((n + 5))"
    function_ "0000:0$((n + 5)):00.0" 0000:04 10de:22a3 068000
  done
  parts='' g=0
  for bus in 1b 43 52 61 9d c3 d1 df; do
    printf -v root '0000:%02x' "$((16#$bus - 1))"
    function_ "$root:00.0" "$root" 1b36:000c 060400 "$bus"
    function_ "0000:$bus:00.0" "$root" 10de:2330 030200
    parts+=",0000:$bus:00.0=gpu$((g++))"
  done
} > "$listing"
roost pci "$listing" --roost roost --platform gpus --computer host --name L1 --from "an invented server" --parts "${parts#,}"
chmod -R a+rX roost # for the user of the container
