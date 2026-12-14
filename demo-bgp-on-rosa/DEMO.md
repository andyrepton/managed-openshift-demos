# Stage Script: BGP Direct Routing on ROSA HCP

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step, cleanup and the notes are in the [README](README.md).
Everything here assumes the README's Steps 1 to 5 are done, including the
optional Step 4 (OpenShift Virtualization and the two test VMs), and every
check passed.

Live part: about 3 minutes (measured 2026-12-11: the commands take about 10
seconds in all, the rest is talk and switching tabs).

The repo provides no EC2 instance in the VPC, so the README's reachability
test from the VPC has never been run, and it is not in the live part. The
audience sees the routes in the VPC route tables, the BGP session, and the
isolation between the two networks from inside the cluster.

TODO(executor): if an EC2 instance in the cluster's VPC becomes available,
add the README's [Reachability](README.md#reachability) `curl` as the reveal,
and time it.

## The day before

1. The cluster: [andys-demo-cluster-tf](../andys-demo-cluster-tf) with
   `deploy_virt_machine_pool = true` and `deploy_bgp = true` (README Step 1).
   The all-in-one `test_all_rosa.tfvars` preset sets both; `bgp_rosa.tfvars`
   is the single-demo preset.
2. Run the README's Steps 2 to 5, including Step 4 and its wait for each VM's
   page.
3. Rehearse the script below once. It changes nothing, so there is nothing to
   reset.

## 15 minutes before you go on

Export your AWS credentials in the terminal (the account that holds the
cluster), then set the variables from `demo-bgp-on-rosa/` (the Terraform
output comes from the checkout that holds the state):

```bash
RS_ID=$(cd ../andys-demo-cluster-tf && terraform output -raw bgp_route_server_id)
VPC_ID=$(aws ec2 get-route-server-associations --region eu-west-2 --route-server-id "$RS_ID" \
  --query 'RouteServerAssociations[0].VpcId' --output text)
RED=$(oc get vmi -n vms-red vm-red -o jsonpath='{.status.interfaces[0].ipAddress}')
BLUE=$(oc get vmi -n vms-blue vm-blue -o jsonpath='{.status.interfaces[0].ipAddress}')
FRR_POD=$(oc get pods -n openshift-frr-k8s -l app=frr-k8s -o name \
  --field-selector spec.nodeName="$(oc get nodes -l bgp_router=true -o jsonpath='{.items[0].metadata.name}')")
echo "RED=$RED BLUE=$BLUE VPC_ID=$VPC_ID FRR_POD=$FRR_POD"
```

The variables take about 3 seconds. `FRR_POD` must be the `frr-k8s` pod on the
router node: there is one on every node, and only the router node's pod has the
BGP session. Any other prints `Default BGP instance not found` (and still
exits 0).

`eu-west-2` is the region in `bgp-cloud-configuration.yaml` and the README.
Change it in both places if the cluster is elsewhere.

Run these and check each result:

```bash
# You are logged in as a cluster admin.
oc whoami

# The router node is Ready.
oc get nodes -l bgp_router=true

# BGP is up: prints Ready. Both networks: red and blue, Ready.
oc get bgpcloudconfiguration cluster -o jsonpath='{.status.phase}{"\n"}'
oc get bgprouting

# Both VMs are Running.
oc get vmi -n vms-red vm-red
oc get vmi -n vms-blue vm-blue

# Both prefixes are in the BGP table: 10.100.0.0/16 and 10.101.0.0/16,
# each with next hop 0.0.0.0 (announced by this node).
oc exec -n openshift-frr-k8s $FRR_POD -c frr -- vtysh -c "show ip bgp"

# Each private subnet's route table and the public one list both prefixes as
# active, target the router node's network interface (eni-...), origin
# Advertisement. The VPC's main (default) route table stays empty: [].
aws ec2 describe-route-tables --region eu-west-2 --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'RouteTables[*].Routes[?DestinationCidrBlock==`10.100.0.0/16` || DestinationCidrBlock==`10.101.0.0/16`]'

# Each VM's page answers from its own network's client pod.
oc exec -n vms-red client-red -- curl -s --max-time 5 http://$RED
# red network - CUDN cluster-udn-red - 10.100.0.0/16
oc exec -n vms-blue client-blue -- curl -s --max-time 5 http://$BLUE
# blue network - CUDN cluster-udn-blue - 10.101.0.0/16
```

If any check fails, work through the README's Steps 3 to 5 now, not on stage.

Also check:

* You are logged in to the OpenShift console and the AWS console in the
  browser, and neither session will expire during the talk.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | OpenShift console, **Virtualization > VirtualMachines**, all projects | `vm-red` in `vms-red` and `vm-blue` in `vms-blue`, Running |
| 2 | AWS console, **VPC > Route tables**, filtered to the cluster's VPC (`$VPC_ID`), one private subnet's table, **Routes** | `10.100.0.0/16` and `10.101.0.0/16` |
| 3 | Terminal in `demo-bgp-on-rosa`, with the variables set | |

