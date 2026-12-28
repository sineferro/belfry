# A BlueField-3 whose answers NVIDIA published

`MACHINE=bluefield-3` is a card by itself, for a tool that manages DPUs: point the tool at the card's BMC. The BMC answers Redfish
as the one that NVIDIA read did. It shows the card, its Arm cores as `Systems/Bluefield`, its network ports, 19 sensors, 32 boot
options, the Secure Boot databases, and the versions of its firmware. It also takes what such a tool writes:

- the mode of the card, DPU or NIC
- resets of the Arm cores, and a power cycle
- the two rshim switches, of the BMC and of the host
- an image to install, fetched over HTTP or HTTPS
- Secure Boot, and certificates in its databases
- the BIOS settings, the boot order and the next boot, the time servers, and accounts

**What is absent:** there is no server around the card, though [an example](../../examples/server-with-dpu) puts one there.
Nothing runs in a virtual machine. There is no rshim console, no SSH and no Arm system that runs: the BMC only says that one does.
There is no IPMI, and no network traffic goes through the card.

| | |
|---|---|
| Source | [infra-controller](https://github.com/dsx-ai-factory/infra-controller), at commit `f60d90dd2919ad1d1efcaedddae1baeb2ca993dd` |
| File | `crates/bmc-mock/nvidia_dpu.tar.gz`, 684 files |
| Taken | On 21 November 2023, by the clock of that BMC |
| Copyright | 2026 NVIDIA CORPORATION & AFFILIATES |
| Licence | Apache-2.0, in [LICENSE](LICENSE). The source has no NOTICE file. The rest of belfry has [its own](../../LICENSE) |
| Registries of messages | `Base`, `ResourceEvent` and `TaskEvent` are DMTF's, the last two made with SNIA, under BSD-3-Clause, in [LICENSE-DMTF](LICENSE-DMTF). `OpenBMC` is OpenBMC's, under Apache-2.0 |

`make.sh` here makes `roost/machines/bluefield-3.yaml` again. It needs roost v0.6.0 or later, `python3`, `openssl` and `curl`. It
downloads the file and checks it, replays it as a BMC, captures that with roost, sanitizes the capture, and writes the machine.

## Try it

At the top of this repository, with docker, `curl` 7.82 or later and `jq`:

```
export MACHINE=bluefield-3
docker compose up -d --wait
R=https://127.0.0.1:8443/redfish/v1
S=$R/Systems/Bluefield
bmc() { curl -sk -u admin:example-password "$@"; }
act() { docker compose exec -T machine act "$@"; }
reset() { bmc $S/Actions/ComputerSystem.Reset --json "{\"ResetType\": \"$1\"}"; act clock/advance '{"by": "1m"}' > /dev/null; }
```

`bmc` asks the BMC, as a tool does. `act` is you, at the machine: here it only moves the clock, so that you need not wait.

### Change the mode

Set it, restart the Arm cores twice, then cycle the power, each once the one before has ended:

```
$ bmc $S/Oem/Nvidia/Actions/Mode.Set --json '{"Mode": "NicMode"}'
$ reset ForceRestart
$ reset ForceRestart
$ bmc $S/Oem/Nvidia | jq -c .Mode
"DpuMode"
$ reset PowerCycle
$ bmc $S/Oem/Nvidia | jq -c .Mode
"NicMode"
$ bmc $S | jq -c '[.PowerState, .BootProgress.LastState]'
["On","None"]
```

In NIC mode the Arm cores have power and boot nothing. The same with `DpuMode` goes back.

### Install an image

An image is known by its digest, and [images.yaml](../../roost/platforms/bluefield-3/images.yaml) names three that we made up.
Each is one line of text, such as `example bundle 1`. A `bf.cfg` may follow it, and has no effect. Any web server that the BMC can
reach will do, such as this one, which shares the network of the machine's container. The `PATCH` gives the BMC the rshim, over
which an image goes to a real card:

```
$ docker run -d --name belfry-images --network container:belfry-machine-1 busybox:1.37.0 \
    sh -c 'echo example bundle 1 > /tmp/bundle.bfb; exec httpd -f -p 127.0.0.1:8000 -h /tmp'
$ image='{"TransferProtocol": "HTTP", "ImageURI": "127.0.0.1:8000/bundle.bfb",
    "Targets": ["redfish/v1/UpdateService/FirmwareInventory/DPU_OS"]}'
$ bmc -X PATCH $R/Managers/Bluefield_BMC/Oem/Nvidia --json '{"BmcRShim": {"BmcRShimEnabled": true}}'
$ bmc $R/UpdateService/Actions/UpdateService.SimpleUpdate --json "$image" | jq -c .TaskState
"Running"
$ bmc $R/TaskService/Tasks/1 | jq -c .TaskState
"Completed"
$ bmc $S | jq -c .BootProgress.LastState
"OEM"
```

The task ends once the image has arrived, and the install goes on for 5 minutes. The firmware of the NIC waits for a power cycle:

```
$ act clock/advance '{"by": "6m"}' > /dev/null
$ bmc $R/UpdateService/FirmwareInventory/DPU_OS | jq -c .Version
"example OS 1"
$ reset PowerCycle
$ bmc $R/UpdateService/FirmwareInventory/DPU_NIC | jq -c .Version
"99.99.0001"
```

`docker rm -f belfry-images` ends the web server. Do that before `docker compose down`.

The [scenarios](../../roost/scenarios) whose names begin with `dpu-` do all this, and Secure Boot and the settings too.

## What we changed

- **Serial numbers, MAC addresses, UUIDs, GUIDs, and names of hosts and users** are made up, and so are all IP addresses but the
  empty ones. The SKU of the BMC's root of trust is hidden too. The card's part number stayed. The BMC
  shows it for its own board and for the Arm system as well.
- **Entries of the logs are left out**, as the sanitizer always does.
- **The JSON and XML schemas are left out.** They describe the data, not the machine. The lists of them are there, and their
  links answer 404.

## What is ours and not NVIDIA's

The published file holds only what the BMC answered to reads. We have not seen the hardware, and none of this says how a real card
behaves. Where NVIDIA's [manual of the BMC](https://docs.nvidia.com/networking/display/bluefieldbmcv2601), v26.01, says what a
write does, the card follows it. That is a later release than the one that was read.

- **Three things in the answers:** HTTP and HTTPS beside SCP as protocols of an update, the switch of the host's rshim with its
  action, and the empty list of the event log's entries. The mode, which was read as empty, starts as `DpuMode`.
- **The statuses of the error pages**, which we took from their messages, and the headers of all answers.
- **Logins, accounts and sessions**, which are tyto's. The accounts that NVIDIA's BMC had cannot log in.
- **All times:** a restart takes 2 seconds, and an install 5 minutes.
- **What NIC mode shows**, and what is left of a system when its install is cut.
- **What the card draws:** 75 W, and 20 W while the Arm cores have no power.
- **What a server in whose slot the card is does to it:** NVIDIA's manual, in v25.01, permits a hard reset only while all servers
  hold the card in reset (PERST). So `PowerCycle` does nothing while the choice `perst` of `host-slot` is `released`, and
  `SOC.ForceReset` goes through. A card by itself counts as held. **The answer differs from the manual's:** there the BMC answers
  that all is well, cancels the power cycle, and writes that to its event log. Here it answers 500 and writes nothing.
- **What is not checked:** nothing unpacks an image, no certificate of a web server is judged, and Secure Boot checks no
  signature.
- **What moves:** the power, the boot progress, the mode, the switches, Secure Boot, the event log of restarts, and the versions
  of what an image installs. All other values stay as they were read. The sensors do too, unless you hold one with `act`.
- **An image is taken without the rshim too.** By the manual the BMC refuses an image for the card, with 404, while it does not
  have the rshim or the host has it. Here it does not look, as roost can ask that of all updates or of none, and one of the BMC's
  own firmware does not need the rshim.
- **The BMC's own firmware** is taken at the `HttpPushUri`: `example BMC 1` is an image of it, in use after the BMC's next start.
  A `SimpleUpdate` that names it as the target is refused.
- **What is refused though a card takes it:** SCP, and a reset of the BMC to its defaults.

Run on 2026-12-25 with tyto v0.9.0 and v0.10.0. The install of an image was run again on 2026-12-26 with tyto v0.12.0, by nerdctl
in the place of docker. NVIDIA has no part in belfry.
