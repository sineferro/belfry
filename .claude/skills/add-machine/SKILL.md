---
name: add-machine
description: Use when adding or changing a machine of this roost, in roost/ or third-party/.
---

# Add or change a machine

`CLAUDE.md` has the rules. How the files are written is said by
[roost's reference](https://github.com/sineferro/roost/blob/main/docs/reference/roost.md).

## An invented one

Copy `roost/machines/server.yaml` and `roost/platforms/server`, and change them. Every value is made up, and no word is a real
product's.

## One from published data

`third-party/nvidia-infra-controller` is the example for the answers of a BMC, and `third-party/nvidia-k8s-test-infra` for a PCI
layout. What each conversion of answers does is in `third-party/convert.sh`, so a `make.sh` has only what is special to its
source.

1. **Read the licence** of the data at the commit that you take, and who holds the copyright. If it does not allow you to pass the
   data on, stop.
2. **Write `third-party/NAME/make.sh`**, which downloads the source at that commit, checks its sum, converts it with roost, and
   writes the same machine in each run. Answers of a BMC are sanitized too. Never mend the output by hand: mend the script.
3. **Look at each finding of the sanitizer.** Only what is plainly no secret is let through, by a rule as narrow as that of
   `third-party/nvidia-libredfish/waive.py`. Describe a suspected secret by its place, class and length, never by its value.
4. **`third-party/NAME` has the licence and a README**: the source, what was changed, and what is ours, such as every write.
5. **The machine's file names the licence and the copyright** in its first lines, and the script that converted it.

## Both

- Add its name to the table under "Machines" in `README.md`.
- What its page says that a write does has a scenario in `roost/scenarios/`, which `make check` runs where tyto's source is.
- Try it: `MACHINE=NAME docker compose up -d --wait`, a login, a read of its system, and power on and off.

Done when `roost check roost` and `make check` end with 0 and the machine did what its page says.
