# Multi-cluster Terraform

This Terraform builds several ROSA HCP clusters for one demo: a blue-green
pair joined by a transit gateway, or clusters in two regions. Each cluster is
built by the shared [`andys-demo-cluster-tf/rosa`](../../andys-demo-cluster-tf/rosa)
module, so it gets the same VPC, IAM, OIDC and cluster setup (and the same
fixes) as the single-cluster presets. It has its own state, with one Terraform
workspace per demo, so it never touches the clusters of
`andys-demo-cluster-tf`.

Tested: 2026-12-15, ROSA HCP 4.22.12. `blue-green.tfvars`: both clusters,
the transit gateway and the connected security groups (104 resources, 18
minutes), logins, the private link check from the blue-green README, and an
IRSA role assumed from a pod. `multi-region.tfvars`: both clusters (95
resources, 19 minutes) and logins, with `-var secondary_region=eu-west-3`
because eu-central-1 was at its VPC limit in the test account. Both torn down
with the destroy below.

## Prerequisites

The same as [andys-demo-cluster-tf](../../andys-demo-cluster-tf): Terraform,
the AWS CLI logged in to the account, the `rosa` CLI logged in to the Red Hat
account the clusters will belong to (`rosa whoami`), and an offline Red Hat
token in `RHCS_TOKEN` (see "Credentials for a ROSA-only build" in its README).

## The demos

| tfvars | Workspace | Builds | Used by |
|:---|:---|:---|:---|
| `blue-green.tfvars` | `blue-green` | Two clusters in one region (`blue`, `green`) and a transit gateway between their VPCs | [rosa-blue-green](../rosa-blue-green) |
| `multi-region.tfvars` | `multi-region` | One cluster in each of two regions | [demo-multi-region-rosa](../../demo-multi-region-rosa) |

## Build

Run these from this folder. Select the demo's workspace first: every demo has
its own state, and a check stops the plan if the tfvars and the workspace do
not match.

```bash
terraform init
terraform workspace select -or-create blue-green
terraform plan -var-file=blue-green.tfvars -out=tfplan
terraform apply tfplan
terraform output clusters
```

A ROSA cluster takes about 20 minutes, and the clusters of a demo build at the
same time.

Each entry in `clusters` sets a cluster's `name` (20 characters at most),
`openshift_version` and `vpc_cidr`, a `/16` that must differ between clusters
that are connected. Optional fields: `private`, `multi_az` (needs
`replicas` of 3 or more), `replicas` (default 2), `secondary_region`, and
`upgrade_acknowledgements_for` for a minor version upgrade. The VPC's subnets,
and the cluster's machine CIDR, come from `vpc_cidr`.

## Log in

Create an admin for each cluster, with one kubeconfig per cluster, as in "Logging in
to a new ROSA cluster" in the
[andys-demo-cluster-tf README](../../andys-demo-cluster-tf/README.md):

```bash
CLUSTER=poc-andyr-blue
( umask 077; rosa create admin --cluster "$CLUSTER" > ~/"$CLUSTER"-admin.txt )
export KUBECONFIG=~/.kube/"$CLUSTER"
grep -o -- '--password [^ ]*' ~/"$CLUSTER"-admin.txt | cut -d' ' -f2 \
  | oc login "$(terraform output -json clusters | jq -r '.blue.api_url')" -u cluster-admin
rm ~/"$CLUSTER"-admin.txt   # once the login works
```

Access can take a few minutes to activate; until then the login returns 401.

## IAM roles for service accounts

`irsa_roles` creates IAM roles that a cluster's service accounts can assume
(see the commented example in `blue-green.tfvars`). `terraform output
irsa_role_arns` lists them; annotate the service account with
`eks.amazonaws.com/role-arn=<arn>`.

## Tear down

```bash
terraform workspace select blue-green
terraform plan -destroy -var-file=blue-green.tfvars -out=tfplan
terraform apply tfplan
```

To remove one cluster, add `-target='module.rosa["green"]'` (or
`module.rosa_secondary["<key>"]` for a secondary-region cluster). The
teardown notes in
[andys-demo-cluster-tf/CLAUDE.md](../../andys-demo-cluster-tf/CLAUDE.md)
apply to every cluster here too: a destroy usually stops on the VPC, held by
the cluster's leftover `<cluster-id>-vpce-private-router` security group.

## Adding a demo

Add a tfvars file with its own `demo` name and a workspace of the same name.
Keep the shared module the one place clusters are defined: add a variable there
(default `null` or off, so the single-cluster presets do not change) rather than
copying cluster code into this folder.
