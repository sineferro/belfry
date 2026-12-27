---
name: add-lab
description: Use when adding or changing a lab in labs/, or what the labs share in common/.
---

# Add or change a lab

`CLAUDE.md` has the rules, and `CONTRIBUTING.md` what a lab needs to be merged.

1. **Look at the tool first**: its licence, a pinned version, and whether it runs without an account, a key or a bought licence.
   If not, stop there.
2. **Start from the lab that is most alike.** `labs/README.md` says what each does.
3. **Write the files** that `labs/README.md` lists under "What is in a lab". Copy `compose.yaml` and the links `ssh`, `api` and
   `logs` from another lab. The tool is in `tool.yaml`, whose paths begin at `parliament/`, and `common/generate.sh NAME` writes
   that directory. `common/secrets.sh` makes passwords and keys, in a volume.
   A lab reuses the projects' own images, and builds one only for what nobody publishes. A file of the lab's own is mounted.
4. **Write `test.sh` with the functions of `common/lib.sh`**: `step`, `bmc`, `api`, `inventory`, `guest`, `secret`. It ends with 0
   only when the machines are as they should be: look inside with `guest`, and do not believe the tool.
5. **Run it from nothing**, by the three commands of its page. Then look that `down -v` left no container, volume or network.
6. **Write its README** out of what you saw: versions, the day, times, memory. Each trick is in `notes.md` with its reason, and
   says whether that is the tool's behaviour or a gap in the simulator.
7. **Add its row** to the tables of labs in `README.md` and `labs/README.md`, and if it needs more than parliament, to "What a lab
   takes of the other projects" in the second.

## Traps

- All labs have the same networks, so one runs at a time.
- A change in `common/` reaches every lab, and `make check` runs none of them.
- Versions of our images are in `compose.yaml` and `common/images/compose.yaml`. After a change there, run `common/generate.sh`:
  it writes `common/versions.env` too.
- A new lab has a name in `.github/workflows/integration.yml`, and runs where that file or `weekly.yml` lists it.
- `make check` leaves out the compose files where there is no image of parliament, and says so.

Done when `make check` and the three commands of the lab end with 0.