The routes' target is the router node's primary network interface (the CLI
shows `NetworkInterfaceId: eni-...`, `Origin: Advertisement`); on this run it
was the m5.metal node's interface in eu-west-2a.

TODO(executor, console): check how the AWS console labels the target and
origin of these routes in tab 2 (the CLI was checked, the console was not).

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. Two VMs on two networks (tabs 1 and 3)

Show tab 1.

> "These are two virtual machines on ROSA, with OpenShift Virtualization.
> Each sits on its own network, red and blue, and each network has its own
> address range."

```bash
oc get vmi -n vms-red vm-red
oc get vmi -n vms-blue vm-blue
```

Each shows `Running`, its IP (10.100.0.x and 10.101.0.x) and the metal node.

> "Red is in 10.100, blue in 10.101. These are not pod addresses hidden
> behind a load balancer. They are routable addresses on the AWS VPC."

<!-- time: 1 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

### 2. OpenShift tells AWS (tab 3)

```bash
oc get bgprouting
oc exec -n openshift-frr-k8s $FRR_POD -c frr -- vtysh -c "show bgp summary"
```

Both networks `Ready`. The summary shows one neighbor, a Route Server endpoint
(10.0.1.99 on this run, AS 65000), with an `Up/Down` time and `PfxSnt 2`: the
two prefixes sent. `PfxRcd` is 0.

> "The BGP Cloud Connector operator peers the cluster with AWS VPC Route
> Server, a managed AWS service, and announces both networks over BGP. One
> BGPRouting resource per network: that is all you write."

<!-- time: 1 s command (measured 2026-12-11), about 40 s of talk (estimated) -->

### 3. The VPC knows (tab 2, or tab 3)

Show tab 2, or run:

```bash
aws ec2 describe-route-tables --region eu-west-2 --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'RouteTables[*].Routes[?DestinationCidrBlock==`10.100.0.0/16` || DestinationCidrBlock==`10.101.0.0/16`]'
```

> "Route Server pushes both networks into the VPC's subnet route tables. Any
> host in the VPC can reach these VMs at their own addresses: no NAT, no
> NodePort, no load balancer, and no tickets to the network team."

<!-- time: 1 s command (measured 2026-12-11), about 40 s of talk (estimated) -->

### 4. But red cannot reach blue (tab 3)

```bash
oc exec -n vms-red client-red -- curl -s --max-time 5 http://$RED    # succeeds
oc exec -n vms-red client-red -- curl -s --max-time 5 http://$BLUE   # times out
```

The first prints `red network - CUDN cluster-udn-red - 10.100.0.0/16`. The
second prints `command terminated with exit code 28` (curl's timeout) after
about 5 seconds.

> "Both networks are reachable from the VPC, but they cannot reach each
> other. That isolation is OpenShift's default for advertised networks:
> nothing in this demo configures it."

<!-- time: 6 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Can on-premises reach the VMs? | BGP gets the prefixes into the VPC; nothing beyond that follows. With Direct Connect you add static Transit Gateway routes per prefix, Direct Connect gateway allowed prefixes, and a return route in the VPC. Not built in this demo (README Reference architecture). |
| Is this supported on ROSA? | Layer 2 overlay networks advertised over BGP are the supported shape on public clouds. The operator patches the cluster's Network operator config, which is Red Hat managed on ROSA, so the README treats this as a proof of concept on a throwaway cluster. |
| Why not put VMs straight on a VLAN? | Connecting VMs directly to the underlay network is not supported on public clouds, so a localnet network is not an option on ROSA. |
| Is the isolation complete? | Not for services: a LoadBalancer, NodePort or ExternalIP service is reachable from the other network. Don't expose these networks that way if isolation matters. |
| What about failover? | This demo uses one router node. Route Server installs one active route per prefix, so for production use three router nodes across zones. |
| How many networks can I add? | About 100: Route Server allows 100 routes per peer and 100 propagated routes per route table. Each new network is a labelled namespace and one BGPRouting. |
| Can I `virtctl ssh` into the VM? | Not on a primary user-defined network. `ssh` to the routable address from a VPC host works, and so does `virtctl console`. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| A route table shows no CUDN routes | A new Route Server peer takes a minute or two to become available. Show the BGP table from step 2 instead |
| `curl` to the red VM prints nothing | The VM may have restarted and httpd is not up yet (about a minute after boot). Show steps 2 and 3 and explain |
| `show bgp summary` shows the session down | Show the route tables in tab 2 and explain; afterwards check the README's Step 5 |
| `oc exec` says the pod is not found | `FRR_POD` or the client pod changed. Re-run the variable lines from "15 minutes before you go on" |

## After the talk

Nothing to reset. If this was the last run, see the README's
[Cleanup](README.md#cleanup). Its last two commands destroy the whole ROSA
cluster (`-target=module.rosa`), so on a shared cluster such as the
all-in-one test build, stop after the `oc delete` lines and ask before
running the Terraform destroy.
