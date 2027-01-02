# Contributing to belfry

Thanks for helping. A new machine, a new lab, and a report that a lab no longer works are all welcome. This page says what a
change needs to be merged and why. [`CLAUDE.md`](CLAUDE.md) has the same rules as we give them to AI coding agents.

You need Linux and docker with compose 2.24.7 or later, and for the labs best KVM too. Windows is not supported.

## Real data

A capture of a BMC holds real names, addresses, serials and secrets, so a capture of your own machines generally belongs in a
roost of your own. No raw one enters this repository, an issue or a pull request.

**You can share a capture here** if all of this is so:

- **You are authorized to share it.** That you can read a BMC is not enough: whoever owns the machine and its data has to agree.
  Say in the pull request that you are.
- **It is licensed**, under BSD-3-Clause as the rest of belfry, or under Apache-2.0 if you say so.
- **It is sanitized**, by `roost capture sanitize`, and you have read the report.
  [Make a machine from a capture](examples/capture) shows how.

For everything else:

- A machine here is invented, or made from a capture that was shared like this, or from what its owner has published under a
  licence that allows it.
- Published data is converted to roost's format by a script, and never copied as it was. `third-party/NAME` has the script, the
  source with its version, the licence and what was changed. [NVIDIA's dumps](third-party/nvidia-libredfish) are an example.
- If you think that something here is real and was not meant to be shared, [report it](SECURITY.md) without its value.

## A machine

It is a file in `roost/machines/`, and the directory in `roost/platforms/` that the file names. How they are written is said by
[roost](https://github.com/sineferro/roost/blob/main/docs/reference/roost.md). `MACHINE=NAME docker compose up` has to
start it, and `roost check roost` has to find nothing wrong. What its page says of its behaviour is proved by a
[scenario](https://github.com/sineferro/tyto/blob/main/docs/guides/scenarios.md) in `roost/scenarios/`.

## A lab

A lab has a real tool do its real work, and its test ends with 0 only when the machines are as they should be.

- It has the files that [every lab has](labs/README.md#what-is-in-a-lab), and starts, is tested and ends by the same
  three commands. What another lab needs too goes into `common/`.
- The tool comes from its own project, at a pinned version, when somebody starts the lab. Nothing of it is copied here. The lab's
  README names its licence. A tool that needs an account, a key or a licence that is bought cannot be in a lab.
- The tool is used as its users do. If the lab needs a trick, its `notes.md` says which and why, and if the reason is the tool or
  a gap in the simulator.
- Its README says what was run, with the versions and the day, and claims nothing about real hardware.
- Ports are bound to 127.0.0.1, passwords are examples that say so, and `docker compose down -v` leaves nothing behind.

## Checks

```
make check                  # the scripts, the compose files, the text, and the roost if you have roost or tyto. With Go and
                            # tyto's clone beside this one, or at SIMULATOR, the scenarios too
examples/server/test.sh     # one machine, by its page
examples/capture/test.sh    # a machine made from a capture of that one
examples/plant/test.sh      # two servers in a room with air and power. It needs snmpset
examples/server-with-dpu/test.sh  # a server and its DPU, if you have parliament and tyto. make check runs it too
bfb/build.sh && bfb/test-machine.sh  # our BFB, with QEMU for arm64. make check tests its installer alone, and by bash
cd labs/NAME && docker compose up -d --wait && ./test.sh && docker compose down -v  # the lab that you changed
```

CI runs `make check`, the examples `server`, `capture` and `plant`, and the labs `nvl72`, `hardware`,
`gpu`, `ethernet`, `mpi`, `tinkerbell`, `warewulf` and `ironic`, and
once a week `maas`, what the tools do when hardware fails, and `bfb/build.sh` with `bfb/test-machine.sh`. Nothing runs
`bluefield` or `infra-controller` by itself: run them by hand. That is also so for `bluefield` after a change in `bfb/`, as
nothing else pushes the file to a card. So say in the pull request which you ran, and with which versions.

Scripts pass `shellcheck` and wait for something to happen, never for a fixed time. Text is plain ASCII, with lines of at most 130
columns.

## Our other projects

belfry's CI is a gate for them more than for belfry: it shows if [our projects](README.md#how-it-fits-together) work together in
the hands of real tools. Each job is named after the lab and the projects that it tests. If a job fails after a new release of
one of them, look there first.

**A new release.** Dependabot opens one pull request for all images of ours that have one, and CI runs the labs with them. Then
run `common/generate.sh` on its branch and commit what it writes. `make check` fails until then. Two things are raised by hand:
owlet's packages, in `labs/tinkerbell/tool.yaml`, and the versions that the pages name.

**Before a release.** The workflow of another project can call [labs.yml](.github/workflows/labs.yml) with what it
has just built, and its first lines say how. On your own computer the same is done [by a
variable](labs/README.md#what-a-lab-takes-of-the-other-projects).

## Commits and pull requests

- Commit messages say what changed and why.
- Keep the repository self-contained: scripts, pages and commit messages explain themselves rather than pointing at an outside
  document, ticket or planning note.
