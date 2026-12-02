# demo-bgp-on-aro

## No internet from the routed network on Azure

OVN-Kubernetes does not SNAT traffic from an advertised network, and Azure only
translates addresses assigned to a network interface (Load Balancer outbound
rules: primary IP configuration only). So pods and VMs on the `BGPRouting`
network reach the VNet and peered VNets, but not the internet. AWS differs: a
VPC NAT gateway translates any source routed to it.

- Import VM disks with CDI `registry.pullMethod: node`. The default `pod`
  method runs the importer in the routed namespace, which cannot reach
  `quay.io`.
- Azure IMDS (`169.254.169.254`) does not answer from the routed network
  either (curl exit 7). The `where-am-i` page falls back to the VM's
  `where-am-i/platform` label, passed in with a KubeVirt `downwardAPI` volume.
- Egress IP does not support Layer 2 networks, and the connector always creates
  Layer 2 CUDNs, so there is no supported in-cluster SNAT.

## HyperConverged placement on 4.22

`oc patch hyperconverged` uses `hco.kubevirt.io/v1`, where VM placement is
`spec.deployment.nodePlacements.workload`. The `v1beta1` path
`spec.workloads.nodePlacement` (used by older demos) is rejected as an unknown
field, and the patch silently changes nothing.

## BGPRouting has no Ready condition

Wait on `oc wait bgprouting <name> --for=condition=Available`. Waiting on
`Ready` times out although the network is advertised.

## cloud-init runs once per disk

cloud-init writes the page only on first boot, and KubeVirt keeps the same
instance ID across restarts. Changing the page means recreating the VM with a
fresh disk; a restart does not reload it.
