# A server with eight GPUs

A simulated server in the shape of an HGX H100. It boots Debian, you log in, and programs find eight GPUs in it. Then you overheat
one, take a link away and pull one out, and see it from inside and from the BMC. The GPUs can be looked at. They compute nothing.

```
cd labs/gpu
docker compose up -d --wait
./ssh 1
```

The first time `./ssh` waits for about a minute, while the machine boots and installs its programs. Then ask for the GPUs, with
`gpustat`, `nvtop`, `links` or `lspci -d 10de:`:

```
root@server-1:~# lspci -d 10de:2330
1b:00.0 3D controller: NVIDIA Corporation GH100 [H100 SXM5 80GB]
43:00.0 3D controller: NVIDIA Corporation GH100 [H100 SXM5 80GB]
...
root@server-1:~# links
GPU 0: 18 of 18 NVLinks up
GPU 1: 18 of 18 NVLinks up
...
```

**There is no `nvidia-smi`.** It is NVIDIA's own program, and its licence does not let us pass it on. The command only says so,
and what to take instead. The programs above ask the same library, NVML. The one in the machine is
[Mokka](https://github.com/NVIDIA/k8s-test-infra), NVIDIA's stand-in for it, which
[owlet](https://github.com/sineferro/owlet) feeds with the state of the simulated server. If you think of bringing a copy of
`nvidia-smi`, read its licence first: it may allow the program only with NVIDIA's own hardware. We did not run it here.

`docker compose down -v` ends the lab.

## Break a GPU

Keep `gpustat -i 1` on the screen in the server, and break things in a second terminal, in the same directory:

```
act() { ./api "operator/machine-$1" "{\"enclosures\": [\"server-1\"], \"body\": $2}"; }
bmc() { curl -sk -u admin:example-password-1 "https://172.30.0.10:10001/redfish/v1/$1" "${@:2}"; }
```

**Overheat one.** The BMC and the server both show 91 degrees:

```
act hold '{"signal": "gpu3.temp0", "value": "91"}'
bmc Chassis/1/Sensors/GPU_Temp_3 | jq .Reading
act release '{"signal": "gpu3.temp0"}'
```

**Take an NVLink down.** `links` in the server has 17 of 18 for that GPU:

```
act link '{"component": "gpu0-nvlink4", "width": 0}'
bmc Systems/1/Processors/GPU_0/Ports/NVLink_4 | jq .ActiveWidth
act link '{"component": "gpu0-nvlink4", "width": 2}'
```

**Pull one out.** `gpustat` says `GPU is lost`, and the BMC `Absent`:

```
act remove '{"component": "gpu5"}'
bmc Systems/1/Processors/GPU_5 | jq -c .Status
act reseat '{"component": "gpu5"}'
```

`./test.sh` does all of it and checks both sides.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs and the APIs of any lab. Here there are:

| What | Where |
|---|---|
| The server | `./ssh 1`, as root |
| Its BMC, by Redfish | `https://172.30.0.10:10001`, user `admin`, password `example-password-1` |
| Its BMC, by IPMI | The same address and port, over UDP. The console: `ipmitool -I lanplus -H 172.30.0.10 -p 10001 -U admin -P example-password-1 sol activate` |

## What is real about it

- **Real:** Linux, `gpustat`, `nvtop` and `lspci`, which are what you would run on any server.
- **Published by NVIDIA:** what a GPU says of itself, such as its name, memory, clocks, limits and number of links. It is from
  Mokka's example for an HGX H100.
- **Invented:** all else. That is the server, its BMC and what that shows, serial numbers, places on PCI, temperatures and power.
- **Not there:** CUDA, a GPU's work, and a driver. `lspci` goes on to list a GPU that was pulled out.

The numbers say nothing about a real GPU.

## What it needs

- What [every lab](../../README.md#run-a-lab) needs.
- The internet. The machine's disk and packages come from Debian, owlet from its release, and gpustat from PyPI.
- 3 GB of free memory, of which the machine has 2 GiB, and 4 GB of free disk.
- Time: `up` took 12 s with the images there, and the login was ready after 70 s. `./test.sh` took 69 s
  from a fresh start, and 144 s [without KVM](../../README.md#without-kvm).

## Tricks

[notes.md](notes.md) says what runs in which container, and what the lab does so that it works, and why.

## Versions and licences

Run on 2026-12-31 with the released images, parliament v0.7.0 and its tyto v0.17.0 among them, on Ubuntu 24.04 with docker
29.1.3 and compose 2.40.3, in a virtual machine with 8 processors and 26 GB. On a computer that
was busy with other work the test took 139 s.

| What | Version | Licence |
|---|---|---|
| Debian's cloud image | 13, of 2026-12-17, by its SHA-256 | Many free ones, in `/usr/share/doc` of the machine |
| owlet, and Mokka in its package | 0.3.3, by its SHA-256 | Apache-2.0 |
| gpustat, with nvidia-ml-py, blessed and psutil | 1.1.1, 13.620.70, 1.53.0 and 7.2.2 | MIT, BSD-3-Clause, MIT, BSD-3-Clause |
| nvtop | 3.2.0, from Debian. **Not pinned**: the machine takes the newest of Debian 13 | GPL-3.0 |

Nothing here needs an account or a key.
