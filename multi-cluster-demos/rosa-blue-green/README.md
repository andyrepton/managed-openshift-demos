# ROSA HCP Blue-Green

This demo runs two ROSA HCP clusters side by side in one region, blue and
green, each on its own OpenShift version, with their VPCs joined by an AWS
transit gateway. One cluster can be upgraded while the other keeps serving,
then traffic moves across and the second is upgraded. It is here to show
zero-downtime upgrades on a managed OpenShift service, and clusters that can
reach each other privately. The clusters come from the shared
[multi-cluster Terraform](../terraform).

Tested: 2026-12-15, ROSA HCP 4.22.12: building the clusters, the private link
check (blue reached a green node, `401`) and an IRSA role assumed from a pod.
The upgrade steps on a second build the same day: blue from 4.22.12 to 4.22.25
(control plane in about 25 minutes, workers in about 27 more).

## Architecture

```
               Transit gateway (routes between the VPCs)
                 /                                \
  VPC 10.10.0.0/16                          VPC 10.20.0.0/16
  poc-andyr-blue (ROSA HCP 4.22.x)          poc-andyr-green (ROSA HCP 4.22.x)
```

Each cluster has its own VPC with private subnets for the workers and public
subnets for the load balancers, and a NAT gateway. The transit gateway adds a
route in each VPC's private route tables to the other VPC.

## Build the clusters

From [`../terraform`](../terraform), with the prerequisites in its README:

```bash
cd ../terraform
terraform init
terraform workspace select -or-create blue-green
terraform plan -var-file=blue-green.tfvars -out=tfplan
terraform apply tfplan
terraform output clusters
```

Then create an admin and log in to each cluster ("Log in" in that README),
with one kubeconfig per cluster (`~/.kube/poc-andyr-blue`,
`~/.kube/poc-andyr-green`).

## Show the private link between the clusters

The clusters reach each other's nodes over the transit gateway, with no
public internet in between. Take a node address in green, and reach it from a
pod in blue:

```bash
GREEN_NODE=$(KUBECONFIG=~/.kube/poc-andyr-green oc get nodes \
  -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
KUBECONFIG=~/.kube/poc-andyr-blue oc run tgw-check -n default --rm -i --restart=Never \
  --image=registry.access.redhat.com/ubi9/ubi-minimal -- \
  curl -sk -m 10 -o /dev/null -w '%{http_code}\n' "https://${GREEN_NODE}:10250/healthz"
```

It prints `401`: the green node's kubelet answered (and refused the anonymous
request), so the traffic crossed the transit gateway.

## Upgrade one cluster at a time

Terraform upgrades the cluster's control plane. ROSA creates the default
`workers` machine pool itself and Terraform does not manage it, so the workers
are upgraded with the `rosa` CLI afterwards.

1. Check the versions you can move to: `rosa list upgrades -c poc-andyr-blue`.
2. Upgrade blue first. In `blue-green.tfvars`, change blue's
   `openshift_version` only:

   ```hcl
   blue = {
     name              = "poc-andyr-blue"
     openshift_version = "4.22.25"   # upgraded
     vpc_cidr          = "10.10.0.0/16"
   }
   ```

   For a minor version (for example 4.22 to 4.23), also set
   `upgrade_acknowledgements_for = "4.23"` on that cluster.

3. Plan and check that only the blue cluster changes (one cluster
   `updated in-place`, from the old version to the new), then apply:

   ```bash
   terraform plan -var-file=blue-green.tfvars -out=tfplan
   terraform apply tfplan
   ```

   The apply returns at once: it schedules the control plane upgrade, which
   Red Hat starts a few minutes later (on 2026-12-15 it started after about 13
   minutes and finished after about 25). Follow it with:

   ```bash
   rosa describe upgrade -c poc-andyr-blue
   rosa describe cluster -c poc-andyr-blue -o json | jq -r .version.raw_id
   ```

4. When the control plane shows the new version, upgrade the workers (about
   27 minutes for two nodes on 2026-12-15), and check the pool's version:

   ```bash
   rosa upgrade machinepool workers -c poc-andyr-blue --version 4.22.25
   rosa list machinepools -c poc-andyr-blue
   ```

5. Check blue (nodes, workloads, smoke tests), move traffic to it, then do the
   same for green.

If the upgraded cluster has problems, keep traffic on the other one: it is not
touched until you change its version.

## Clean Up

From `../terraform`, in the `blue-green` workspace (see "Tear down" in its
README):

```bash
terraform workspace select blue-green
terraform plan -destroy -var-file=blue-green.tfvars -out=tfplan
terraform apply tfplan
```
