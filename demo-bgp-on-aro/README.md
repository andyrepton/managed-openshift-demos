# BGP Direct Routing and OpenShift Virtualization on ARO

This demo runs an OpenShift Virtualization virtual machine on Azure Red Hat
OpenShift (ARO) and makes it reachable at its own IP address from an ordinary
Azure VM in another, peered VNet, with no NAT, NodePort or load balancer in the
path. The VM runs on an Azure Boost worker (Dsv6, with NVMe disks and the MANA
network adapter), keeps its disk on Azure Disk, and sits on a user-defined
network whose prefix the
[BGP Cloud Connector](https://github.com/openshift/bgp-cloud-connector)
advertises to Azure Route Server, which passes the route to the peered VNet. It
shows VMware customers that their VMs can land on ARO and be addressed like
ordinary hosts on the Azure network. It is the Azure counterpart of
[demo-bgp-on-rosa](../demo-bgp-on-rosa), and the landing place for the ARO
version of [demo-mtv-migration-multi-cloud](../demo-mtv-migration-multi-cloud).
It is a proof of concept for a throwaway cluster.

Tested: 2026-12-02, ARO 4.22.24 (installed as 4.21.22 and upgraded), OpenShift Virtualization 4.22.16, BGP Cloud Connector 1.1.1, one Standard_D8s_v6 router node, West Europe. Steps 4 to 7 and Clean Up (without `terraform destroy`) run as written; the replay hit the OVN-Kubernetes flow race in Troubleshooting, fixed by restarting the node's ovnkube-node pod (by name, not with the label selector shown). Steps 1 to 3 run during the build in an equivalent form: the peering order fix was applied with `-replace` on an existing build rather than a fresh apply, and the upgrade was waited on with a loop rather than `oc wait`.

## Architecture

```
┌─ Cluster VNet 10.0.0.0/22 + 10.0.4.0/24 ─────────────────────────┐
│                                                                  │
│  ┌─ Dsv6 worker (bgp_router=true) ─┐  BGP   ┌─ Azure Route ────┐ │
│  │ FRR, AS 65001                   │◄──────►│ Server, AS 65515 │ │
│  │ VM where-am-i 10.200.0.x        │        │ 10.0.4.4/.5      │ │
│  └─────────────────────────────────┘        └───────┬──────────┘ │
│        ▲ 10.200.0.0/16 via the Dsv6 node            │ programs   │
└────────┼────────────────────────────────────────────┼────────────┘
         │ peering (hub: gateway transit,             │ the route
         │          spoke: use remote Route Server)   ▼
┌─ Spoke VNet 10.1.0.0/16 ─────────────────────────────────────────┐
│  spoke VM 10.1.0.4: curl http://10.200.0.x:8080  ->  the VM page │
└──────────────────────────────────────────────────────────────────┘
```

- **Azure Route Server** lives in the cluster VNet (a connector requirement)
  and learns `10.200.0.0/16` from the router node over BGP.
- **The router node** is the one Dsv6 worker. It also runs the VMs: a VM on the
  routed network is only reachable on a node that peers with Route Server.
- **The spoke VNet** stands in for the customer's existing Azure workloads. Its
  peering uses the cluster VNet's Route Server, so it learns the route too.

### Address ranges

| Range | What |
|:---|:---|
| `10.0.0.0/22` | Cluster VNet: master and worker subnets |
| `10.0.4.0/26` | `RouteServerSubnet` (`10.0.4.64/27` is kept free for a later `GatewaySubnet`) |
| `10.1.0.0/16` | Spoke VNet |
| `10.128.0.0/14`, `172.30.0.0/16` | Cluster pod and service networks |
| `10.200.0.0/16` | The routed network for VMs (`BGPRouting` `routed`) |
| `192.168.50.0/24` | On-premises cluster nodes in [demo-mtv-migration-multi-cloud](../demo-mtv-migration-multi-cloud). Its pod and service networks use the same defaults as ARO's, which is fine because they are not routed between the sites |

The routed prefix must not overlap any of these. The operator does not check
this.

### Why Dsv6

Microsoft supports OpenShift Virtualization on ARO on Dsv5, Esv5 and Dsv6
workers with 8 or more cores
([Microsoft Learn](https://learn.microsoft.com/en-us/azure/openshift/howto-create-openshift-virtualization)).
All three are [Azure Boost](https://learn.microsoft.com/en-us/azure/azure-boost/overview)
sizes, which offload storage and networking to dedicated hardware. Dsv6 is the
newest: its disks are NVMe and its network adapter is MANA. It is **preview**
for OpenShift Virtualization on ARO at the time of writing. Dsv6 is Gen2 and
NVMe only, so its MachineSet sets the Gen2 ARO image that supports NVMe
(`aro_422-v2`).

## Prerequisites

- An Azure subscription with quota for about 50 vCPU in the region, including
  8 vCPU of the `StandardDsv6Family`.
- `az`, `oc`, `terraform`, `jq` and `openssl`.
- [../openshift-virt](../openshift-virt) and
  [../bgp-cloud-connector](../bgp-cloud-connector), followed in the steps
  below.

## Step 1: Deploy the infrastructure

From `andys-demo-cluster-tf/`, with your Azure and Red Hat credentials
exported, apply the `virt_aro.tfvars` preset. Azure requires an SSH key on the
spoke VM, although the demo reaches it with `az vm run-command`:

```bash
export TF_VAR_aro_spoke_vm_ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)"
terraform plan -var-file=virt_aro.tfvars -target=module.aro -out=tfplan.virt-aro
terraform apply tfplan.virt-aro
```

Read the plan's destroy lines before applying. This creates the ARO cluster
(about 45 minutes), Azure Route Server (19 minutes when this was tested;
Microsoft quotes 30 to 60, in parallel with the cluster), the
role assignment the connector needs on Route Server, the spoke VNet and its
peerings, and the spoke VM.

**Never apply `basic_aro.tfvars` to this cluster.** It sets
`aro_deploy_virt = false` and destroys Route Server, the spoke and its VM.

Note the outputs and check Route Server and the peering:

```bash
RG=$(terraform output -raw aro_route_server_resource_group)
RS=$(terraform output -raw aro_route_server_name)
SPOKE_VM=$(terraform output -raw aro_spoke_vm_name)
az network routeserver show -g "$RG" -n "$RS" \
  --query '{ips:virtualRouterIps,asn:virtualRouterAsn,state:provisioningState}'
az network vnet peering list -g "$RG" --vnet-name "${RS%-route-server}-spoke-vnet" \
  --query '[].{name:name,state:peeringState,useRemote:useRemoteGateways}' -o table
```

Route Server shows two IPs, ASN `65515` and `Succeeded`. The spoke peering is
`Connected` with `useRemote` `True`.

## Step 2: Log in

The Terraform module gives the cluster a custom domain, so its API
certificate is signed by the cluster's own CA, and the admin kubeconfig does
not include it. Fetch the admin kubeconfig (it holds an admin client
certificate, so keep it private), take the CA from the API, and check its
fingerprint from inside Azure (the spoke VM) before trusting it:

```bash
CLUSTER=${RG%-rg}        # the module names the resource group <cluster>-rg
API=$(az aro show -g "$RG" -n "$CLUSTER" --query apiserverProfile.url -o tsv | sed 's#https://##; s#/$##')
export KUBECONFIG=~/.kube/$CLUSTER
(umask 077; az aro get-admin-kubeconfig -g "$RG" -n "$CLUSTER" -f "$KUBECONFIG")

echo | openssl s_client -showcerts -connect "$API" -servername "${API%:*}" 2>/dev/null \
  | awk '/BEGIN CERT/{n++} n==2' | sed -n '/BEGIN CERT/,/END CERT/p' > ~/.kube/$CLUSTER-api-ca.crt
openssl x509 -in ~/.kube/$CLUSTER-api-ca.crt -noout -subject -fingerprint -sha256

az vm run-command invoke -g "$RG" -n "$SPOKE_VM" --command-id RunShellScript \
  --scripts "echo | openssl s_client -showcerts -connect $API -servername ${API%:*} 2>/dev/null | awk '/BEGIN CERT/{n++} n==2' | sed -n '/BEGIN CERT/,/END CERT/p' | openssl x509 -noout -fingerprint -sha256" \
  --query 'value[0].message' -o tsv | grep Fingerprint
```

The subject is `kube-apiserver-lb-signer` and both fingerprints match. Then
trust it and check access:

```bash
oc config set-cluster "$(oc config view -o jsonpath='{.clusters[0].name}')" \
  --certificate-authority=$HOME/.kube/$CLUSTER-api-ca.crt --embed-certs=true
oc whoami
oc get clusterversion
```

`oc whoami` prints `system:admin`.

## Step 3: Upgrade to 4.22

The BGP Cloud Connector needs ARO 4.22 or later, and ARO cannot install 4.22
yet (`az aro get-versions` tops out at 4.21.x; the ARO release calendar lists
4.22 install as "Coming soon"). ARO supports a version as soon as it is an
update in the `fast` channel, so upgrade in the cluster. The Terraform module
ignores version drift, so the next apply does not plan a replacement.

Wait for the post-install rollout to finish first:

```bash
oc wait mcp --all --for=condition=Updated --timeout=40m
```

The 4.21 to 4.22 update is held behind an admin acknowledgement: 4.22 turns on
boot image management on Azure, which keeps MachineSet boot images up to date,
unless the cluster opts out. This demo accepts OpenShift's new default:

```bash
oc patch cm admin-acks -n openshift-config --type merge \
  -p '{"data":{"ack-4.21-boot-image-opt-out-in-4.22":"true"}}'
oc adm upgrade channel fast-4.22
oc adm upgrade
```

Pick the newest recommended 4.22 release (4.22.24 when this was tested) and
start the update. It takes about 75 minutes:

```bash
TARGET=4.22.24
oc adm upgrade --to $TARGET
for i in $(seq 1 60); do
  [ "$(oc get clusterversion version -o jsonpath='{.status.history[0].version} {.status.history[0].state}')" = "$TARGET Completed" ] && break
  sleep 120
done
oc wait mcp --all --for=condition=Updated --timeout=60m
oc get clusterversion
```

The loop waits for the cluster's newest history entry to be the target
version and `Completed`, for up to two hours. Waiting on the `Progressing`
condition instead can pass before the upgrade has started. The cluster then
reports `Cluster version is 4.22.24`.

## Step 4: OpenShift Virtualization on a Dsv6 node

Install OpenShift Virtualization by following
[../openshift-virt](../openshift-virt) (its ARO notes cover the verify step).
Then run the rest of this demo from this folder.

Add the Dsv6 worker. The MachineSet takes the cluster-specific values from an
existing worker MachineSet:

```bash
MS=$(oc get machineset -n openshift-machine-api -o name | grep -- '-worker-' | head -1)
P='{.spec.template.spec.providerSpec.value'
INFRA_ID=$(oc get infrastructure cluster -o jsonpath='{.status.infrastructureName}')
CLUSTER_RG=$(oc get "$MS" -n openshift-machine-api -o jsonpath="$P.resourceGroup}")
NETWORK_RG=$(oc get "$MS" -n openshift-machine-api -o jsonpath="$P.networkResourceGroup}")
VNET=$(oc get "$MS" -n openshift-machine-api -o jsonpath="$P.vnet}")
LOCATION=$(oc get "$MS" -n openshift-machine-api -o jsonpath="$P.location}")
ZONE=$(oc get "$MS" -n openshift-machine-api -o jsonpath="$P.zone}")
sed -e "s/INFRA_ID_REPLACE_ME/$INFRA_ID/g" -e "s/CLUSTER_RG_REPLACE_ME/$CLUSTER_RG/" \
    -e "s/NETWORK_RG_REPLACE_ME/$NETWORK_RG/" -e "s/VNET_REPLACE_ME/$VNET/" \
    -e "s/LOCATION_REPLACE_ME/$LOCATION/" -e "s/ZONE_REPLACE_ME/$ZONE/" \
    virt-machineset.yaml | oc apply -f -
```

The Dsv6 node goes in the same zone as that worker. If the region has no Dsv6
capacity there, the Machine stays in `Provisioning` with an Azure error in
`oc get machine -n openshift-machine-api -o wide`; pick another worker
MachineSet (another zone) for `MS` and apply again.

Pin VMs to it. Every ARO worker offers KVM (Azure nested virtualization), so
without this VMs could land on the unsupported D4s_v3 workers:

```bash
oc patch hyperconverged kubevirt-hyperconverged -n openshift-cnv \
  --type merge --patch-file hyperconverged-placement.yaml
```

Wait for the node (about 5 minutes) and for OpenShift Virtualization to settle:

```bash
for i in $(seq 1 40); do
  oc get nodes -l bgp_router=true --no-headers 2>/dev/null | grep -q ' Ready ' && break
  sleep 15
done
oc wait hyperconverged/kubevirt-hyperconverged -n openshift-cnv --for=condition=Available --timeout=15m
oc get nodes -l bgp_router=true -L node.kubernetes.io/instance-type
```

Check the Azure Boost hardware: the disk is NVMe and the network driver is
`mana`:

```bash
NODE=$(oc get nodes -l bgp_router=true -o jsonpath='{.items[0].metadata.name}')
oc debug node/$NODE -q -- chroot /host sh -c 'lsblk -d -o NAME,TRAN; ethtool -i $(ls /sys/class/net | grep ^enP | head -1) | head -1'
```

## Step 5: BGP Cloud Connector

Install the operator by following
[../bgp-cloud-connector](../bgp-cloud-connector). Then point it at Route
Server (run from this folder, with `RG` and `RS` from Step 1):

```bash
SUB=$(az account show --query id -o tsv)
sed -e "s/SUBSCRIPTION_REPLACE_ME/$SUB/" -e "s/RESOURCE_GROUP_REPLACE_ME/$RG/" \
    -e "s/ROUTE_SERVER_REPLACE_ME/$RS/" bgp-cloud-configuration.yaml | oc apply -f -
oc wait bgpcloudconfiguration cluster --for=jsonpath='{.status.phase}'=Ready --timeout=600s
```

The operator turns on FRR and route advertisements in the cluster network
configuration, asks the Cloud Credential Operator for the cluster service
principal's credentials, adds the router node as a Route Server peer and
turns on IP forwarding on its network interface. Check each part:

```bash
oc get secret bgp-cloud-connector-azure-credentials -n openshift-bgp-cloud-connector
az network routeserver peering list -g "$RG" --routeserver "$RS" \
  --query '[].{name:name,ip:peerIp,asn:peerAsn,state:provisioningState}' -o table
FRR=$(oc get pods -n openshift-frr-k8s --field-selector spec.nodeName=$NODE -o name | grep -v statuscleaner | head -1)
oc exec -n openshift-frr-k8s $FRR -c frr -- vtysh -c 'show bgp summary'
az network nic list -g "$CLUSTER_RG" \
  --query "[?virtualMachine && contains(virtualMachine.id,'$NODE')].{nic:name,ip:ipConfigurations[0].privateIPAddress,ipForwarding:enableIPForwarding}" -o table
```

The secret exists. Route Server has one peer, the router node's IP, with ASN
`65001` and `Succeeded`. FRR shows both Route Server IPs as neighbours with a
received-prefix count (Established), not `Active` or `Connect`. The router
node's network interface has the same IP and `ipForwarding` `True`.

## Step 6: The routed network and the VM

Create the namespace, check its labels, then advertise the network. Order
matters: both labels must be on the namespace when it is created.

```bash
oc apply -f namespace.yaml
oc get ns mtv-demo --show-labels
oc apply -f bgp-routing.yaml
oc wait bgprouting routed --for=condition=Available --timeout=300s
```

The namespace shows `cluster-udn=routed` and
`k8s.ovn.org/primary-user-defined-network=`. Do not hand-write a
`ClusterUserDefinedNetwork`: the operator creates `cluster-udn-routed`.

Route Server learns the prefix, and the spoke VM gets the route:

```bash
PEER=$(az network routeserver peering list -g "$RG" --routeserver "$RS" --query '[0].name' -o tsv)
for i in $(seq 1 30); do
  az network routeserver peering list-learned-routes -g "$RG" --routeserver "$RS" -n "$PEER" \
    --query '*[].network' -o tsv | grep -q 10.200 && break
  sleep 10
done
az network routeserver peering list-learned-routes -g "$RG" --routeserver "$RS" -n "$PEER" \
  --query '*[].{prefix:network,nextHop:nextHop}' -o table
az network nic show-effective-route-table -g "$RG" -n "$SPOKE_VM-nic" \
  --query "value[?contains(addressPrefix[0],'10.200')].{prefix:addressPrefix[0],source:source,nextHop:nextHopIpAddress[0]}" -o table
```

Both show `10.200.0.0/16` with the router node's IP as next hop; the spoke's
source is `VirtualNetworkGateway`.

Check that OVN-Kubernetes on the router node sends traffic for the routed
network arriving from Azure into the cluster network:

```bash
oc debug node/$NODE -q -- chroot /host ovs-ofctl dump-flows br-ex | grep 'nw_dst=10.200.0.0/16'
```

It prints a flow ending in `actions=output:` followed by a port number. If it
prints nothing, see "The spoke cannot reach the VM" in Troubleshooting before
going on.

Create the VM. It is the `where-am-i` VM from
[demo-mtv-migration-multi-cloud](../demo-mtv-migration-multi-cloud), whose
cloud-init this demo shares:

```bash
oc apply -f ../demo-mtv-migration-multi-cloud/source/cloud-init.yaml -f vm.yaml
oc wait vm/where-am-i -n mtv-demo --for=condition=Ready --timeout=15m
oc get vmi where-am-i -n mtv-demo -o jsonpath='node={.status.nodeName} ip={.status.interfaces[0].ipAddress}{"\n"}'
oc get node "$(oc get vmi where-am-i -n mtv-demo -o jsonpath='{.status.nodeName}')" -L bgp_router
```

The VM has an address in `10.200.0.0/16`, and its node shows `true` in the
`BGP_ROUTER` column. On any other node the VM would be unreachable.

## Step 7: The tour

**The VM's disk is an Azure Disk**, Premium SSD, through the cluster's
default storage class:

```bash
oc get pvc where-am-i-rootdisk -n mtv-demo
oc get sc managed-csi -o jsonpath='{.parameters}{"\n"}'
```

**An Azure VM in another VNet reaches it at its own IP:**

```bash
VM_IP=$(oc get vmi where-am-i -n mtv-demo -o jsonpath='{.status.interfaces[0].ipAddress}')
az vm run-command invoke -g "$RG" -n "$SPOKE_VM" --command-id RunShellScript \
  --scripts "for i in \$(seq 1 12); do curl -s -m 5 http://$VM_IP:8080/status && break; sleep 10; done" \
  --query 'value[0].message' -o tsv
```

The retry covers the minute or so between the VM reporting Ready and its page
starting. It is capped: a run command that never finishes blocks every other
run command on that VM until Azure times it out.

It prints the page's status, starting with
`{"title": "Running on Azure", "detail": "Azure Red Hat OpenShift"`, and
ending with `"client": "<spoke VM IP>"`: the address the VM saw the request
come from. Compare it with the spoke VM's own address:

```bash
(cd ../andys-demo-cluster-tf && terraform output -raw aro_spoke_vm_private_ip); echo
```

They are the same (`10.1.0.4`). Nothing in the path translates addresses: the
request leaves the spoke for `10.200.0.x`, Azure sends it to the router node
because of the route Route Server programmed, and OVN-Kubernetes delivers it
to the VM, which answers the spoke's real address directly.

The VM cannot reach the internet (see Known limitations), so the page cannot
ask `ipinfo.io` where it runs. Instead it reads the VM's
`where-am-i/platform: azure` label, which KubeVirt's downward API passes into
the VM as a small disk labelled `podinfo`.

**The spoke can write to the VM's disk too.** Save a phrase on the VM from
the spoke and read it back:

```bash
az vm run-command invoke -g "$RG" -n "$SPOKE_VM" --command-id RunShellScript \
  --scripts "curl -s -m 5 -X POST -d 'phrase=Hello from the spoke VNet' http://$VM_IP:8080/phrase; curl -s -m 5 http://$VM_IP:8080/status" \
  --query 'value[0].message' -o tsv
```

The status ends with `"phrase": "Hello from the spoke VNet"`. The phrase is
stored on the VM's Azure Disk.

In the console, **Virtualization > VirtualMachines > where-am-i** shows the
VM's console, its Azure Disk volume and its routed IP.

## Known limitations

### No internet access from the routed network

Pods and VMs on the routed network reach the VNet and peered VNets, but not
the internet. OVN-Kubernetes does not translate traffic from an advertised
network, so it leaves the router node with its `10.200.x.x` source, and
Azure only translates addresses it assigned to a network interface.

On ROSA, the private subnets send `0.0.0.0/0` to an AWS NAT gateway, which is
a routed hop:

1. A VM's packet leaves the router node with its `10.100.x.x` source. The
   connector turns off source/destination checking so the node may do that.
2. The route table forwards it to the NAT gateway.
3. The NAT gateway translates it whatever its source address.
4. Replies come back to `10.100.x.x` over the route that Route Server
   installed.

On ARO, the worker subnet sends `0.0.0.0/0` to Azure's Internet system route,
and outbound access comes from the cluster's public Load Balancer outbound
rules, applied on each VM's network interface:

1. A VM's packet leaves the router node with its `10.200.x.x` source. The
   connector turns on IP forwarding so the node may do that.
2. There is no NAT gateway to forward it to: it goes straight to Azure's
   outbound path on the node's network interface.
3. Outbound rules translate only the interface's own primary IP
   ([Microsoft Learn](https://learn.microsoft.com/en-us/azure/load-balancer/outbound-rules)),
   so the packet is not translated, and the connection times out.
4. No reply arrives. Route Server's route back is in place, but internet
   traffic never gets far enough to use it.

Traffic to a peered VNet needs no translation, so it works: both ends use
private addresses, and the reply comes back over Route Server's route.

What this changes in the demo:

- The VM disk is imported with `pullMethod: node`: the node pulls the image
  over its own network, because CDI's importer pod in `mtv-demo` cannot reach
  `quay.io`.
- The `where-am-i` page cannot ask `ipinfo.io` where it runs, so it falls
  back to the VM's `where-am-i/platform` label (downward API). Azure's
  instance metadata service (`169.254.169.254`) is no alternative: it does
  not answer from the routed network.

Ways to add internet access later, not built here: a peered egress VNet with
Azure Firewall (or a Linux router that masquerades), and a route table on a
dedicated router node subnet sending `0.0.0.0/0` there. OpenShift has no
supported way to translate this traffic on the node today: Egress IP does not
support Layer 2 networks, and a CUDN's `outboundSNAT` setting exists only for
the no-overlay network mode.

A NAT gateway on the worker subnet does not help either (tested 2026-12-03).
It takes over the subnet's internet egress from ARO's load balancer, and the
node and default-network pods reach the internet through it, but it
translates only the subnet's own addresses: traffic from the routed network
is still dropped.

### One router node

The single Dsv6 node peers with both Route Server endpoints (two BGP
sessions), as the single metal node does on ROSA. Anything that drains it (an
upgrade, a MachineSet change, Azure host maintenance) takes the VM offline
until it is back. With Azure Disk the VM cannot live-migrate.

## Troubleshooting

**The spoke VM has no `10.200` route** although Route Server learned it: the
hub-to-spoke peering was created before Route Server existed. The Terraform
creates it after Route Server; for an older build, recreate both peerings:

```bash
terraform apply -var-file=virt_aro.tfvars -target=module.aro \
  -replace='module.aro[0].azurerm_virtual_network_peering.hub_to_spoke[0]' \
  -replace='module.aro[0].azurerm_virtual_network_peering.spoke_to_hub[0]'
```

**The spoke cannot reach the VM** although every route is in place (the
spoke's next hop for `10.200.0.0/16` is the router node, and the VM answers
from a pod in `mtv-demo`): OVN-Kubernetes on the router node did not install
the `br-ex` flows for the routed network. Its log shows `Failed to set network
cluster_udn_cluster-udn-routed's openflow ports ... failed while waiting on
patch port` from when the network was created, with no retry, and the check
at the end of the routes step prints nothing. Packets from the spoke then loop
between the node and Azure (`tcpdump` on the node shows the same SYN going
`br-ex` In and Out, its MSS shrinking by 42 bytes each lap). In that state the
node also translates the VM's outbound traffic, so the VM briefly has internet
access. Restart OVN-Kubernetes on the router node; its DaemonSet recreates the
pod, and the node's network blips for a few seconds:

```bash
NODE=$(oc get nodes -l bgp_router=true -o jsonpath='{.items[0].metadata.name}')
OVNK=$(oc get pods -n openshift-ovn-kubernetes -l app=ovnkube-node --field-selector spec.nodeName=$NODE -o name)
oc delete -n openshift-ovn-kubernetes $OVNK
for i in $(seq 1 30); do
  oc debug node/$NODE -q -- chroot /host ovs-ofctl dump-flows br-ex 2>/dev/null | grep -q 'nw_dst=10.200.0.0/16' && break
  sleep 10
done
oc debug node/$NODE -q -- chroot /host ovs-ofctl dump-flows br-ex | grep 'nw_dst=10.200.0.0/16'
```

The last command prints the flow. The loop waits for it rather than for the
new pod, because the old pod may still be terminating when a wait starts.

If the page looked itself up while the node was in that state, it shows
"Running somewhere new" with Microsoft as the network. Stop and start the VM
(`runStrategy` `Halted`, then `Always`) to reset it.

**The router node was replaced** (MachineSet scaled, or the node failed): the
operator peers the new node and turns on IP forwarding on its interface, and
the VM restarts there (its disk follows, but it cannot live-migrate). Look up
the new node, then check each part:

```bash
NODE=$(oc get nodes -l bgp_router=true -o jsonpath='{.items[0].metadata.name}')
CLUSTER_RG=$(oc get machineset -n openshift-machine-api -o jsonpath='{.items[0].spec.template.spec.providerSpec.value.resourceGroup}')
az network routeserver peering list -g "$RG" --routeserver "$RS" \
  --query '[].{name:name,ip:peerIp,state:provisioningState}' -o table
az network nic list -g "$CLUSTER_RG" \
  --query "[?virtualMachine && contains(virtualMachine.id,'$NODE')].{ip:ipConfigurations[0].privateIPAddress,ipForwarding:enableIPForwarding}" -o table
oc debug node/$NODE -q -- chroot /host ovs-ofctl dump-flows br-ex | grep 'nw_dst=10.200.0.0/16'
oc get vmi where-am-i -n mtv-demo -o jsonpath='{.status.nodeName}{"\n"}'
oc get machineset -n openshift-machine-api -o jsonpath='{range .items[*]}{.metadata.name} {.spec.template.spec.providerSpec.value.image.sku}{"\n"}{end}' | grep virt-dsv6
```

Route Server lists exactly one peer, with the new node's IP (an old peer left
behind would point at a node that no longer exists). The interface has that IP
and `ipForwarding` `True`, the `br-ex` flow is there (if not, see the entry
above), and the VM runs on the new node. The MachineSet still uses
`aro_422-v2`: with boot image management on, a later update could rewrite it,
and Dsv6 needs a Gen2 image.

**`BGPRouting` is `Degraded` with `NamespaceNotReady`:** the namespace did not
exist, or lacked the labels, when the `BGPRouting` was created. The
`primary-user-defined-network` label cannot be added to an existing namespace.

**The VM has a routed IP but is unreachable:** it is not on the router node,
or its interface uses the `masquerade` binding, which drops inbound traffic
on a primary user-defined network. `vm.yaml` sets the node selector and
`l2bridge`.

**The DataVolume import times out reaching `quay.io`:** the `pullMethod: node`
line is missing (see Known limitations).

## Clean Up

Delete the demo in order. The `BGPRouting` must go before the
`BGPCloudConfiguration`, whose finalizer removes the Route Server peer and
reverts the network configuration:

```bash
INFRA_ID=$(oc get infrastructure cluster -o jsonpath='{.status.infrastructureName}')
oc delete -f vm.yaml
oc delete -f ../demo-mtv-migration-multi-cloud/source/cloud-init.yaml
oc delete -f bgp-routing.yaml
oc delete -f namespace.yaml
oc delete bgpcloudconfiguration cluster --wait=true --timeout=10m
oc delete machineset "$INFRA_ID-virt-dsv6" -n openshift-machine-api
oc patch hyperconverged kubevirt-hyperconverged -n openshift-cnv --type merge \
  -p '{"spec":{"deployment":{"nodePlacements":{"workload":null}}}}'
```

The last command removes the VM placement from Step 4, which would otherwise
point VMs at a label no node carries any more.

Then remove the operator with the steps in
[../bgp-cloud-connector](../bgp-cloud-connector), and the cluster with
Terraform from `andys-demo-cluster-tf/`:

```bash
terraform destroy -var-file=virt_aro.tfvars -target=module.aro
```

## Next: migrating a VM from on-premises

The `mtv-demo` namespace here is the one
[demo-mtv-migration-multi-cloud](../demo-mtv-migration-multi-cloud) migrates
into, so a VM moved from the on-premises cluster to ARO lands on the routed
network and is reachable from the spoke at its routed IP. That migration is not
part of this demo yet.
