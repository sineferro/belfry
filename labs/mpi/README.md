# MPI over simulated InfiniBand

An MPI job runs between two machines, each with a simulated InfiniBand card, and adds up numbers without a pause
(allreduce). Then cables come out under it, and you see what the job does. Nothing of the simulation is installed in the
machines: the driver is the Linux kernel's own, and Open MPI, UCX and the tools of InfiniBand are Debian's.

```
cd labs/mpi
docker compose up -d --wait
./ssh 1 job
```

The first time `./ssh` waits for about two minutes, while the machines boot and install Open MPI. Then the job prints a line each
half second. Now [pull a cable](#pull-a-cable). `./test.sh` does it all by itself and checks it, and `docker compose down -v` ends
the lab.

## The network

```
  server-1 --- leaf-1 --- spine-1 --- leaf-2 --- server-2
                     \               /
                      --- spine-2 ---
```

[OpenSM](https://github.com/linux-rdma/opensm), a real subnet manager, gives each card its address and sets the ways of
the switches. Two ways lead from one server to the other, and the packets of a connection go by one of them.

## What the test does

| Step | What happens | What we saw |
|---|---|---|
| Ports | Both cards are `Active`, with the GUIDs that the fabric knows them by | |
| Job | Two ranks add up 4096 numbers, over and over. Each sum is checked. UCX says that it took `rc_mlx5`, the card's own transport | Right sums |
| A cable between two switches | The test asks the switches which spine the job goes by, and pulls the cable from `leaf-1` to that one | One allreduce took 2.15 s. Then the job went on with the cable still out, and the switches named the other spine |
| The cable of `server-1` | It comes out for good | The job ended by itself with `Transport retry count exceeded` and exit code 134. No process of it was left on either machine |
| Again | The cable is back in | A new job runs |

The test looks at how the job reacts, and at no rate. **The rates depend on the processor of your computer and what else
it does, and say nothing about real networks.** On ours they were from 1 to 1340 allreduces a second.

## Pull a cable

While the job runs, take the card's cable out for three seconds in another terminal, in the same directory. That is less than the
card's patience:

```
cable() { ./api facts/path "{\"path\": \"$1\", \"out\": $2}"; }
cable server-1-cable true; sleep 3; cable server-1-cable false
```

One allreduce took 4.3 s, and then the job went on as before. UCX tells of the port in between. If you leave the cable
out, the job ends after some 17 s. `./ssh 1 touch /tmp/stop` ends it in good order.

The other cables are `server-2-cable`, `manager-cable`, and `leaf-1-spine-1` to `leaf-2-spine-2`. In the machine
`ibstat` shows the card, `ibnetdiscover -p` all cables, and `ibtracert 6 7` the way from LID 6 to LID 7, which are the
`Base lid` of the two cards.

**A larger job** is `job /root/beat 16384 /tmp/stop`, with 128 KiB in each allreduce. With 256 KiB packets were lost on
our computer, and each loss cost 2 s: all packets go through one socket of UDP, for which Linux has little room by
default. If you want more, set `net.core.rmem_max` of your computer to 4194304 before you start the lab.
With that, 4 MiB ran without a loss.

**Another program** goes the same way: `job PROGRAM ARGUMENT...`, if it is at the same place in both machines. For
example the allreduce of the [OSU Micro-Benchmarks](https://mvapich.cse.ohio-state.edu/benchmarks/), under a BSD
licence, which this lab does not fetch by itself. In the first machine:

```
apt-get install -y g++ make
curl -sSfLO https://mvapich.cse.ohio-state.edu/download/mvapich/osu-micro-benchmarks-7.5.tar.gz
echo "1cf84ac5419456202757a757c5f9a4f5c6ecd05c65783c7976421cfd6020b3b3  osu-micro-benchmarks-7.5.tar.gz" | sha256sum -c
tar xzf osu-micro-benchmarks-7.5.tar.gz
(cd osu-micro-benchmarks-7.5 && ./configure CC=mpicc CXX=mpicxx && make)
cp osu-micro-benchmarks-7.5/c/mpi/collective/blocking/osu_allreduce .
scp osu_allreduce "$(tail -n 1 hosts)":
job /root/osu_allreduce -m 8:65536
```

## Give the cables a speed

By themselves the cables are as fast as your computer. With limits you can see what a slower way costs a job. In
`networks.yaml`, put this below `listen`:

```
        limits: [30MB/s, leaf-1/p3=10MB/s]
```

Every cable then carries 30 MB a second, and the one from `leaf-1` to `spine-2` only 10. End the lab, run `common/generate.sh mpi`
at the top of the repository, start the lab again, and give the job more to send, until you end it as above:

```
./ssh 1 job /root/beat 16384 /tmp/stop
```

Pull `leaf-1-spine-1` or `leaf-1-spine-2` before the job, to choose its way:

| Way of the job | Allreduces a second |
|---|---|
| `spine-1` | 162 |
| `spine-2`, with `leaf-1-spine-1` out | 66 |
| `spine-1`, with `leaf-1-spine-2` out | 157 |

**Whether your computer kept to the limits** is what `./api networks/period '{"network": "ib"}'` says. Ask once when the job
runs, and again some seconds later. The second answer is of the time between. With the `verdict` `kept` you can compare two
runs, and `cables` has how full each one was. All of these were `kept`. It takes processors: on 2026-12-29, with 8, two of three
runs were `kept`, and the third missed it by little. With 6 those at 30 MB/s were `not-kept`, and `because` said for which
processor programs had waited. The rates were nearly the same each time. On 2026-12-30, with 6 on a computer that was very busy
with other work, all seven runs were `not-kept`, and their rates told nothing. Only the ratio of two runs says something, and
nothing of it is about real hardware. `git checkout -- labs/mpi` takes the limits, and every other change of yours in this lab,
away again.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs, the consoles and the APIs of any lab.

| What | Where |
|---|---|
| The servers | `./ssh 1` and `./ssh 2`, as root |
| Their BMCs | `https://172.30.0.10:10004` for `server-1`, and `:10005` for `server-2`, user `admin`, password `example-password-1` |
| The InfiniBand network | `./ssh 1 ibnetdiscover -p` |

## What it needs

- What [every lab](../../README.md#run-a-lab) needs.
- The images of cuckoo and of flightpath. From flightpath's come ibsim and OpenSM alone. The program flightpath is in
  parliament's image too.
- The internet. The machines' disk and packages come from Debian.
- 5 GB of free memory, of which the machines have 2 GiB each, and 8 GB of free disk.
- Time: from `up` to the running job it took 2 minutes with KVM, and 4.5 minutes [without](../../README.md#without-kvm). `up` took
  10 s once the lab's image was built, and 2.5 minutes with the build on a busy computer. `test` took 2.2 and
  3.7 minutes, most of it the first boot of the machines, which fetch their packages.

## Tricks

[notes.md](notes.md) says what runs in which container, and what the lab does so that it works, and why.

## Versions and licences

Run on 2026-12-31 with the released images, parliament v0.7.0 and its tyto v0.17.0 among them, on Ubuntu 24.04 with docker
29.1.3 and compose 2.40.3, in a virtual machine with 8 processors and 26 GB: the test
took 2.7 minutes. By hand we ran what is under [Pull a cable](#pull-a-cable) and [Give the cables a
speed](#give-the-cables-a-speed) on 2026-12-30, with parliament v0.6.2, the last on a busy computer, which did not keep to the
limits. The rates there are of parliament v0.6.0. With v0.2.1 we ran the test with 4 processors and 16 GB, and the job
without KVM.

| What | Version | Licence |
|---|---|---|
| Debian's cloud image | 13, of 2026-12-17, by its SHA-256 | Many free ones, in `/usr/share/doc` of the machine |
| Open MPI, UCX, rdma-core with infiniband-diags, and GCC in the machines, from Debian's archive | 5.0.7, 1.18.1, 56.1 and 14.2.0. **Not pinned**: a machine takes the newest of Debian 13 | BSD-3-Clause, BSD-3-Clause, GPL-2.0 or BSD, GPL-3.0 |
| OpenSM, in flightpath's image | 3.3.23, from Debian | GPL-2.0 or BSD |
| ibsim, in flightpath's image | At a commit, with flightpath's patches | GPL-2.0 or BSD |

Nothing here needs an account or a key.
