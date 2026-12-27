# The BMC has Redfish and IPMI at one port. Tinkerbell tries all its drivers at each act, and one that finds no IPMI waits 13 s
# What cloud-init does at the first boot: the key, and owlet with its own example of a GPUs' file, whose names the machines have
# too. The library comes first, as owlet's package starts owlet
{disable_root: false, users: [{name: "root", ssh_authorized_keys: [$key]}], runcmd: [
  "set -e; cd /run",
  "for f in image/owlet-nvml_amd64.deb image/owlet_amd64.deb gpus; do curl -fsSO http://10.79.0.5/$f; done",
  "install gpus /usr/local/bin/",
  "dpkg -i owlet-nvml_amd64.deb owlet_amd64.deb",
  "cp /usr/share/owlet/gpus.example.yaml /etc/owlet/gpus.yaml",
  "systemctl restart owlet-mokka",
  "sync"]} as $settings
# From parliament's inventory: for the n-th machine its login, its BMC and itself, with the address 10.79.0.(10 + n)
| [.[] | select(.name | startswith("r1-tray-"))] | to_entries | map(.key as $i | .value.name as $name | .value.bmcs[0] as $bmc
| ($bmc.redfish | split(":")) as $at | ($at[1] | tonumber) as $port
| ($bmc.macs[0].mac | ascii_downcase) as $mac | {name: $name, namespace: "tinkerbell"} as $meta
| {apiVersion: "v1", kind: "Secret", metadata: $meta, type: "kubernetes.io/basic-auth",
    stringData: {username: $bmc.user, password: $bmc.password}},
  {apiVersion: "bmc.tinkerbell.org/v1alpha1", kind: "Machine", metadata: $meta, spec: {connection: {
    host: $at[0], insecureTLS: true, authSecretRef: $meta,
    providerOptions: {preferredOrder: ["gofish"], redfish: {port: $port}, ipmitool: {port: $port, cipherSuite: "17"}}}}},
  {apiVersion: "tinkerbell.org/v1alpha1", kind: "Hardware", metadata: $meta, spec: {
    bmcRef: {apiGroup: "bmc.tinkerbell.org", kind: "Machine", name: $name},
    disks: [{device: "/dev/disk/by-path/pci-0000:00:11.0-nvme-1"}], # the first of two, which Linux numbers as it finds them
    metadata: {facility: {facility_code: "lab"}, instance: {id: $mac, hostname: $name}},
    interfaces: [{netboot: {allowPXE: true, allowWorkflow: true}, dhcp: {
      arch: "x86_64", hostname: $name, mac: $mac, lease_time: 86400, uefi: true, name_servers: ["10.79.0.6"],
      ip: {address: "10.79.0.\(11 + $i)", netmask: "255.255.255.0", gateway: "10.79.0.1"}}}],
    userData: "#cloud-config\n\($settings | tojson)\n"}})
| {apiVersion: "v1", kind: "List", items: .}
