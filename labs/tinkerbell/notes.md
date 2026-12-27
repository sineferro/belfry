# Tinkerbell: notes

What stands behind [the lab](README.md), for whoever wants to change it or wonders why it is so.

## What runs

| Container | What it is |
|---|---|
| `lab` | The rack, by parliament: two GPU servers with a BMC and a machine each, a switch and a feed |
| `k3s` | Kubernetes, with Tinkerbell in it |
| `image`, `files` | The first fetches owlet's packages and Debian's cloud image, checks them, and packs the image. The second is a web server that has them and `gpus` |
| `dns` | Answers the machines' questions for names |

**Why Kubernetes.** Tinkerbell's guide installs it by its Helm chart on a Kubernetes cluster. This lab does the same
on [k3s](https://k3s.io), which runs in one container and installs the chart by itself. Tinkerbell also exists as one
program with the API server and etcd of Kubernetes in it, but its project publishes that as a file and not as an
image. The compose file in Tinkerbell's repository builds an image of its own.

| File | What it says |
|---|---|
| `site.yaml` | The rack: what parliament makes by itself for two trays and a switch, but with the machine [gpu-server](../../roost/platforms/gpu-server) of this repository |
| `chart.yaml` | The chart, with the three addresses that its README asks for, and the digest of each image |
| `hardware.jq` | Makes Tinkerbell's objects for each machine from parliament's inventory, which has the BMCs' logins and the MACs. It also has what cloud-init does at the first boot |
| `template.yaml` | What is done to a disk |
| `files/` | `gpus`, which the web server has |
| `workflow.yaml` | That it is done to a machine, and how the machine is booted |

## Tricks

**The tool's behaviour:**

- **A workflow is begun again if a job for the BMC failed**, up to three times, and the scripts say why. The jobs come
  before and after the installation. There are two reasons. Tinkerbell 0.26.0 sometimes does not see yet that it has
  made a task for a BMC. It makes the task again, gets the answer `already exists`, and gives up. That is mended on
  its main branch, but not released. Or it sends the same power-off twice, and the simulated BMC answered the second
  with an error while the machine went down. About one start in four failed in this way when we began 24 of them one
  after another. With tyto v0.10.0 the BMC took four power-offs in a row, so the second reason may be gone. We have not
  begun 24 again.
- **IPMI has its port in `hardware.jq`, though the lab asks for Redfish.** Tinkerbell tries all its ways to a BMC at
  each act and waits for all of them. In this lab IPMI is at the port of Redfish and not at 623. Without that line
  each act took 13 s, with it 1 s or 2.
- **The disk is named by its place, and not as `/dev/nvme0n1`.** A machine has two disks, and Linux gives them their
  numbers as it finds them. With `/dev/nvme0n1` the second disk got the system once.
- **The image is unpacked and packed again**, as Tinkerbell's action `image2disk` does not read Debian's format,
  qcow2.
- **Two files on the disk tell cloud-init where to ask.** Tinkerbell answers it as Amazon's EC2 does, but at its own
  address.

**Gaps in the simulator:**

- **`tool.yaml` puts the GPU server into the directory `/opt/roost` of parliament's image**, beside the switch that is
  there. parliament takes a whole directory of machines from outside, but no single machine to add to its own.
- **The container `dns`.** By compose the machines' network has no DNS, which the installer needs to fetch the
  actions.

`k3s` runs `privileged`, as its project says for docker. So it may do on your computer what root may.

## In a cluster of your own

This lab brings its own Kubernetes. With a cluster you can have parliament write its half for that too, and Tinkerbell installs
the machines through a DHCP relay. We tried this by hand with Tinkerbell 0.26, and no test here does it. Start with
[parliament's guide to a lab in a cluster](https://github.com/sineferro/parliament/blob/main/docs/guides/lab.md#in-a-cluster),
with this in the lab file:

```yaml
trays: 2
machines: 2
kvm: true
network: namespace
internet: true
provisioner: tinkerbell.tinkerbell
```

The relay brings the DHCP requests, so the chart needs neither an interface of the node nor a load balancer. This is
`values.yaml`:

```yaml
service: {type: ClusterIP}
deployment:
  init: {enabled: false}
  strategy: {type: Recreate}
  envs:
    rufio: {bmcConnectTimeout: 20s}
    smee: {dhcpv6Enabled: false}
    tootles: {instanceEndpoint: true}
optional:
  kubevip: {enabled: false}
  osie: {service: {type: ClusterIP}}
```

Install the chart twice, because `publicIP` is the address of a Service that the first installation makes:

```
ip() { kubectl -n tinkerbell get service "$1" -o jsonpath='{.spec.clusterIP}'; }
chart() { helm upgrade --install tinkerbell oci://ghcr.io/tinkerbell/charts/tinkerbell --version v0.26.0 \
  -n tinkerbell --create-namespace -f values.yaml "$@"; }
chart --set artifactsFileServer=http://later                      # the chart refuses an empty one
chart --set publicIP="$(ip tinkerbell)" --set artifactsFileServer="http://$(ip hookos):7173"
cat base/config/machines                                          # an address for each machine
```

The objects are those that `hardware.jq` makes, but for these:

| Object | What differs |
|---|---|
| `Machine` | `host: bmc-r1-tray-01.lab.svc`, and in `providerOptions` only `preferredOrder: [gofish]` and `redfish: {port: 443}` |
| `Hardware` | An address of `10.77.0.0/24`, and `gateway: 10.77.0.1` |

- **Keep `bmcConnectTimeout` short.** Tinkerbell shares this time among nine drivers, and some of them ask at ports where nothing
  answers. An act took 26 s with the default of 2 minutes, and about 5 s with 20 s.
- **An installed system finds its metadata** at `http://ADDRESS:7080/tootles/instanceID/ID`, with the `id` of its `Hardware`.
  Tinkerbell cannot tell the machines apart by address, because all of them reach it from the pod's address.
- **For the console** use Debian's ipmitool. The one in Tinkerbell's image, 1.8.19-r1 of Alpine, crashed.
