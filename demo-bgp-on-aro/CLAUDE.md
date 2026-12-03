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
- A NAT gateway on the worker subnet does not help (tested 2026-12-03): the
  node and default-network pods egressed through it, but a pod on the routed
  network still had no internet. It translates only the subnet's own
  addresses. Only something that masquerades any source works (Azure Firewall
  or a Linux router, with a route table on the router node's subnet).

## HyperConverged placement on 4.22

`oc patch hyperconverged` uses `hco.kubevirt.io/v1`, where VM placement is
`spec.deployment.nodePlacements.workload`. Patching the `v1beta1` path
`spec.workloads.nodePlacement` (used by older demos) prints
`Warning: unknown field "spec.workloads"`, reports `patched`, and changes
nothing: check the warning, not the exit code.

## BGPRouting has no Ready condition

Wait on `oc wait bgprouting <name> --for=condition=Available`. Waiting on
`Ready` times out although the network is advertised.

## cloud-init runs once per disk

cloud-init writes the page only on first boot, and KubeVirt keeps the same
instance ID across restarts. Changing the page means recreating the VM with a
fresh disk; a restart does not reload it.

## Check the br-ex flow after creating the BGPRouting

After the `BGPRouting` is `Available`, check that the router node's `br-ex`
has a flow for the prefix:

```bash
oc debug node/<router-node> -q -- chroot /host ovs-ofctl dump-flows br-ex | grep 'nw_dst=10.200.0.0/16'
```

If it is missing, OVN-Kubernetes hit a patch-port race when the network and
the RouteAdvertisements were created together (ovnkube-controller log:
`failed while waiting on patch port`, no retry). Traffic from Azure then loops
between the node and Azure, and the node SNATs the VM's outbound traffic, so
the VM briefly reaches the internet. Fix: restart the `ovnkube-node` pod on
that node (see the README's Troubleshooting).
