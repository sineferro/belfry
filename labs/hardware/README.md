# Hardware that changes

A server on your bench, with a network card in it. You give it another MAC address, swap its BMC while it runs, pull the BMC out,
and put in another card. Each time you look at it as a tool does, by Redfish and IPMI. At the end you ask what is not as it was
at first.

Inventories, DHCP reservations and monitoring go by serial numbers and MAC addresses. Here you can see what becomes of yours on
the day that somebody repairs a server.

Nothing here runs an operating system. The server is modeled, so it starts in seconds and needs no KVM.

```
cd labs/hardware
docker compose up -d --wait
```

Some short names for what follows:

```
bmc() { curl -sk -u admin:example-password-1 "https://127.0.0.1:10001/redfish/v1/$1" "${@:2}"; }
ipmi() { docker compose exec -T tools ipmitool -I lanplus -H lab -p 10001 -U admin -P example-password-1 "$@" < /dev/null; }
act() {
  ./api "operator/machine-$1" "{\"enclosures\": [\"server-1\"], \"body\": $2}" | jq -r '.enclosures[] | .reason // "done"'
}
```

`bmc` and `ipmi` ask the BMC, as a tool does. `act` is you, standing at the server. The server is on already:

```
$ bmc Systems/1 | jq -c '[.Model, .PowerState]'
["Example Bench Server","On"]
$ act baseline '{}'
done
```

The second command says that this is how the server was at first: its baseline, with which later numbers are compared.
`./numbers` tells what is not so any more, and at the end it has a use. The numbers of new parts are drawn, so yours are others
than those below.

## 1. Another MAC address

The BMC has a network port of its own. This writes another address into it, as somebody does with a maker's tool:

```
$ ipmi lan print | grep ^MAC
MAC Address             : 02:00:5e:f2:f2:98
$ act identity '{"resources": {"/redfish/v1/Managers/1/EthernetInterfaces/1": {"mac": "02:00:5E:00:53:99"}}}'
done
$ bmc Managers/1/EthernetInterfaces/1 | jq .MACAddress
"02:00:5E:00:53:99"
$ ipmi lan print | grep ^MAC
MAC Address             : 02:00:5e:00:53:99
$ ./numbers
part    number       at first            now
bmc     mac          02:00:5E:F2:F2:98   02:00:5E:00:53:99   changed
```

`./api 'operator/machine-identity-read?enclosure=server-1' | jq` lists every number that can be changed like this. tyto, which
plays the server, has it as a `PATCH` of `machine/identity`. parliament, which plays the site and is whom `./api` asks, hands it
on as this act.

## 2. Another BMC

First use the one that is in, as people do. Add an account, write where the server stands, and change the password of `admin`:

```
$ bmc AccountService/Accounts --json '{"UserName": "guest", "Password": "example-password-2", "RoleId": "Operator"}' | jq .Id
"2"
$ bmc Systems/1 -X PATCH --json '{"AssetTag": "shelf 7"}'
$ ipmi sel list
   1 | 01/05/26 | 09:00:00 UTC | Entity Presence #0x11 | Present | Asserted
   2 | 01/05/26 | 09:10:00 UTC | System ACPI Power State #0x10 | S0/G0: working | Asserted
$ bmc AccountService/Accounts/1 -X PATCH --json '{"Password": "example-password-3"}'
$ bmc Systems/1 -o /dev/null -w '%{http_code}\n'
401
```

`401`: the old password is no longer good. Now put another BMC in. It takes five seconds to start:

```
$ act replace '{"component": "bmc"}'
done
$ until bmc Systems/1 -f -o /dev/null; do sleep 1; done
$ bmc Systems/1 | jq -c '[.PowerState, .SerialNumber, .AssetTag]'
["On","JOYFQVD-WIX-2335",""]
$ bmc AccountService/Accounts | jq '.Members | length'
1
$ ipmi sel list
SEL has no entries
$ ipmi lan print | grep ^MAC
MAC Address             : 02:5a:5a:76:f5:10
```

The server stayed on, and has the serial number that it had. The new BMC knows only the login that it came with. The account, the
tag and the log are gone, and a DHCP reservation for the old MAC address no longer fits.

## 3. No BMC

```
$ act remove '{"component": "bmc"}'
done
$ bmc Systems/1 -S
curl: (52) Empty reply from server
$ ipmi power status
Error: Unable to establish IPMI v2 / RMCP+ session
$ ./api status | jq -c '.enclosures["server-1"] | {powered, bmcOut}'
{"powered":true,"bmcOut":true}
```

Neither Redfish nor IPMI answers, and ipmitool takes 20 seconds to say so. And yet the server is on, as parliament says. Can your
monitoring tell this from a server that is down? The connection opens here and is closed at once, which is the simulator's way:
at an address that nobody has, a client would wait until its time is up. A newer curl has other words for it, such as 8.24.0:
`curl: (56) Unexpected TLS EOF (missing close_notify)`.

Put it back. It is the same BMC, with all that it knew:

```
$ act reseat '{"component": "bmc"}'
done
$ until bmc Systems/1 -f -o /dev/null; do sleep 1; done
$ bmc Systems/1 | jq .PowerState
"On"
```

## 4. Another network card

