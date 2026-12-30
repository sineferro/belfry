# A simulated server in a GitHub workflow

Two examples of an action, for tests of your own that need a server or a rack of them. belfry's own workflows run on both. They
have no versions, and may change with any commit: copy what you need, or name the commit that you tried.

## A server

[server](server) starts one machine and says where its BMC answers. Your steps come after it:

```yaml
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: sineferro/belfry/examples/github-actions/server@COMMIT
        id: server
      - run: ./my-test.sh
        env:
          BMC: ${{ steps.server.outputs.redfish }}
          BMC_USER: ${{ steps.server.outputs.username }}
          BMC_PASSWORD: ${{ steps.server.outputs.password }}
      - name: a processor overheats, and the test still passes
        run: |
          '${{ steps.server.outputs.act }}' machine/hold '{"signal": "cpu1.temp", "value": "97"}'
          ./my-test.sh
```

The BMC signed its certificate itself, so a client has to accept that, as `curl -k` does. [One server](../server) has more to
break. `machine` picks another machine of [the roost](../../roost), and `roost` a directory with your own. For two servers in one
job, give the second its own `redfish_port` and `ipmi_port`.

## A lab

[lab](lab) starts one of [the labs](../../labs) by its name, with the tool that it is about:

```yaml
      - uses: sineferro/belfry/examples/github-actions/lab@COMMIT
        id: lab
        with: {lab: ethernet}
      - run: ./ssh 1 ip -brief link
        working-directory: ${{ steps.lab.outputs.dir }}
```

It needs a runner with Linux on amd64, docker, and [the memory and disk of the lab](../../labs/README.md). Without `/dev/kvm`
the machines run in software, and slower. Run one lab in a job: they all have the same addresses.

## At the end of the job

Both show the containers' logs and take everything away, whether the job passed or not. That comes after your last step. To keep
all logs of a lab that failed, save them before:

```yaml
      - if: failure()
        run: ./logs
        working-directory: ${{ steps.lab.outputs.dir }}
      - if: failure()
        uses: actions/upload-artifact@v7
        with: {name: logs, path: "${{ steps.lab.outputs.dir }}/../../local/logs"}
```

## How they are made

Each is an `action.yml`, a script for the start and one for the end. `index.js` only runs these two: GitHub gives an action an end
of its own if it is in JavaScript, and not if it is made of steps. Both take the images that this commit of belfry names. `TYTO`
or `PARLIAMENT` in the job's environment names another.
