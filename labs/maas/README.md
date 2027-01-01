# MAAS

[MAAS](https://github.com/canonical/maas), by Canonical, installs Ubuntu 24.04 on two machines of a rack. It gives out
their addresses, finds the machines when they start from the network, switches them by their BMCs, writes the disks, and
takes a machine back.

```
cd labs/maas
docker compose up -d --wait
./test.sh
./faults.sh               # if you like: what happens when hardware fails
docker compose down -v
```

MAAS has [web pages](#look-around), which show what it does while the test runs. After it `./ssh 1` logs in to the first machine.

## What the test does

| Step | What happens | Time |
|---|---|---|
| Fetch | MAAS fetches its installer and Ubuntu, which it began when it started | 12 s |
| Addresses | By its API it gets a range of addresses for the machines' network, and gives them out by DHCP | 17 s |
| Enlist | The machines start from the network. MAAS does not know them, and adds them. The test gives each its name, and the address and login of its BMC, by Redfish | 2.7 minutes |
| Commission | MAAS switches both on and looks at what is in them | 2.5 minutes |
| Install | It installs Ubuntu 24.04 on both. The test logs in to both by ssh | 4.7 minutes |
| Take back | It wipes the disk of `r1-tray-02`, switches it off, and has it free again | 1.5 minutes |

The times are the middle ones of three runs on 2026-12-26. Run the test once for each start of the lab.

## When hardware fails

`faults.sh` does these:

| What fails | What MAAS did |
|---|---|
| The rack loses its power while MAAS installs `r1-tray-02`, and gets it back | It did not notice. The machine stayed off, and MAAS went on saying `Installing OS`, also after it had asked the BMC and been told `off`. The switch started again by itself. MAAS was told to release the machine and to install it again, and that took 3.7 minutes. `r1-tray-01` kept its system, and MAAS switched it on |
| The Redfish of a BMC hangs | MAAS was asked for the power of the machine. After 66 s it answered with a `TimeoutError`, and went on showing the last state that it knew. When the BMC was back, it answered at once |

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab.

| What | Where |
|---|---|
| MAAS's pages | <http://172.30.0.2:5240/MAAS>, user `lab`, password `example-password-1` |
| MAAS's API | `docker compose exec maas maas lab machines read` |
| The machines | `./ssh 1`, as root, after `./test.sh`. The test takes the second one back |
| Their BMCs | `https://172.30.0.10:10001` for `r1-tray-01`, and `:10002` for `r1-tray-02`, user `admin`, password `example-password-1` |

## What it needs

- What [every lab](../../README.md#run-a-lab) needs, and docker 28 or later.
- The internet. MAAS, Ubuntu and what the installer adds come from their own projects each time.
- 14 GB of free memory, of which the machines have 4 GiB each, and 20 GB of free disk. In our runs up to 12.7 and 16 GB were used.
- Time: on a fast line `up` took 3 minutes, `test` 12 minutes, `faults.sh` 7.5 minutes and `down` 12 s. Of `up`, most
  is the image of MAAS, which docker builds. It may take up to 2 minutes
  more, and [notes.md](notes.md#tricks) says why.

## Tricks

[notes.md](notes.md) says what runs in which container, where the lab does not use MAAS as it comes, and why, and how to
switch the machines by IPMI.

## Versions and licences

Run on 2026-12-31 with the released images, parliament v0.7.0 and its tyto v0.17.0 among them, on Ubuntu 24.04 with docker
29.1.3 and compose 2.40.3, in a virtual machine with 8 processors and 26 GB: the test took
11.6 minutes, and `faults.sh` 7.9. On a computer that was very busy with other work they took 35 and 16.
[The times above](#what-the-test-does) are of three runs with parliament v0.1.0, which took 706 to 729 s, with 10 processors
and 24 GB. With 4 processors and 16 GB the test took 823 and 892 s, and up to 12.7 GB of memory were in use.

| What | Version | Licence |
|---|---|---|
| MAAS, from its project's archive [`ppa:maas/3.8`](https://launchpad.net/~maas/+archive/ubuntu/3.8) | 3.8.1, of 2026-12-20 | AGPL-3.0 |
| Ubuntu in the container | 26.04, by digest, with the packages of 2026-12-20 | Many free ones, in `/usr/share/doc` of the container |
| PostgreSQL | 16, by digest | PostgreSQL |
| MAAS's installer and Ubuntu for the machines, from images.maas.io | 24.04. **Not pinned**: MAAS takes the newest | Many free ones, in `/usr/share/doc` of the machine |

- **AGPL-3.0**: the lab uses MAAS as it is. If you change MAAS and let others use it over a network, you have to offer
  them your source.
- **Keep the image that the lab builds to yourself.** It is Ubuntu with more in it. Canonical's
  [policy](https://ubuntu.com/legal/intellectual-property-policy) allows to pass on Ubuntu unchanged. A changed one
  needs its approval if it is to bear the name.

Nothing here needs an account or a key.