```
$ bmc Chassis/1/NetworkAdapters/NIC1 | jq -c '[.SerialNumber, .Status.State]'
["MLUUJSP-RTK-9755","Enabled"]
$ bmc Systems/1/EthernetInterfaces/P1 | jq .MACAddress
"02:00:5E:F2:F2:A8"
$ act remove '{"component": "nic1"}'
done
$ act replace '{"component": "nic1"}'
done
$ bmc Chassis/1/NetworkAdapters/NIC1 | jq -c '[.SerialNumber, .Status.State]'
["IUGKEJC-XHV-9571","Enabled"]
$ bmc Systems/1/EthernetInterfaces/P1 | jq .MACAddress
"02:5A:5A:DB:FF:F7"
$ bmc Systems/1/EthernetInterfaces/P2 | jq .MACAddress
"02:5A:5A:DB:FF:F8"
$ ipmi fru print 1 | grep Serial
 Board Serial          : IUGKEJC-XHV-9571
$ ipmi sel list
   1 | 12/28/26 | 21:15:14 UTC | Entity Presence #0x11 | Absent | Asserted
   2 | 12/28/26 | 21:15:14 UTC | Entity Presence #0x11 | Present | Asserted
```

The serial number and both addresses changed together, as they are the card's, and the log has both moves. The server was on all
the time.

## 5. What is not as it was at first?

```
$ ./numbers
part    number       at first            now
bmc     serial       BYENVZS-IIP-9020    SXHPFTS-ZTC-3426    another part
bmc     mac          02:00:5E:F2:F2:98   02:5A:5A:76:F5:10   another part
nic1    mac.P1       02:00:5E:F2:F2:A8   02:5A:5A:DB:FF:F7   another part
nic1    mac.P2       02:00:5E:F2:F2:A9   02:5A:5A:DB:FF:F8   another part
nic1    serial       MLUUJSP-RTK-9755    IUGKEJC-XHV-9571    another part
```

[numbers](numbers) asks this in GraphQL, a language in which a client names the fields that it wants, and `./numbers --json`
shows the answer as it came. When the repair is over, say that this is how the server is from now on:

```
$ act baseline '{"again": true}'
done
$ ./numbers
all is as it was at first
```

## 6. A token that may only read

A dashboard should see all of this and change none of it. For that parliament takes tokens that may only read, and the lab made
one at its first start:

```
$ token=$(docker compose exec -T lab cat /run/secrets/read-tokens < /dev/null)
$ look() { curl -sk -H "Authorization: Bearer $token" "https://127.0.0.1:7443/v0/$1" "${@:2}"; }
$ look 'operator/machine-identity-read?enclosure=server-1' | jq -c .parts.nic1
{"mac.P1":"02:5A:5A:DB:FF:F7","mac.P2":"02:5A:5A:DB:FF:F8","part-number":"EXAMPLE-CARD-2P","serial":"IUGKEJC-XHV-9571"}
$ look operator/machine-replace -d '{"enclosures": ["server-1"], "body": {"component": "bmc"}}'
{"reason":"read-only"}
```

The same call with `./api`, which has the token that may do everything, puts another BMC in. A question in GraphQL changes
nothing, so the token that may only read is enough for `./numbers`:

```
$ API_TOKEN=read-tokens ./numbers
all is as it was at first
```

`./test.sh` does all six and checks them. `docker compose down -v` ends the lab.

## Look around

[Look around in a lab](../../docs/look-around.md) says how to get at the BMCs and the APIs of any lab. There is no system to log
in to here.

| What | Where |
|---|---|
| The BMC, by Redfish | `https://127.0.0.1:10001`, user `admin`, password `example-password-1` |
| The BMC, by IPMI | The same address and port, over UDP. `ipmi` above needs no ipmitool of yours |
| What can be done to the server | [tyto's guide](https://github.com/sineferro/tyto/blob/main/docs/guides/operator.md). `act NAME BODY` is `machine/NAME` there |
| parliament's API | `./api`, or `https://127.0.0.1:7443/v0/` with a token, as in step 6 |
| The server's data | [bench-server](../../roost/machines/bench-server.yaml) in the roost. `MACHINE=bench-server docker compose up -d --wait` at the top of the repository starts it without the lab |

## What is real about it

curl, jq and ipmitool are. The server, its BMC and its card are invented, down to each number. That a server runs on while its BMC
is out, that a card can be swapped while the server is on, and what a new BMC knows and does not, is how the simulator has it,
and says nothing about a product.

## What it needs

- docker with compose 2.24.7 or later on an amd64 computer, `curl` 7.82 or later, and `jq`. No KVM, and no ipmitool.
- 1 GB of free memory, of which it used about 40 MB, and 2 GB of free disk.
- The internet at the first start, for the images and Alpine's package of ipmitool.
- Time: `up` took 4 to 6 s once the images were there, and the test 17 to 20 s.

[notes.md](notes.md) says what runs, and why it is so.

## Versions and licences

Run on 2026-12-31 with the released images, parliament v0.7.0 and its tyto v0.17.0 among them, on Ubuntu 24.04 with docker
29.1.3 and compose 2.40.3, in a virtual machine with 8 processors and 26 GB. On a computer that was busy with other work the
test took 32 s. Older ones do not do for this lab: they have neither `act baseline` nor tokens that may only read, and do not
say that a BMC is out.

| What | Version | Licence |
|---|---|---|
| ipmitool, from Alpine 3.25. **Not pinned**: the image takes the newest of Alpine 3.25 when it is built | 1.8.19 | BSD-3-Clause |

Nothing here needs an account or a key.
