# Hardware that changes: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The server `server-1`, by parliament |
| `tools` | ipmitool, in an image that the lab builds from Alpine's package, as nobody publishes one |

The server is `bench-server` of [the roost](../../roost), and `lab` has that roost in place of the one of its image. It is no
copy in the lab, so it can be started by itself too.

## Why it is so

- **`act baseline` comes first.** Until its first boot a machine is being set up, and a number that is changed then is one that
  it had from the start. The server is on when the lab starts, and has not booted yet. So without this, `./numbers` would not
  tell of the first step.
- **The numbers are not those of the roost.** parliament gives each machine of a site its own, drawn from the lab's name, so the
  first ones are the same in each run. Those of a new part are drawn from a seed that is another in each run.
- **A card that is replaced without `remove` before leaves no line in the log**, as the log goes by whether the card is there.
- **The ports of a card that is out are still listed**, with their addresses and `LinkUp`. That is a gap in the simulator.
- **A BMC that is out closes connections.** tyto holds the port open all the time, and nothing takes the address from the network.
- **The health check asks parliament and not the BMC**, as the BMC may be out.
