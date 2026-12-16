# Stage Script: BGP Direct Routing and OpenShift Virtualization on ARO

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step, troubleshooting and clean up are in the [README](README.md).
Everything here assumes the README's Steps 1 to 7 are done and the tour worked.

Live part: about 4 minutes, 3 without the optional step 4. Each command that
runs on the Azure VM in the spoke takes about 30 seconds, so the script gives
you something to say while it runs. If you are short of time, skip step 4.

The VM is only reachable from Azure networks, not from your laptop or a
public URL: that is the point of the demo. The audience sees it through the
OpenShift console, the Azure portal and the spoke VM's answers.

## The day before

1. Run the README's Steps 1 to 7, including every check.
2. Rehearse the script below once. It changes nothing except the phrase on
   the VM's disk, so there is nothing to reset.

## 15 minutes before you go on

Set the variables, from `andys-demo-cluster-tf/` (the folder that holds the
Terraform state):

```bash
RG=$(terraform output -raw aro_route_server_resource_group)
RS=$(terraform output -raw aro_route_server_name)
SPOKE_VM=$(terraform output -raw aro_spoke_vm_name)
SPOKE_IP=$(terraform output -raw aro_spoke_vm_private_ip)
export KUBECONFIG=~/.kube/${RG%-rg}
cd ../demo-bgp-on-aro
```

Run these and check each result:

```bash
# You are logged in: prints system:admin.
oc whoami

# The VM runs, on the router node: the last column is true.
oc wait vm/where-am-i -n mtv-demo --for=condition=Ready --timeout=5m
VM_IP=$(oc get vmi where-am-i -n mtv-demo -o jsonpath='{.status.interfaces[0].ipAddress}')
NODE=$(oc get vmi where-am-i -n mtv-demo -o jsonpath='{.status.nodeName}')
echo "VM_IP=$VM_IP"
oc get node "$NODE" -L bgp_router

# BGP is up: Ready, and Route Server has one peer, Succeeded.
oc get bgpcloudconfiguration cluster -o jsonpath='{.status.phase}{"\n"}'
az network routeserver peering list -g "$RG" --routeserver "$RS" \
  --query '[].{ip:peerIp,state:provisioningState}' -o table

# The spoke has the route: 10.200.0.0/16, VirtualNetworkGateway.
az network nic show-effective-route-table -g "$RG" -n "$SPOKE_VM-nic" \
  --query "value[?contains(addressPrefix[0],'10.200')].{prefix:addressPrefix[0],source:source,nextHop:nextHopIpAddress[0]}" -o table

# The router node sends that traffic into OpenShift: prints one flow.
oc debug node/$NODE -q -- chroot /host ovs-ofctl dump-flows br-ex | grep 'nw_dst=10.200.0.0/16'

# The spoke reaches the page: "Running on Azure", and client is the spoke's IP.
az vm run-command invoke -g "$RG" -n "$SPOKE_VM" --command-id RunShellScript \
  --scripts "curl -s -m 5 http://$VM_IP:8080/status | tr ',' '\n'" --query 'value[0].message' -o tsv
```

If the flow check prints nothing, or the last command shows no page, see the
README's [Troubleshooting](README.md#troubleshooting) now, not on stage.

Also check:

* You are logged in to the OpenShift console and the Azure portal in the
  browser, and neither session will expire during the talk.
* Nothing else is using a run command on the spoke VM: Azure runs one at a
  time per VM, so a stuck one blocks the demo.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | OpenShift console, **Virtualization > VirtualMachines > where-am-i** (project `mtv-demo`), **Overview** | Running, its node, its IP in `10.200.0.0/16` |
| 2 | Azure portal, the Route Server (`$RS`), **Peers** | One peer: the router node, ASN 65001 |
| 3 | Azure portal, the spoke VM's network interface (`$SPOKE_VM-nic`), **Effective routes** | `10.200.0.0/16`, next hop type **Virtual network gateway** |
| 4 | Terminal in `demo-bgp-on-aro`, with the variables set | |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. A VM that landed on ARO (tab 1, about 1 minute)

Show the VM's overview: status, node and IP.

> "This is a virtual machine running on Azure Red Hat OpenShift, with
> OpenShift Virtualization. If you are moving off VMware, this is where your
> VMs land: the same kind of VM, managed with the same tools as your
> containers."

