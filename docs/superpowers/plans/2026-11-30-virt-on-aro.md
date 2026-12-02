# BGP and OpenShift Virtualization on ARO Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A `demo-bgp-on-aro` demo: an OpenShift Virtualization VM on Dsv6 (Azure Boost) workers on ARO, disk on Azure Disk, on a CUDN that a VM in a peered spoke VNet reaches directly over routes from Azure Route Server and the BGP Cloud Connector.

**Architecture:** Terraform (`andys-demo-cluster-tf/aro`, behind a `deploy_virt` toggle) builds the ARO 4.22 cluster, Route Server, spoke VNet, peering and spoke test VM. In-cluster glue lives in `demo-bgp-on-aro/` (Dsv6 MachineSet, HyperConverged placement, connector config, namespace, BGPRouting, VM). The connector operator install moves to a shared `bgp-cloud-connector/` folder used by both the ROSA and ARO demos.

**Tech Stack:** Terraform (azurerm, azuread), ARO 4.22 (standard architecture, service principal), OpenShift Virtualization, BGP Cloud Connector 1.1.x, Azure Route Server, `oc`, `az`, `curl`, `jq`, `virtctl`.

**Spec:** `docs/superpowers/specs/2026-11-30-virt-on-aro-design.md`

## Global Constraints

