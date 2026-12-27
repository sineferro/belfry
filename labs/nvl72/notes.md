# An NVL72-shaped rack: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

One container, `lab`, runs parliament and a tyto for each of the 35 enclosures.

| File | What it says |
|---|---|
| `make.sh` | Writes `site.yaml` and `roost/`. Change the rack here, then run it and `common/generate.sh nvl72` |
| `site.yaml` | What is where, what hangs on which feed, and the 1296 NVLinks |
| `roost/` | The three kinds of hardware: `tray`, `nvswitch` and `shelf` |
| `rack` | Prints the rack from what `./api status` says |

- **There is no tool in this lab.** It is for looking around, and for a tool of yours.
- **`tool.yaml` changes three things that other labs have**: the lab is on one network alone, as parliament without machines
  listens at one address. That network is not internal, as docker publishes no port of such a one. And the health check runs as
  it is, as the container has no root whose user it could change.
- **Links and cartridges.** Link `n` of each GPU goes to the same switch in every tray. The links of GPU 0 of all trays are in
  `cartridge-1`, those of GPU 1 in `cartridge-2`, and so on. How a real rack shares them out is not modeled.
- **The busbar needs four of the eight shelves**, and each feed has four, so the rack lives through the loss of one feed.
- **A tray stays off when its power returns.** That is how this roost has it, by `ac-restore` in `make.sh`. The shelves turn on
  again by themselves there.
