# Tinkerbell

[Tinkerbell](https://github.com/tinkerbell/tinkerbell) installs Debian 13 on two machines of a rack. It switches them
on by their BMCs, boots its installer over the network, writes the disks, and gives each machine its name and your
key. The machines have two simulated GPUs each, which you see from inside and can break from outside.

```
cd labs/tinkerbell
docker compose up -d --wait
./test.sh
./faults.sh               # if you like: what happens when hardware fails
docker compose down -v
```

After the test `./ssh 1` logs in to the first machine, and Tinkerbell has [web pages](#look-around).

## Break a GPU

[owlet](https://github.com/sineferro/owlet) runs in the installed system. It reads the state of the hardware from the
simulator, and has programs see it by NVML, the library by which they ask for GPUs. `gpus` is a small program of this
lab that does so. After the test, `./api` asks parliament, which has the hardware:

```
act() { ./api "operator/machine-$1" "{\"enclosures\": [\"r1-tray-01\"], \"body\": $2}"; }
act hold '{"signal": "gpu0.temp0", "value": "91"}'
act remove '{"component": "gpu1"}'
./ssh 1 gpus
```

```
{"gpu": 0, "serial": "DA-CRD-5088", "celsius": 91, "slowed": true, "nvlinks": ["up", "up"]}
{"gpu": 1, "serial": "JE-IZA-2708", "celsius": "ERROR_GPU_IS_LOST", "slowed": "ERROR_GPU_IS_LOST", "nvlinks": "ERROR_GPU_IS_LOST"}
```

A change may take a second or two to show.

| Break it | Mend it |
|---|---|
| `act hold '{"signal": "gpu0.temp0", "value": "91"}'`: 91 degrees, at which it slows down | `act release '{"signal": "gpu0.temp0"}'` |
| `act link '{"component": "gpu1-nvlink1", "width": 0}'`: an NVLink is down | The same with `"width": 4` |
| `act remove '{"component": "gpu1"}'`: the GPU is gone | `act reseat '{"component": "gpu1"}'` |

`test.sh` does these three. What is not as you may expect:

- **The unique ID (UUID) of a GPU is another in each program.** tyto does not tell one yet, so one is made up for each
  program that starts. Know a GPU by its serial number, which is the one that its BMC shows.
- **`nvidia-smi` is not part of this lab**, and it was not tried. No file of NVIDIA's is fetched. The library is
  [Mokka](https://github.com/NVIDIA/k8s-test-infra), which stands in for NVIDIA's, built from its source for owlet.
- The GPUs compute nothing, and there is no driver for them.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab.

| What | Where |
|---|---|
| Tinkerbell's pages | <http://10.79.0.3:7080>. It asks for the URL of Kubernetes, which is `https://10.79.0.2:6443`, and for a token. Tick `Skip TLS verification` |
| A token | `docker compose exec k3s kubectl -n tinkerbell create token tinkerbell-service-account` |
| Kubernetes | `docker compose exec k3s kubectl -n tinkerbell get hardware,workflows,jobs.bmc,tasks.bmc` |
| The machines | `./ssh 1` and `./ssh 2`, as root, after `./test.sh` |
| Their BMCs | `https://172.30.0.10:10001` for `r1-tray-01`, and `:10002` for `r1-tray-02`, user `admin`, password `example-password-1` |

## When hardware fails

`faults.sh` does each of these while the disk of the first machine is written:

| What fails | What Tinkerbell did |
|---|---|
| The rack loses its power, and gets it back | It did not notice. The switch started again by itself. The machine stayed off, and the workflow went on saying `RUNNING`. Once a `Job` of Tinkerbell's had booted the machine from the network, it wrote the disk from the beginning and finished, 63 s after that |
| The cable of the machine is out for 30 s | In 12 of 16 rounds it waited, went on by itself once the cable was back, and finished about 40 s after that. In the other four the machine reset its connection to the image's server when the cable was back. The action failed 15 s later, and nothing tried again. `faults.sh` then begins the workflow again. When the cable went out earlier, while the machine still fetched the action from the internet, the workflow failed in two of two tries, and has to be begun again |

## What it needs

- What [every lab](../../README.md#run-a-lab) needs.
- The internet. Tinkerbell, its installer, its actions, owlet and Debian come from their own projects each time.
- 10 GB of free memory, of which the machines have 4 GiB each, and 10 GB of free disk.
- Time: on a fast line `up` took 39 s, `test` 1.6 minutes, `faults.sh` 4.7 minutes and `down` 3 s.

## Tricks

[notes.md](notes.md) says what runs in which container, and where the lab does not use Tinkerbell as it comes, and why.

## In a cluster of your own

With a cluster you can have parliament write its half for that too. [notes.md](notes.md#in-a-cluster-of-your-own) says how.

## Versions and licences

Run on 2026-12-31 with the released images and packages, parliament v0.7.0 and its tyto v0.17.0 among them, on Ubuntu 24.04 with
docker 29.1.3 and compose 2.40.3, in a virtual machine with 8 processors and 26 GB. `faults.sh` was run too, and did what the
table says. Seven of the 16 rounds with the cable were with parliament v0.6.1 and its tyto.

| What | Version | Licence |
|---|---|---|
| Tinkerbell, its agent and its chart | 0.26.0 | Apache-2.0 |
| CaptainOS, its installer | 0.1.0 | Apache-2.0, and those of the Debian packages in it |
| Its actions `image2disk` and `writefile` | Of 2026-07-29. They have no version, so they are named by digest | Apache-2.0 |
| owlet and its Mokka | 0.3.3, by the SHA-256 of its packages | Apache-2.0 |
| k3s | 1.37.4+k3s1 | Apache-2.0 |
| kube-vip | 1.0.0 | Apache-2.0 |
| relay-init, which brings the DHCP to Tinkerbell | 0.1.0 | Apache-2.0 |
| nginx | 1.29.5 | BSD-2-Clause |
| Debian's cloud image | 13, of 2026-12-17 | Many free ones, in `/usr/share/doc` of the machine |

The images that k3s brings for itself come by their versions, and all others by their digests.
