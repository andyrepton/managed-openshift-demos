# OpenShift Virtualization on ARO: design

Date: 2026-11-30. Status: approved by Andy 2026-11-30.

## Intent

A demo for VMware customers looking at Azure. It shows that their VMs can land
on Azure Red Hat OpenShift (ARO) and behave like ordinary hosts on the Azure
network: they run on Azure Boost hardware, keep their disks on Azure storage,
and are reachable by plain Azure VMs in another VNet at their own IP address,
with no NAT, NodePort or load balancer in the path.

It is the Azure counterpart of `demo-bgp-on-rosa` plus `openshift-virt`, and
the second phase adds a VM move from on-prem OpenShift to ARO.

## Goals

- **Phase 1, guided tour:** a VM on ARO, on Dsv6 (Azure Boost) workers, with
  its disk on Azure Disk, and an IP on a Cluster User-Defined Network (CUDN)
  that a VM in a **peered spoke VNet** reaches directly over routes learned
  from Azure Route Server through the BGP Cloud Connector.
- **Phase 2, migration:** move a VM from the Hetzner on-prem OpenShift cluster
  to ARO with MTV, reusing `demo-mtv-migration-multi-cloud`. Its page then
  reports it is running on Azure. Phase 2 is designed later; phase 1 must not
  block it.

## Non-goals

- Performance benchmarking. Dsv6 is chosen as the best-performance setup and
  explained, not measured.
- Live migration. Azure Disk does not support it on ARO. ODF or Azure NetApp
  Files may come in a later version.
- On-prem reachability over VPN or ExpressRoute. The network must leave room
  for it (see Constraints) but it is not built.
- VLANs or Layer 2 into Azure. Azure VNets do not support Layer 2.
- ARO with hosted control planes (ARO HCP), and ARO with managed identities.
  Neither is supported by the BGP Cloud Connector guide.

## Anti-goals

- A demo that only works by putting the cluster into `TechPreviewNoUpgrade`
  without Andy knowing. See Gate 1.
- Copying operator subscriptions or base setup from other demos.
- Infrastructure created by hand, other than the MachineSet exception below.

## Facts this design rests on (checked 2026-11-30)