Point at the node and the disk:

* It runs on a `Standard_D8s_v6` worker: an Azure Boost machine, with NVMe
  disks and the MANA network adapter, the fastest family Microsoft supports
  for OpenShift Virtualization on ARO.
* Its disk (**Disks** tab) is an ordinary Azure Disk, Premium SSD, created by
  OpenShift's storage class.

Point at the IP:

> "And its address, 10.200 something, is not a pod address hidden behind a
> load balancer. It is a real address on the Azure network."

### 2. How the network knows (tabs 2 and 3, about 1 minute)

Tab 2:

> "OpenShift tells Azure about that network itself. The BGP Cloud Connector
> peers the VM's node with Azure Route Server, a managed Azure service, and
> announces the VM network over BGP. No static routes, no tickets to the
> network team."

Tab 3:

> "Route Server passes the route on, here into a different VNet that is
> peered with the cluster's. This is a plain Azure VM's network interface:
> it knows 10.200.0.0/16 lives behind OpenShift."

### 3. The reveal (tab 4, about 1 minute)

Run, and talk over the 30 seconds it takes:

```bash
az vm run-command invoke -g "$RG" -n "$SPOKE_VM" --command-id RunShellScript \
  --scripts "curl -s -m 5 http://$VM_IP:8080/status | tr ',' '\n'" --query 'value[0].message' -o tsv
```

> "I'm asking the Azure VM in the other VNet to open the VM's web page at its
> own address. No load balancer, no NAT, no ingress."

When it prints, point at two lines:

* `"title": "Running on Azure"`: the VM's page answered.
* `"client": "10.1.0.4"` (the same as `echo $SPOKE_IP`): the VM saw the
  request come from the Azure VM's real address. Nothing in between
  translated it.

> "Both ends see each other's real addresses, exactly as they would on your
> own network today."

### 4. Optional: write to the VM's disk from Azure (tab 4, about 1 minute)

Skip this step if you are short of time: the reveal in step 3 is the point of
the demo.

Ask the audience for a short phrase, without quotes. Put it in a variable and
save it on the VM from the spoke:

```bash
PHRASE='the phrase from the audience'
az vm run-command invoke -g "$RG" -n "$SPOKE_VM" --command-id RunShellScript \
  --scripts "curl -s -m 5 --data-urlencode 'phrase=$PHRASE' http://$VM_IP:8080/phrase; curl -s -m 5 http://$VM_IP:8080/status | tr ',' '\n'" \
  --query 'value[0].message' -o tsv
```

> "That phrase came from an Azure VM, crossed into OpenShift, and is now on
> the VM's own Azure Disk."

The output ends with `"phrase": "<the phrase>"`.

## Questions you may get

| Question | Answer |
|:---|:---|
| Can the VM reach the internet? | Not in this setup. Its traffic keeps its real address, and Azure only translates addresses it assigned to a network card. Adding an egress VNet with Azure Firewall fixes that, and is how most Azure landing zones work already. See the README's Known limitations. |
| What about live migration? | Not with Azure Disk. ODF or Azure NetApp Files supports it on ARO. |
| Why not VLANs, as on VMware? | Azure VNets are Layer 3 only: Microsoft does not support VLANs in a VNet. BGP is how you give VMs routable addresses there. |
| Can on-premises reach the VM? | Yes, with a VPN or ExpressRoute gateway and Route Server's branch-to-branch setting. Not built in this demo. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| A run command errors with "Run command extension execution is in progress" | Another run command is still running on the spoke VM. Move on to tabs 2 and 3 and explain what the command would show |
| The reveal prints nothing | The page did not answer within 5 seconds. Show tab 3's route and explain; afterwards check the README's [Troubleshooting](README.md#troubleshooting) ("The spoke cannot reach the VM") |
| `"title": "Running somewhere new"` with Microsoft as the network | The OVN flow race from the README's Troubleshooting happened after your checks. The routing still worked; point at the client address |
| The VM is not running | Start it from tab 1 (**Actions > Start**) and take questions for a minute |

## After the talk

Nothing to reset. Run the README's [Clean Up](README.md#clean-up) if this was
the last run.
