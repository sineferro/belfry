# Look around in a lab

What runs in a lab is there to be looked at while it runs. The page of each lab lists its own web pages, commands and logins. This
is what all of them have. Everything is only for the computer that the lab runs on, and every password is an example.

## The BMCs

They are at port 10001 of `172.30.0.10`, 10002 and so on, in the order of the machines' names. Switches count too, so the
servers of [ethernet](../labs/ethernet) are at 10003 and 10004, and those of [mpi](../labs/mpi) at 10004 and 10005. The page of
[nvl72](../labs/nvl72#point-your-tool-at-it) has a table. In all other labs the first server is at 10001. The user is `admin`,
with the password `example-password-1`:

```
curl -sk -u admin:example-password-1 https://172.30.0.10:10001/redfish/v1/Systems/1 | jq
ipmitool -I lanplus -H 172.30.0.10 -p 10001 -U admin -P example-password-1 chassis status
ipmitool -I lanplus -H 172.30.0.10 -p 10001 -U admin -P example-password-1 sol activate    # the console. ~. ends it
```

Every server answers IPMI, but for the trays of `nvl72`. They, all switches and power shelves, the `manager` of `mpi` and the card
of `bluefield` answer Redfish alone. A console shows what the machine writes from then on. The server of
[hardware](../labs/hardware) has none, as no system runs on it.

They are modeled, so there is no system on them to log in to by ssh. The same is so for a simulated DPU, but for the one of
[the lab bluefield](../labs/bluefield). That runs Linux, which one reaches from the server: `./ssh 1 -t ssh card`. Its BMC is at
port 10001 of `172.30.0.11`.

## The machines

`./ssh 1` logs in to the first machine as root, once it has a system. In the labs where a tool installs them, `./test.sh` has it
do so. `./ssh 1 COMMAND` runs one command.

## What the simulation knows

`./api` asks parliament, which runs the simulated site. Its address is `https://172.30.0.10:7443/v0/`. `./api` adds the token,
which is made anew for each lab:

```
./api status | jq          # what is on, what has power, which cables are in
./api site | jq            # what there is, and what hangs on what
./api openapi.json | jq    # every call that there is
```

It answers questions in GraphQL too, about the site:

```
./api graphql '{"query": "{ enclosures { name kind ac } }"}' | jq
```

**Inside one machine** it is tyto that knows. You ask it by parliament, which passes the question on to the machines that you
name. tyto has no address of its own in a lab. This is for the lab `gpu`: how warm a GPU is, and where the BMC shows that.

```
query='{ machine { signal(name: "gpu3.temp0") { state { value } redfish { path } } } }'
./api operator/graphql "$(jq -n --arg q "$query" '{enclosures: ["server-1"], body: {query: $q}}')" | jq
```

parliament's guide has [all that can be asked and
done](https://github.com/sineferro/parliament/blob/main/docs/guides/operator.md), and tyto's has [what can be done to one
machine](https://github.com/sineferro/tyto/blob/main/docs/guides/operator.md).

## From another computer

If the lab is in a virtual machine, as that of `common/vm/start.sh`, or on another computer, go by ssh. This has a page of the
lab at `172.30.0.2:5240` at port 5240 of your own computer, and the first BMC at 10001:

```
ssh -i local/vm/key -p 2222 -L 5240:172.30.0.2:5240 -L 10001:172.30.0.10:10001 ubuntu@127.0.0.1
```