- Every rule in the root `CLAUDE.md` applies. In particular: no em dashes anywhere (files, commits, PR); ask before any delete, overwrite or destroying apply; no secrets in tracked files; stage explicit paths only; never push to `main`.
- ARO standard architecture only, 4.22.x (exact patch confirmed in Task 1), service principal auth. Not ARO HCP.
- Virt and router workers: Dsv6, 8 or more cores (`Standard_D8s_v6` unless Task 1 quota says otherwise), 1 replica (Andy's decision, matching the single metal node on ROSA; no router redundancy).
- Router node label: `bgp_router: "true"` (same as `demo-bgp-on-rosa`, so readers see one convention).
- Connector namespace: `openshift-bgp-cloud-connector`. `localASN: 64512` (Route Server is 65515).
- `RouteServerSubnet` is `/26`, in the cluster VNet. Spoke peering: "use remote Route Server" on the spoke side, gateway transit on the hub side.
- Demo namespace `mtv-demo`, created with `cluster-udn: <network>` and `k8s.ovn.org/primary-user-defined-network: <network>` labels at creation.
- VMs on the CUDN use `l2bridge` binding and run on router nodes.
- Storage: Azure Disk only. No live migration in this version.
- Terraform: source the credential folder's `tf-setup.sh` first; one tfvars preset per run, never mixed; `-target=module.aro` with `virt_aro.tfvars` only.
- Gates 1 to 4 in the spec: on failure, stop and ask Andy. Do not work around them.
- README steps: `oc`, `az`, `curl`, `jq`, plain shell only; secrets via `read -rs` and stdin.

## Review Focus

1. **VM lands on a non-router node** (or the nodeSelector is dropped): it gets a CUDN IP but is unreachable. Expect the VM spec to pin `bgp_router: "true"`, and the README verify step to check the VMI's node carries the label (Task 6).
2. **`mtv-demo` created without the CUDN labels** (for example from `demo-mtv-migration-multi-cloud/common/namespace.yaml` first): the VM silently lands on the pod network. Expect the README to verify both labels before creating the VM (Task 6).
3. **CUDN prefix overlaps the cluster VNet, spoke VNet, pod/service CIDRs or Hetzner ranges:** routes install but traffic misroutes. Expect one table of every range in the README and a check against Hetzner's (Task 6).
4. **Re-running Terraform with `basic_aro.tfvars`** on the virt cluster (`deploy_virt = false`) plans to destroy Route Server, spoke and test VM. Expect a warning in the README and in `andys-demo-cluster-tf/CLAUDE.md` (Task 2, Task 7).
5. **A router node is replaced** (MachineSet scale or node failure): the connector must re-peer the new node, and its NIC must get IP forwarding. Expect a README troubleshooting entry with the verify commands; running a replacement is optional and needs Andy's go-ahead because it deletes a Machine (Task 7).

---

### Task 1: Gate checks before any change

No files. Results go into the PR description and README Tested line later.

- [ ] **Step 1: Gate 1, Tech Preview.** Read the OpenShift 4.22 release notes (Technology Preview features table) and the connector repo's docs (`/tmp/virt-aro-research/bgp-cloud-connector/docs`, re-clone if gone) for whether route advertisements / FRR need `TechPreviewNoUpgrade` on 4.22, and whether `ipForwarding: Global` and `routingViaHost: true` are required on ARO. docs.redhat.com blocks automated fetches: if the release notes cannot be read, ask Andy to open them.
  Pass: documented as GA or not requiring the feature set. Otherwise stop and ask.
- [ ] **Step 2: Gate 2, versions and quota.** With Azure creds loaded:
  `az aro get-versions --location westeurope -o table` lists a 4.22.x;
  `az vm list-usage --location westeurope -o table | grep -i -E "DSv6|Total Regional"` shows room for 1 x 8 cores Dsv6 plus the cluster (3 x D8s_v3 masters, 3 x D4s_v3 workers).
  If West Europe fails, pick a region that passes and ask Andy before using it.
- [ ] **Step 3: Dsv6 image SKU for 4.22.** `az vm image list --architecture x64 -o table --all --offer aro4 --publisher azureopenshift | grep 422` and record the `sku` and `version` for Task 5.
- [ ] **Step 4: Report** the three results to Andy before Task 2.

### Task 2: Terraform: region variable, virt toggle, preset

**Files:**
- Modify: `andys-demo-cluster-tf/aro/main.tf` (resource group location)
- Modify: `andys-demo-cluster-tf/aro/variables.tf` (add `deploy_virt`, spoke and VM vars)
- Create: `andys-demo-cluster-tf/aro/virt.tf` (all `deploy_virt` resources)
- Create: `andys-demo-cluster-tf/aro/outputs.tf`
- Modify: `andys-demo-cluster-tf/main.tf` (`module "aro"`: pass `location`, `deploy_virt`)
- Modify: `andys-demo-cluster-tf/variables.tf` (add `aro_location`, `aro_deploy_virt`)
- Modify: `andys-demo-cluster-tf/outputs.tf` (ARO virt outputs)
- Create: `andys-demo-cluster-tf/virt_aro.tfvars`

**Interfaces:**
- Produces (root outputs, empty string when not created): `aro_route_server_name`, `aro_route_server_resource_group`, `aro_spoke_vm_name`, `aro_spoke_vm_private_ip`, `aro_resource_group`.
- Root vars: `aro_location` (string, default `"westeurope"`), `aro_deploy_virt` (bool, default `false`). Module vars: `location` (existing), `deploy_virt` (bool, default `false`), `spoke_address_space` (default `["10.1.0.0/16"]`), `spoke_vm_admin_ssh_public_key` (string, from an env var, never in tfvars).

- [ ] **Step 1: Region.** Set `azurerm_resource_group.aro.location = var.location`; add `aro_location`; pass `location = var.aro_location` in `module "aro"`.
- [ ] **Step 2: Virt resources in `aro/virt.tf`,** all with `count = var.deploy_virt ? 1 : 0`:
  `RouteServerSubnet` `10.0.4.0/26`; Standard static public IP; `azurerm_route_server` (`sku = "Standard"`, `branch_to_branch_traffic_enabled = false`); `azurerm_role_assignment` Network Contributor for `azuread_service_principal.aro.object_id` scoped to the Route Server; spoke VNet `10.1.0.0/16` with subnet `10.1.0.0/24`; two `azurerm_virtual_network_peering` (hub: `allow_gateway_transit = true`; spoke: `use_remote_gateways = true`, `depends_on` the Route Server); a `Standard_B2s` Ubuntu VM in the spoke with no public IP, SSH key from the variable. Leave `10.0.5.0/27` unused for a later `GatewaySubnet` (comment says so).
  Access to the spoke VM in the README uses `az vm run-command invoke`, which needs no public IP.
- [ ] **Step 3: Preset `virt_aro.tfvars`:** `create_aro = true`, `create_rosa = false`, `create_aro_hcp = false`, `create_osd = false`, `aro_deploy_virt = true`, `aro_openshift_version = "<4.22.x from Task 1>"`, `aro_location = "westeurope"` (or Task 1's region). Comment at top: applying `basic_aro.tfvars` to this cluster destroys the Route Server, spoke and test VM.
- [ ] **Step 4: Validate.** `terraform -chdir=andys-demo-cluster-tf fmt -check && terraform -chdir=andys-demo-cluster-tf validate`. Expected: no output from fmt, `Success!`.
- [ ] **Step 5: Plan.** `terraform -chdir=andys-demo-cluster-tf plan -var-file=virt_aro.tfvars -target=module.aro -out=tfplan.virt-aro`.
  Expected: only creates, resource group in the chosen region, no destroys. Show Andy the summary line and ask before applying (it creates billable resources).
- [ ] **Step 6: Apply** after Andy's yes: `terraform -chdir=andys-demo-cluster-tf apply tfplan.virt-aro`. Expect 40 to 60+ minutes (cluster, then Route Server).
- [ ] **Step 7: Verify in Azure.** `az network routeserver show -g <rg> -n <name> --query '{ips:virtualRouterIps,asn:virtualRouterAsn,state:provisioningState}'` gives two IPs, ASN 65515, `Succeeded`. `az network vnet peering list -g <rg> --vnet-name <spoke> -o table` shows `Connected` with `UseRemoteGateways True`.
- [ ] **Step 8: Log in** to the cluster (kubeadmin via `az aro list-credentials`, password piped through stdin, kubeconfig under `~/.kube/`) and confirm `oc get clusterversion` shows 4.22.x.
- [ ] **Step 9: Commit** the Terraform files only (tested by a real apply):
  `git add andys-demo-cluster-tf/aro/main.tf andys-demo-cluster-tf/aro/variables.tf andys-demo-cluster-tf/aro/virt.tf andys-demo-cluster-tf/aro/outputs.tf andys-demo-cluster-tf/main.tf andys-demo-cluster-tf/variables.tf andys-demo-cluster-tf/outputs.tf andys-demo-cluster-tf/virt_aro.tfvars`
  Message: `Add an ARO virt preset with Route Server and a peered spoke VNet, and stop hardcoding the ARO region`.

### Task 3: Shared `bgp-cloud-connector/` folder

**Files:**
- Create: `bgp-cloud-connector/operator.yaml` (Namespace, OperatorGroup, Subscription; no env)
- Create: `bgp-cloud-connector/README.md`
- Modify (overwrite, Andy approves first): `demo-bgp-on-rosa/operator.yaml` keeps only the Subscription, same name and namespace as the base, plus `config.env` `ROLEARN`. The ROSA README applies it after the base. Its header comment says it overrides the base Subscription to add the AWS role, and why.
- Modify: `demo-bgp-on-rosa/README.md` (prerequisite link, Step 2 commands, fix the missing Step 3 numbering)

**Interfaces:**
- Produces: `bgp-cloud-connector/operator.yaml`, Subscription `bgp-cloud-connector` in `openshift-bgp-cloud-connector`, channel `stable`, source `redhat-operators`, `installPlanApproval: Automatic`.

- [ ] **Step 1: Write `bgp-cloud-connector/operator.yaml`** from `demo-bgp-on-rosa/operator.yaml` minus the `config.env` block.
- [ ] **Step 2: README** with the plain-English opening paragraph; install: `oc apply -f operator.yaml`, wait loop for CSV `Succeeded`; platform notes: ROSA adds `ROLEARN` (link to `demo-bgp-on-rosa`), ARO needs nothing (the Cloud Credential Operator copies the cluster service principal secret into the namespace). Tested line filled in Task 6.
- [ ] **Step 3: ROSA demo edits** as listed in Files. Andy approves overwriting `demo-bgp-on-rosa/operator.yaml` before it is changed.
- [ ] **Step 4: Verify on ARO.** `oc apply -f bgp-cloud-connector/operator.yaml`, then CSV `Succeeded` and `oc get secret -n openshift-bgp-cloud-connector` shows the Azure credentials secret. Compare its `azure_client_id` (decoded, not printed in full to chat) with `az aro show ... --query servicePrincipalProfile.clientId`.
  If no secret appears in this namespace, stop: the namespace choice in the spec is wrong.
- [ ] **Step 5: No commit yet.** The ROSA half is tested in Task 8; commit both together then.

### Task 4: OpenShift Virtualization and Dsv6 router nodes

**Files:**
- Create: `demo-bgp-on-aro/virt-machineset.yaml`
- Create: `demo-bgp-on-aro/hyperconverged-placement.yaml` (merge patch for `kubevirt-hyperconverged`)
- Modify: `openshift-virt/README.md:21` (ARO is supported: Dsv5/Esv5/Dsv6, no metal pool, see `demo-bgp-on-aro`)

**Interfaces:**
- Produces: one Ready node labelled `bgp_router: "true"` (and template label so replacements get it); HyperConverged `workloads` placement selecting `bgp_router: "true"`.

- [ ] **Step 1: MachineSet.** Copy an existing worker MachineSet's `providerSpec` from the live cluster (`oc get machineset -n openshift-machine-api -o yaml`), as a template with `CLUSTER_ID_REPLACE_ME`, `ZONE_REPLACE_ME` placeholders the README fills with `oc` + `sed`. Set `vmSize: Standard_D8s_v6`, `image.sku` and `image.version` from Task 1 Step 3, `replicas: 1`, template label `bgp_router: "true"`, comment that it is the one non-Terraform resource and why. No taint (FRR and connector pods must run there; keeps it simple).
- [ ] **Step 2: Install OpenShift Virtualization** following `openshift-virt/README.md` exactly. Stop and ask on any step that conflicts with ARO.
- [ ] **Step 3: Apply** the MachineSet and the HyperConverged patch. Verify: `oc get nodes -l bgp_router=true` lists 1 `Ready`; `oc debug node/<n> -- chroot /host lsblk -d -o NAME,TRAN` shows `nvme`; `oc get hyperconverged kubevirt-hyperconverged -n openshift-cnv -o jsonpath='{.status.conditions[?(@.type=="Available")].status}'` is `True`.
- [ ] **Step 4: Storage.** `oc get sc` and `oc get storageprofile`: confirm the default Azure Disk class gives `Block` / `RWO` for VM disks. If it does not, add `demo-bgp-on-aro/storageprofile.yaml` setting `claimPropertySets` to `Block`/`ReadWriteOnce`.

### Task 5: Connector configuration and Gate 1 on the live cluster

**Files:**
- Create: `demo-bgp-on-aro/bgp-cloud-configuration.yaml`

- [ ] **Step 1: Live Gate 1 check.** `oc get featuregate cluster -o jsonpath='{.spec.featureSet}'` (expected empty), `oc get crd routeadvertisements.k8s.ovn.org` and `oc get network.operator cluster -o yaml` (current `additionalRoutingCapabilities`, `routeAdvertisements`, `gatewayConfig`). Compare with Task 1 Step 1. If the connector needs the Tech Preview feature set or a `network.operator` change ARO may reconcile away, stop and ask.
- [ ] **Step 2: Write the CR:** name `cluster`, `spec.platform: Azure` (check the field shape in the installed CRD: `oc explain bgpcloudconfiguration.spec`), `azure.resourceGroup: RG_REPLACE_ME`, `azure.routeServerName: RS_REPLACE_ME`, `bgp.localASN: 64512`, router node selector `bgp_router: "true"`.
- [ ] **Step 3: Apply** with values from Terraform outputs via `sed`, then `oc wait bgpcloudconfiguration cluster --for=jsonpath='{.status.phase}'=Ready --timeout=600s` (use whatever Ready signal the installed CRD reports).
- [ ] **Step 4: Verify** the two sessions and IP forwarding: `az network routeserver peering list ... -o table` shows 1 peer `Succeeded`; FRR `show bgp summary` on the router node shows 2 `Established` neighbours (both Route Server IPs); `az network nic show --ids <router-nic> --query enableIpForwarding` is `true`.

### Task 6: Namespace, network, VM, reachability

**Files:**
- Create: `demo-bgp-on-aro/namespace.yaml` (`mtv-demo`, both labels, network `aro-routed`)
- Create: `demo-bgp-on-aro/bgp-routing.yaml` (`aro-routed`, `10.200.0.0/16`)
- Create: `demo-bgp-on-aro/vm.yaml`
- Create: `demo-bgp-on-aro/kustomization.yaml` (comment that no CUDN file is included, as in the ROSA demo)
- Modify: `demo-mtv-migration-multi-cloud/common/namespace.yaml` (comment only: ARO uses its own labelled copy in `demo-bgp-on-aro/namespace.yaml`, and why)

**Interfaces:**
- Produces: VM `where-am-i` in `mtv-demo`, CUDN IP from `10.200.0.0/16`, HTTP page on port 80.

- [ ] **Step 1: Range check.** Confirm `10.200.0.0/16` overlaps none of: `10.0.0.0/16` (cluster VNet), `10.1.0.0/16` (spoke), `10.128.0.0/14` (pods), `172.30.0.0/16` (services), and the Hetzner networks (read from `demo-mtv-migration-multi-cloud` and the Hetzner cluster's `oc get network.config cluster`). Pick another `/16` if any overlap.
- [ ] **Step 2: Apply** `namespace.yaml`, verify `oc get ns mtv-demo --show-labels` shows both labels, then `bgp-routing.yaml`; wait for the BGPRouting Ready condition; `az network routeserver peering list-learned-routes` shows `10.200.0.0/16`.
- [ ] **Step 3: Gate 4, egress.** Before writing the real VM, start a throwaway Fedora containerDisk VM in `mtv-demo` (from `demo-bgp-on-rosa/test-vm.yaml` shape, `bgp_router` selector, l2bridge) and run `virtctl ssh` or console: `curl -s -m 10 https://ipinfo.io/json`. Record pass or fail. On fail, stop and ask (first proposal: NAT gateway on the worker subnet).
- [ ] **Step 4: Write `vm.yaml`:** `where-am-i`, containerDisk Fedora or a DataVolume on the Azure Disk class (DataVolume preferred: the tour shows an Azure Disk), `bgp_router: "true"` selector, l2bridge, cloud-init serving a page with hostname, CUDN IP and "Running on Azure (ARO)". If Gate 4 failed, the page must need no package installs: use `python3 -m http.server` from the Fedora image.
- [ ] **Step 5: Gate 3, reachability from the spoke.** `az vm run-command invoke -g <rg> -n <spoke-vm> --command-id RunShellScript --scripts "curl -s -m 10 http://<vm-ip>/"` returns the page. `az network nic show-effective-route-table` on the spoke VM NIC lists `10.200.0.0/16` from `VirtualNetworkGateway`/BGP. In the VM, the access log shows the spoke VM's private IP as source.
  If the spoke has no route, stop and report (Gate 3).
- [ ] **Step 6: Delete the throwaway VM** from Step 3 (ask first).

### Task 7: README, CLAUDE.md, full replay, Clean Up

**Files:**
- Create: `demo-bgp-on-aro/README.md`
- Create: `demo-bgp-on-aro/CLAUDE.md` (lessons found in Tasks 4 to 6)
- Modify: `andys-demo-cluster-tf/CLAUDE.md` (ARO section: virt preset, do not apply `basic_aro.tfvars` to it, Route Server timing) **after Andy approves the text** (repo rule for CLAUDE.md additions)
- Modify: `bgp-cloud-connector/README.md` (Tested line for ARO)

- [ ] **Step 1: README** structure: title; plain-English paragraph; Tested line; architecture sketch (spoke VM, peering, Route Server, router nodes, CUDN VM); why Dsv6 (Boost, NVMe, MANA, preview status, 8+ cores); range table; Prerequisites (Terraform preset, `openshift-virt`, `bgp-cloud-connector`); steps matching Tasks 4 to 6 in order; the tour (VM console, its Azure Disk PVC, the spoke curl, source IP); troubleshooting (router node replacement verify commands, `NamespaceNotReady`, masquerade binding, `basic_aro.tfvars` warning); Clean Up; phase 2 pointer.
- [ ] **Step 2: Clean Up section** lists `oc delete` for VM, BGPRouting, namespace, BGPCloudConfiguration, MachineSet (stop VMs first, per `openshift-virt/CLAUDE.md`), then the Terraform note. Every command in it is run only with Andy's approval at the time.
- [ ] **Step 3: Full replay.** Follow the README from the top on the live cluster exactly as written, including verify steps, then Clean Up (with approval) and re-apply the demo once more if Clean Up removed demo resources only. Fix the README for anything that fails or is a no-op.
- [ ] **Step 4: Em dash check:** `grep -rn "$(printf '\342\200\224')" demo-bgp-on-aro bgp-cloud-connector andys-demo-cluster-tf/aro docs/superpowers` returns nothing.
- [ ] **Step 5: Commit** the ARO demo, the `openshift-virt` README line, the MTV namespace comment and the spec and plan:
  `git add demo-bgp-on-aro/ openshift-virt/README.md demo-mtv-migration-multi-cloud/common/namespace.yaml docs/superpowers/specs/2026-11-30-virt-on-aro-design.md docs/superpowers/plans/2026-11-30-virt-on-aro.md`
  (plus `andys-demo-cluster-tf/CLAUDE.md` if approved). Message: `Add the BGP and OpenShift Virtualization demo for ARO`.

### Task 8: Re-test `demo-bgp-on-rosa` (required)

- [ ] **Step 1: Ask Andy** to bring up a ROSA cluster with `bgp_rosa.tfvars` in a separate targeted run (`-target=module.rosa`), never mixed with `virt_aro.tfvars`. Confirm the plan shows no destroys of the ARO module first.
- [ ] **Step 2: Follow `demo-bgp-on-rosa/README.md` exactly**, starting from the new `bgp-cloud-connector` prerequisite, through every verify step.
- [ ] **Step 3: Update** the Tested lines in `demo-bgp-on-rosa/README.md` and `bgp-cloud-connector/README.md`.
- [ ] **Step 4: Commit** `git add bgp-cloud-connector/ demo-bgp-on-rosa/operator.yaml demo-bgp-on-rosa/README.md`. Message: `Move the BGP Cloud Connector install into a shared folder for ROSA and ARO`.

### Task 9: Pull request

- [ ] **Step 1:** `git status --short` shows nothing staged by accident (`demo-mtv-migration-multi-cloud/README.draft.md` predates this work and stays untracked).
- [ ] **Step 2:** Push `virt-on-aro` to the `claude` remote and open the PR: what it adds and why, gates and their results, what was tested where, phase 2 as follow-up. No em dashes; end with the attribution line.
