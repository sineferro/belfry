# A server with a DPU in its slot

Two servers, each with a BlueField-3 in its slot. A server and its DPU are two simulated machines, and each has a BMC of its own,
which a tool finds at an address of its own. [parliament](https://github.com/sineferro/parliament) starts the four and holds what
a server and its DPU share:

| What | From | To | How it shows |
|---|---|---|---|
| Place | Server | DPU | The DPU is where its server is, and is pulled out with it |
| Power of the slot | Server | DPU | Without it the DPU and its BMC are dark |
| Reset of the slot (PERST) | Server | DPU | The DPU takes a power cycle only while its server holds it in reset |
| Watts | DPU | Server | The power supply of the server reads more |
| Serial number | DPU | Server | Both BMCs show the same one |
| Link of the network function that the server has of the DPU | Both | Server | It is up while the server is on and the system on the DPU's Arm cores runs |

The slot of `server-1` has power as long as the server is plugged in. That of `server-2` has power only while the server is on.
Either holds its DPU in reset unless the server is on. [site.yaml](site.yaml) says all this in some 50 lines. The machines are
[dpu-server](../../roost/machines/dpu-server.yaml), which is invented, and
[bluefield-3](../../third-party/nvidia-infra-controller), which NVIDIA published.

## Run it

You need Linux, git, Go 1.27, curl 7.82 or later and `jq`. In the directory that `belfry` is in:

```
export GOBIN=$PWD/bin PATH=$PWD/bin:$PATH
go install github.com/sineferro/tyto@v0.19.0
go install github.com/sineferro/parliament@v0.9.0
belfry/examples/server-with-dpu/test.sh
```

`test.sh` takes the site through [scenario.yaml](scenario.yaml) in about 15 seconds, and ends with 0 only if each step holds:

1. Both servers are off. The DPU of `server-1` has power, and that of `server-2` is dark.
2. Both servers are turned on. Both DPUs run, both links are up, and each server reads 355 W: 280 of its own and 75 of its DPU.
3. Another DPU is put in the slot of `server-1`. Both BMCs show its serial number.
4. The system of one DPU is shut down. Its server loses the link, and reads 300 W. The system starts again, and the link is back.
5. While the servers are on, both DPUs refuse a power cycle, with 500.
6. Both servers are turned off. One DPU runs on, and the other goes dark. The one that runs now takes the power cycle.

## Try it by hand

```
(umask 077; echo 'admin:example-password-1:Administrator' > accounts)
parliament serve belfry/examples/server-with-dpu/site.yaml --tyto bin/tyto --roost belfry/roost --accounts accounts --dir run \
  --listen 127.0.0.1:18440 --address 127.0.0.1 --port 18450
```

Once it prints a line of JSON the site is up, with both servers off. It runs until Ctrl-C. The rest is for a second terminal, in
the same directory. `bmc` asks the BMC of a machine, as a tool does, and `api` asks parliament:

```
bmc() {
  local at; at=$(jq -r --arg name "$1" '.[] | select(.name == $name).bmcs[0].redfish' run/inventory)
  curl -sk -u admin:example-password-1 "https://$at/redfish/v1/$2" "${@:3}"
}
api() { curl -s -H "Authorization: Bearer $(cat run/token)" "http://127.0.0.1:18440/v0/$1" "${@:2}"; }
reset() { bmc "$1" "$2/Actions/ComputerSystem.Reset" --json "{\"ResetType\": \"$3\"}"; }
```

Turn the first server on, and ask a few seconds later for the link and the watts:

```
$ reset server-1 Systems/1 On
$ bmc server-1 Systems/1/EthernetInterfaces/DPU1 | jq -c .LinkStatus
"LinkUp"
$ bmc server-1 Chassis/1/Sensors/PSU1Input | jq -c .Reading
355
```

Shut the system of its DPU down, and ask again a few seconds later:

```
$ reset dpu-1 Systems/Bluefield GracefulShutdown
$ bmc server-1 Systems/1/EthernetInterfaces/DPU1 | jq -c .LinkStatus
"LinkDown"
$ api status | jq -c '.facts.links[0] | [.up, .why]'
[false,[{"enclosure":"dpu-1","cause":"no-power"}]]
```

`no-power` is parliament's word for any end that is not ready. Here the DPU has power, and its system does not run.
`reset dpu-1 Systems/Bluefield ForceRestart` starts it again.

### One serial number at both BMCs

A tool may find out which DPU is in which server by the serial number, which both BMCs show. [site.yaml](site.yaml) says that they
are one thing, by `identity` and `part`, and parliament tells the server the number of its DPU. Put another DPU in the slot. The
answer is one line of JSON, in which `"done":true` says that `dpu-1` has done it:

```
$ api operator/machine-replace -d '{"enclosures": ["dpu-1"], "body": {"component": "card", "serial": "EXAMPLE-DPU-2"}}'
{"at":"2026-12-29T01:48:12.040961846Z","enclosures":{"dpu-1":{"done":true,"at":"2026-12-29T01:48:12.041588055Z"}}}
$ bmc dpu-1 Systems/Bluefield | jq -c .SerialNumber
"EXAMPLE-DPU-2           "
$ bmc server-1 Chassis/1/NetworkAdapters/DPU1 | jq -c .SerialNumber
"EXAMPLE-DPU-2"
```

parliament tells the server's BMC, which has the number a moment after the DPU's. At the DPU it ends in blanks, as in the
answers that NVIDIA published. A tool that compares the two has to cut them off.

## What is assumed, and what is not there

We have not seen the hardware, and none of this says how a real server or a real DPU behaves.

- **The watts are made up**, both of the DPU, 75 with its system running and 20 without its Arm cores, and of the server.
- **That there are both kinds of slot** is what we take from NVIDIA's documents. Which one a server has depends on the server.
- **The link follows the system on the Arm cores.** So in NIC mode, where none runs, there is no link here.
- **When the slot is in reset** is assumed too: whenever the server is not on.
- **A power cycle that the server does not allow is refused with 500.** By NVIDIA's manual the BMC answers that all is well,
  cancels it, and writes that to its event log. [The DPU's page](../../third-party/nvidia-infra-controller) has more.
- **No network traffic** goes through the DPU, and no operating system runs on either machine. parliament can run both, as virtual
  machines with a simulated card between them: see [its guide][card]. That needs images of your own, and is not in this example.

Run on 2026-12-31 with tyto v0.17.0 and parliament v0.7.0.

[card]: https://github.com/sineferro/parliament/blob/main/docs/guides/operator.md#a-card-with-a-computer-of-its-own
