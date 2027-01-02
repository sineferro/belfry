# belfry

A public roost: machines that tyto can be, and labs with real tools against simulated hardware. Linux with containers only;
Windows is settled as out of scope.

## Rules

- Every machine is invented, and nothing from a capture, a real unit, a site or a customer enters this repository, its issues or
  its tests, with two exceptions. What its owner has published under a licence that allows it is converted to roost's format,
  never copied as it was, and `third-party/NAME` has its source, licence, changes and the script that converts it. And
  whoever is authorized to can share a sanitized capture, under BSD-3-Clause or Apache-2.0
  ([CONTRIBUTING.md](CONTRIBUTING.md#real-data)). An agent never adds one by itself.
- A tool is fetched from its own project by whoever runs the lab, at a pinned version. Its files are not copied here. Its licence
  and any limit of use are named in the lab's README. A tool that needs an account, a key or a licence of the user's is not used.
- A lab uses the tool as its users do. A trick that a lab needs is said in its `notes.md` with its reason: it is either the tool's
  behaviour or a gap in the simulator, and the page says which.
- A README says only what was run, with the versions and the day. No claim about real hardware.
- The roost is the directory `roost/`, and nothing but the roost's own files is in it. `examples/server/test.sh` does what its
  README says.
- A scenario proves what a machine's README claims. Each runs on every machine that offers what it needs.
- All labs have the same files, and start, are tested and end by the same three commands: `docker compose up -d --wait`,
  `./test.sh` and `docker compose down -v`, in the directory of the lab. What two labs need the same way is in one place.
- parliament writes its half of the compose files into `labs/NAME/parliament`, by `common/generate.sh`. It is committed, never
  changed by hand, and `make check` holds it to `lab.yaml`.
- The versions of our images are stated in `compose.yaml` and `common/images/compose.yaml`, and `common/versions.env` is written
  from them. CI is a gate for our other projects more than for belfry, and runs what a pull request raises.
- A lab binds its ports to 127.0.0.1, uses example passwords that say so, and `docker compose down -v` leaves nothing behind.
- Scripts pass shellcheck, are plain ASCII, have lines of at most 130 columns, and wait on events, never for a fixed time.
- Agents push or change a remote only when the user asks.
- The repository is self-contained: files and commit messages cite no outside document, ticket or planning note.

Read `docs/design-decisions.md` before you change how a lab or the roost is laid out.

## Verify by exit code

`make check` for all. After a change to `compose.yaml`, the container or the machine `server`, the `test.sh` of `examples/server`,
`examples/capture` and `examples/plant`. The three commands of a lab for each lab that a change reaches. A change in `common/`
reaches all of them. Say in the report which labs you ran and which not. Never grep output for "ok".