- OpenShift Virtualization on ARO: standard architecture only, ARO 4.18+,
  Dsv5, Esv5 or Dsv6 (Dsv6 preview, 4.19+) with 8 or more cores. A Dsv6
  MachineSet needs a specific ARO image SKU and version (Microsoft's example
  is `419-v2` / `419.6.20250523`; the 4.22 values must be looked up with
  `az vm image list --offer aro4 --publisher azureopenshift`).
  [Microsoft Learn](https://learn.microsoft.com/en-us/azure/openshift/howto-create-openshift-virtualization)
- Dsv5, Esv5 and Dsv6 are all Azure Boost sizes. Dsv6 adds NVMe disks and
  the MANA NIC. [Azure Boost](https://learn.microsoft.com/en-us/azure/azure-boost/overview)
- Azure Disk is a validated storage option for OpenShift Virtualization on
  ARO, without live migration.
- BGP Cloud Connector on ARO: standard architecture, 4.22+, service principal
  auth, Route Server in the **same VNet** as the cluster, in a `/26`
  `RouteServerSubnet`, cluster SP gets Network Contributor on the Route
  Server. Two labelled router nodes peer with both Route Server IPs (four
  sessions) in the tested setup. Directly routed VMs must run on router nodes and use the CUDN as
  their primary network. Tested by Cloud Experts on ARO 4.22.22 with
  connector 1.1.0.
  [Cloud Experts guide](https://cloud.redhat.com/experts/aro/bgp-cloud-connector/)
- Route Server propagates NVA routes to a peered VNet when that peering has
  "Use the remote virtual network's gateway or Route Server" enabled.
  Deployment takes 30 to 60 minutes.
  [Route Server FAQ](https://learn.microsoft.com/en-us/azure/route-server/route-server-faq)
- The Cloud Experts guide says peered networks "require separate
  route-propagation and security validation". The peered spoke is new ground.

## Gates (stop and ask Andy if they fail)

1. **Tech Preview.** The Cloud Experts guide checks that the cluster feature
   set is `TechPreviewNoUpgrade` and patches `network.operator`
   (`ipForwarding: Global`, `routingViaHost: true`). `TechPreviewNoUpgrade`
   cannot be undone and blocks upgrades, and ARO does not support Tech
   Preview features. Before applying anything, read the OpenShift 4.22 release
   notes and the connector docs to find out whether route advertisements need
   it on 4.22. If they do, stop and ask.
2. **ARO 4.22 availability and Dsv6 quota** in the chosen region
   (`az aro get-versions`, `az vm list-usage`) in the region set by the new
   `aro_location` variable (see Terraform). The cores needed (3 masters
   D8s_v3, 3 default workers, 1 x Dsv6 8-core) must fit.
3. **Peered spoke routing.** If the spoke VM does not learn the CUDN route,
   stop and report before working around it (for example with a UDR).
4. **Internet egress from the CUDN VM.** Upstream OVN-Kubernetes docs
   (`docs/features/bgp-integration/route-advertisements.md`, "OVN SNAT
   behavior with BGP Advertisement") say traffic from an advertised network
   leaves the cluster with the pod (VM) IP as source, not the node IP. On
   Azure, Load Balancer outbound rules apply only to a NIC's primary IP
   configuration, and the NAT gateway docs do not say whether forwarded
   traffic from a foreign source IP is translated. So internet access from the
   VM is **unproven** (it worked on ROSA, where cloud-init installs `httpd`).
   Test it first on the cluster, from a CUDN VM: `curl -s https://ipinfo.io/json`.
   If it fails, stop and ask; the first option to propose is a NAT gateway on
   the worker subnet in Terraform. Until it passes, nothing in the demo may
   depend on egress from the VM.

## Approaches considered

1. **Extend the `aro/` module behind a toggle, Dsv6 workers as a committed
   MachineSet. (Chosen.)** Keeps the single shared Terraform state. The
   MachineSet is the only way to set the Dsv6 image SKU, and ARO has no
   Terraform resource for extra worker pools.
2. **Make the default `worker_profile` Dsv6.** All in Terraform, but
   `worker_profile` cannot set the preview image SKU, and changing it later
   recreates the cluster. Rejected.
3. **Separate Terraform root for the demo network.** Breaks the repo's
   single-state pattern, and Route Server must sit in the cluster VNet anyway.
   Rejected.

Andy picked approach 1, a shared connector base folder, and MTV as phase 2.

## Design

### Terraform (`andys-demo-cluster-tf`)

- **Region no longer hardcoded (Andy's decision).** `aro/main.tf` sets the
  resource group to `location = "West Europe"` and ignores the module's
  existing `location` variable (default `westeurope`). Use `var.location`
  there, add a root `aro_location` variable (default `westeurope`, so
  existing presets keep their region) and pass it to `module "aro"`. Every
  ARO resource already takes its location from the resource group. A plan
  against an existing ARO cluster must show no replacement of the resource
  group or cluster.
- `aro/` gains a `deploy_virt` toggle (default false). When true it adds:
  - `RouteServerSubnet` (`/26`) in the cluster VNet, from free space outside
    `10.0.0.0/23` and `10.0.2.0/23`.
  - Azure Route Server (Standard public IP, as Azure requires) in that subnet.
  - Network Contributor for the cluster service principal, scoped to the
    Route Server only.
  - A spoke VNet with a non-overlapping range, peered both ways with the
    cluster VNet. The spoke side has "use remote Route Server" enabled, the
    hub side allows gateway transit.
  - A small Linux test VM in the spoke (no public IP if Bastion-free access
    works through `az vm run-command`; otherwise a public IP locked to the
    presenter's IP by NSG). Builder's call, recorded in the README.
  - Outputs: Route Server name and resource group, spoke VM name and IP.
- Leave the address plan room for a later `GatewaySubnet` (VPN phase).
- New preset `virt_aro.tfvars`: `create_aro = true`, others false,
  `deploy_virt = true`, an ARO 4.22.x version confirmed by Gate 2.
- Route Server takes 30 to 60 minutes; the README says so.

### Shared connector base (`bgp-cloud-connector/`)

- Move the operator install out of `demo-bgp-on-rosa/operator.yaml` into a
  new top-level `bgp-cloud-connector/` folder (Namespace, OperatorGroup,
  Subscription), with a README covering AWS and Azure.
- The AWS-only `ROLEARN` env stays in the ROSA demo (kustomize patch or a
  separate step). `demo-bgp-on-rosa` lists the new folder as a prerequisite.
- Namespace: keep `openshift-bgp-cloud-connector` (what ROSA uses). The Cloud
  Experts guide uses `bgp-cloud-connector`; check the Cloud Credential
  Operator still copies the Azure secret into the chosen namespace.
- Changing `demo-bgp-on-rosa` means it must be re-tested on ROSA at the end
  of this work (see Testing).

### Demo folder (`demo-bgp-on-aro/`)

Named to match `demo-bgp-on-rosa` (Andy's decision), so readers find the AWS
and Azure versions side by side.

Prerequisites: the ARO cluster from `virt_aro.tfvars`, `openshift-virt/`,
`bgp-cloud-connector/`.

Contents (glue only):

- `virt-machineset.yaml`: Dsv6 8-core (`Standard_D8s_v6` unless quota says
  otherwise), **1 replica** (Andy's decision, matching the single metal node in
  `demo-bgp-on-rosa`: one node peering with both Route Server IPs gives two
  BGP sessions; no redundancy, which is fine for a demo), labelled
  `bgp_router: "true"` (the ROSA demo's label) and
  as virt nodes. The README explains why this one resource is not Terraform.
  Whether to taint it (as the OSD demo does) is the builder's call; the
  router nodes must still accept the FRR and connector pods.
- `hyperconverged` placement: pin VM workloads to the Dsv6 nodes, as
  `demo-openshift-virt-on-osd` does. Follow how `openshift-virt/` expects
  overrides.
- Storage: use the cluster's Azure Disk CSI class (Premium SSD, or Premium
  SSD v2 if the class exists and the region supports it); set the
  StorageProfile so VM disks are block mode where supported.
- `bgp-cloud-configuration.yaml`: `platform` Azure, Route Server resource
  group and name from Terraform outputs, `localASN` 64512, router node
  selector.
- Namespace **`mtv-demo`**, created with both CUDN labels at creation time
  (the labels cannot be added later), and a `BGPRouting` that selects it,
  with a prefix that overlaps nothing (cluster VNet, spoke VNet, pod and
  service CIDRs, and the Hetzner networks). Phase 2 migrates into this
  namespace, so the moved VM lands on the routed network (Andy's decision).
  `demo-mtv-migration-multi-cloud/common/namespace.yaml` is unlabelled, so
  ARO needs its own labelled namespace file here, with a comment next to both
  copies saying why they differ.
- VMs on the CUDN use the `l2bridge` binding, not `masquerade`: the connector
  docs (`docs/kubevirt-testing.md`) say masquerade drops inbound traffic on
  UDN interfaces.
- A VM on the CUDN, on a router node, root disk on Azure Disk, serving a
  small page. Reuse the `where-am-i` VM idea from
  `demo-mtv-migration-multi-cloud` if it fits. Its cloud detection calls
  `ipinfo.io`, which depends on Gate 4.
- README: plain-English opening paragraph; steps in `oc`, `az`, `curl`,
  `jq` only; a Boost explainer (why Dsv6, NVMe, MANA, preview status); the
  tour; verify steps ending at "the spoke VM curls the VM's CUDN IP and gets
  the page, and the VM sees the spoke VM's real source IP"; Clean Up; a
  Tested line.
- `CLAUDE.md` for lessons found while building.

### Other files touched

- `openshift-virt/README.md` still says OpenShift Virtualization does not yet
  work on ARO. Update it to point at this demo for ARO (Dsv5/Esv5/Dsv6, no
  metal pool needed).

### Phase 2 (outline only)

ARO becomes a second MTV destination for the Hetzner source. The VM lands
in the labelled `mtv-demo` namespace on the CUDN, so after the move the spoke
VM reaches it at its routed IP. Glue: MTV on ARO from `mtv/`, a provider, a
NetworkMap to the CUDN (the connector's `docs/test-mtv-cudn.md` covers this),
a plan, and an Azure branch in the page's network detection. Designed after
phase 1 is tested.

## Left to the builder

- Exact CIDRs, names, VM sizes within the constraints above.
- Spoke VM access method.
- Taints on the Dsv6 pool.
- Kustomize layout of the shared connector folder.

## Testing (repo rules apply)

End to end on a real ARO cluster before commit: Terraform apply from the
preset, every README step as written, ending at the spoke VM reaching the VM
over its CUDN IP. Then Clean Up as written.

**Final step, required (Andy's decision): re-test `demo-bgp-on-rosa` on a
ROSA cluster** once the ARO work is done, following its README as written
from the new shared `bgp-cloud-connector/` prerequisite, to prove the move of
the operator install and the Terraform changes did not break it. Bringing up
a ROSA cluster for this uses its own tfvars preset in a separate targeted
run (never mixed with the ARO preset), and needs Andy's go-ahead because the
presets set the other `create_*` flags to false.
