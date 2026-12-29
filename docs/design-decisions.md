# Design decisions

Why belfry is as it is. [CONTRIBUTING.md](../CONTRIBUTING.md) says what a change needs.

## What belfry is for

**It is where to begin.** Whoever hears of simulated hardware wants to see a machine answer before reading how it works. So one
command starts an ordinary server, and it needs nothing but docker.

**The labs also test all projects together.** Each project tests itself. Here a real tool meets the machines, their networks and
their cards, and what one of them has wrong shows in what the tool does. So belfry's CI is a gate for those projects more than for
belfry itself, and they can have it run on what they have not released yet.

**A lab claims nothing about real hardware.** It says what the tool did on simulated machines, with the versions and the day.

## The roost

**The roost is a directory of its own.** `roost/` holds the machines and nothing else, so a program that reads a roost takes it
as it is, and whoever opens the repository sees what there is to do before the data that it is done with.

**Invented, or shared by whoever may.** A capture of a real machine holds names, addresses and serial numbers. That anyone can
download one is no leave to pass it on. Only a licence is, from its owner or from somebody who is authorized to give it.

**Published data is converted, and never copied as it was.** The script stands beside its source, so anyone can see what was
changed, and make it again. It sanitizes a BMC's answers although they are public: then nobody has to judge each value.

**Its sources are in `third-party/`, by whose they are.** Each has its licence there, and what was changed. The machines that
come of them are in `roost/` with all others, as a tool does not care where a machine is from.

**A server and the DPU in it are two machines.** Each has a BMC of its own, and parliament holds what they share. So
the same DPU also runs by itself, for a tool that needs no server, and a site file says which server has one.

**What is ours is said.** Published data holds answers to reads. What a write does, and how long a start takes, is made up, and
the README of the data lists it.

## The labs

**The tool is the real one, used as its users do.** A tool that was changed for the lab would prove nothing. Where the lab needs a
trick, its `notes.md` says so, and whether the tool or the simulator is the reason.

**Tools are downloaded by whoever runs the lab.** So nothing of theirs is passed on here. No lab has a tool that needs an account
or a key, as not everyone could run it.

**A lab reuses images, and builds few.** Most of the projects publish an image with their release, and so do most tools. owlet
publishes packages. An image of our own would be one more to keep up to date, and could differ from what people run. So a lab
builds one only for what nobody publishes: a tool that comes as packages or as source, or a disk for the machines.

**A lab is a compose file, and starts as one.** Whoever knows docker can start it, look into it and end it without learning a
tool of ours. Who has run one lab can run the next. What two labs need is in `common/`.

**parliament's half of the compose files is committed.** Compose reads files, and cannot wait for a program to write them. So
anybody can read what a lab starts before starting it. The machines are still stated once, in `lab.yaml`, and `make check` has
parliament write its half again and compares.

**Keys are made in a volume at the first start.** Nothing secret is in git or in the directory of the lab, and all of it goes
with `docker compose down -v`.

**The labs are for docker, and a single machine also for nerdctl.** `nerdctl compose` 2.4.5 does not wait until a container has
ended before it starts the next, has no `--wait`, and gives no fixed address outside of the range for the others. The labs need
all three, and a way around them would be a tool of ours again.

**A test looks into the machines.** A tool may report an installation that did not happen, so a test logs in and looks.

**One lab at a time.** All have the same addresses, so each README can name them, and none has to ask which are free.

**CI runs a lab for each thing that our projects do together.** `ethernet` and `mpi` have the cards and the networks, `tinkerbell`
the state of the hardware inside a machine, `warewulf` IPMI and `ironic` virtual media and a new BIOS. `maas` shows nothing that
these do not, and takes long, so it runs once a week, with the faults of all. `infra-controller` needs more disk than a runner of
GitHub's is sure to have.

**A lab is there because somebody wants to run it, and never only to test.** What no real tool here uses, as the simulated NVLink
manager, stays with the tests of its own project.

**Our images are named in two compose files.** Dependabot reads such files, and no file of variables. `common/versions.env`, which
the labs read, is written from them, and so is parliament's half. CI writes both anew before it runs a lab, so that it runs what a
pull request raises.

**One lab has no tool.** `nvl72` is there to look at and to point a tool of yours at. It is a lab, and not an example, as it needs
parliament and starts by the same commands.

**A lab is of use without its test.** Where the machines boot by themselves, all that a reader needs is in them after `up`, and
`./ssh` waits for it. The test checks, and prepares nothing. Where a tool installs the machines, the test is what tells it to.

**KVM is recommended and not required.** The committed half of parliament asks for it, as most people have it and a lab that is
slow for no visible reason is worse than one that says what is missing. `KVM=no common/generate.sh LAB` writes the other.

## The BFB

**It is made of Debian and a script of ours.** An image of NVIDIA's is not ours to pass on, and expects the devices of a real
card. What a server does with a BFB is the same with ours: Debian's `bfb-install` pushes it as it is, with a `bf.cfg` whose names
people know.

**It is a recipe, and no file of ours to download.** So nobody has to trust a file, and Debian's packages are not passed on by
us.

**The installer is a shell script in one file.** `bf.cfg` is a shell script too, and whoever wants another step can add it.

**The system is fetched, and not pushed.** The push goes at 0.6 MB/s, as each word of it is an access that leaves the virtual
machine. The network of the card's computer is far faster.

## The container

**It is the image of a released tyto, by its tag.** Nobody has to install Go for a first look, and a later release changes
nothing until somebody raises it here.

**It has few rights.** It runs as an ordinary user without capabilities, on a file system that is read-only, and its ports are on
127.0.0.1. Its passwords are examples that everybody knows.
