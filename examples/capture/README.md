# Make a machine from a capture

You have a server, and want a simulated one like it. [roost](https://github.com/sineferro/roost) reads all that the server's BMC
shows by Redfish, puts other values in the place of those that identify it, and writes a machine from that.
[tyto](https://github.com/sineferro/tyto) then plays the machine. Here you do it once with [the simulated
server](../server) in the place of a real one, so nothing can go wrong. It takes two minutes.

You need what [One server](../server) needs. At the top of this repository:

```
docker compose up -d --wait
mkdir ~/lab
roost() {
  docker run --rm --network belfry_default -v ~/lab:/lab --user "$(id -u):$(id -g)" \
    -e ROOST_USER=admin -e ROOST_PASSWORD=example-password ghcr.io/sineferro/roost:v0.10.0 "$@"
}
```

If your docker runs without root, leave out `--user`.

## 1. Capture the server

`init` makes the directory a roost. `capture` only reads, and changes nothing on the BMC. The two settings make it fast, which a
simulated server can take. For a real BMC leave out `--config`, and roost asks slowly.

```
$ roost init /lab
$ printf 'interval: 1ms\npass2-delay: 1s\n' > ~/lab/fast.yaml
$ roost capture --target https://machine:8443 --insecure --label copy --family dmtf --roost /lab --config /lab/fast.yaml
...
roost capture sanitize: review the report before sharing the output
```

`--insecure` takes the certificate as it is. For a real BMC, [give its
fingerprint](https://github.com/sineferro/roost/blob/main/docs/guides/capture.md#pin-the-certificate).

## 2. Look at what was replaced

There are two captures now, whose names end in the time. The one in `raw` is what the server said, and stays on your computer. The
one in `sanitized` has other serial numbers:

```
$ name=$(ls ~/lab/captures/raw)
$ for c in raw sanitized; do jq -r .SerialNumber? ~/lab/captures/$c/$name/bodies/*.json | grep -e SYS -m 1 || echo none; done
EXAMPLE-SYS-0001
none
$ roost capture verify --in "/lab/captures/sanitized/$name" --roost /lab
```

`verify` looks for what should not be there, and says nothing if all is well. Before you give a capture of a real server to
anybody, read its report too, `~/lab/captures/sanitized/NAME.sanitize-report.json`.
[Security](https://github.com/sineferro/roost/blob/main/docs/security.md) says why.

## 3. Write a machine from it, and start that

```
$ roost scaffold --roost /lab --capture "$name" --platform copy --machine copy
machines/copy.yaml
...
$ roost check /lab
$ docker compose down
$ rm -r ~/lab/captures/raw && chmod -R a+rX ~/lab
$ MACHINE=copy ROOST_DIR=~/lab docker compose up -d --wait
```

The container reads the roost as another user, and `chmod` allows that. The raw capture is deleted first, so that nobody else gets
to read it. Now the copy answers:

```
$ bmc() { curl -sk -u admin:example-password "https://127.0.0.1:8443/redfish/v1/$1" "${@:2}"; }
$ bmc Systems/1 | jq -c '[.Model, .SerialNumber]'
["Example 2U Server","RXXNGMS-MWP-7187"]
```

Your serial number is another one. The copy is a machine as the others are, and you can break it:

```
$ docker compose exec -T machine act machine/hold < /dev/null \
  '{"signal": "chassis.chassis-1-sensors-cpu1temp-reading", "value": "97"}'
$ bmc Chassis/1/Sensors/CPU1Temp | jq .Reading
97
```

## What the copy cannot do yet

A capture holds what a BMC answers to reads. What a write does is not in it, so the copy refuses to be turned on:

```
$ bmc Systems/1/Actions/ComputerSystem.Reset --json '{"ResetType": "On"}' | jq -r .error.message
The action 'ComputerSystem.Reset' is not supported by the resource.
```

You state that yourself, as [the server's own files](../server#change-it) do. `roost gaps --roost /lab` lists what else is open,
and [roost's guide](https://github.com/sineferro/roost/blob/main/docs/guides/author.md) goes on from there. IPMI is not in a
capture either.

`docker compose down` ends it, and `~/lab` is yours to keep or to delete.

`./test.sh` does all of this with a server of its own beside yours, and asks the copy for each resource that the server had.

Run on 2026-12-31 on Ubuntu 24.04 with docker 29.1.3, compose 2.40.3, roost v0.10.0 and tyto v0.17.0.
