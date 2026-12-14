# Andys Demo cluster

This is not a demo: it is the Terraform that builds the clusters the demos run
on. One root module with a single shared state can create Red Hat OpenShift
Service on AWS (ROSA), Azure Red Hat OpenShift (ARO), ARO with hosted control
planes and Red Hat OpenShift Dedicated (OSD) on Google Cloud, each from its own
`*.tfvars` preset, with optional machine pools for GPUs, LokiStack, Graviton or
bare-metal virtualization. Because every cluster comes from code, it can be torn
down and rebuilt the same way each time. The README also covers the provider
quirks this runs into, such as GPU capacity checks and the ARO HCP pull secret.

If you want to skip these questions, the variables in question are:

### Required variables

```
# For ROSA/OSD
$RHCS_TOKEN

# For ARO
TF_VAR_subscription_id
```

`TF_VAR_tags` is optional (it defaults to `{}`). Set it only if your AWS
account's tag policy requires tags on new resources.

### Credentials for a ROSA-only build

The root module configures every provider, even for products a preset does
not build, so a ROSA-only plan still needs the following.

- **`RHCS_TOKEN` must be an offline token.** Get it from
  <https://console.redhat.com/openshift/token>. The access token from
  `ocm token` or `rosa token` expires in about 15 minutes, before the cluster
  create finishes. The token that `rosa login` stores is not an offline token
  either, so `rosa whoami` working does not mean `RHCS_TOKEN` is set.
- **`OSDGOOGLE_TOKEN`:** the OSD on Google Cloud provider needs a token even
  when `create_osd = false`. The same offline token works.
- **An Azure CLI login:** the `azurerm` and `azuread` providers fetch a token
  when configured, even when `create_aro` and `create_aro_hcp` are false, so
  `az login` must work and `TF_VAR_subscription_id` must be a subscription
  that `az account list` shows. A placeholder ID is rejected. With no Azure
  cluster in the preset, the provider registers no resource providers and
  creates nothing in that subscription.
- **AWS:** check `aws sts get-caller-identity` before planning. The preset's
  `aws_region` is used for the cluster, so ad hoc `aws` and `rosa` commands
  need `--region` if your CLI default differs.

Load the tokens without putting them in your shell history:

```bash
read -rs RHCS_TOKEN && export RHCS_TOKEN   # paste the offline token, then Enter
export OSDGOOGLE_TOKEN="$RHCS_TOKEN"
az login
export TF_VAR_subscription_id=$(az account show --query id -o tsv)
aws sts get-caller-identity
```

### Cluster name length

ROSA HCP caps machine pool names at 15 characters. Pools are named
`<cluster>-gpu`, `<cluster>-ai`, `<cluster>-loki`, `<cluster>-arm` and
`<cluster>-virt` when that fits, and just `gpu`, `ai`, `loki`, `arm` or
`virt` when it does not. Override a preset's name with
`-var rosa_cluster_name=<name>` rather than editing the preset, since the
presets carry the maintainer's cluster names.

### Optional variables

```
$TF_VAR_cluster_name
$TF_VAR_aws_region (ROSA)
$TF_VAR_location (ARO)
$TF_VAR_domain (ARO)
$TF_VAR_deploy_lokistack_machine_pool
$TF_VAR_deploy_graviton_machine_pool (only for ROSA)
$TF_VAR_deploy_ai_machine_pool
$TF_VAR_deploy_virt_machine_pool (only for ROSA)
```

### Logging in to a new ROSA cluster

Terraform creates no identity provider. Create an htpasswd admin, keeping its
generated password out of your terminal and process list, and use a
per-cluster kubeconfig so your other contexts are untouched:

```bash
CLUSTER=<name>
( umask 077; rosa create admin --cluster "$CLUSTER" > ~/"$CLUSTER"-admin.txt )
export KUBECONFIG=~/.kube/"$CLUSTER"
API=$(rosa describe cluster -c "$CLUSTER" -o json | jq -r '.api.url')
grep -o -- '--password [^ ]*' ~/"$CLUSTER"-admin.txt | cut -d' ' -f2 \
  | oc login "$API" -u cluster-admin
```

Access can take a few minutes to activate. Until then the login returns 401.

### ROSA HCP with zero egress

`zero_egress_rosa.tfvars` builds a private ROSA HCP cluster with no outbound
internet path (Red Hat calls this egress zero). Red Hat images come from an ECR
mirror in the cluster's region over VPC endpoints, so the cluster runs without
any public egress allowlist:

```bash
terraform plan -var-file=zero_egress_rosa.tfvars -target=module.rosa \
  -var rosa_cluster_name=<name> -out=tfplan
terraform apply tfplan
```

What `rosa_zero_egress = true` changes (all in `rosa/`, and nothing for other
presets):

- No NAT gateway in the VPC (`vpc.tf`).
- Interface endpoints for ECR (API and Docker), STS and SSM, and a gateway
  endpoint for S3, which holds the ECR image layers (`zero-egress.tf`).
- The account roles are created before the cluster, with
  `AmazonEC2ContainerRegistryReadOnly` attached to the worker role, which is
  the order Red Hat documents.
- The cluster gets the `zero_egress` property.
- An SSM bastion with a Squid proxy: the way in (below).

It needs `create_vpc = true` and `private_cluster = true`; a check stops the
plan otherwise. A public cluster does not work with zero egress: the nodes
cannot reach the public API or ingress load balancer without NAT, and inside
the VPC the OAuth server name does not resolve, so the console never starts
and the cluster never reports Available (tested on 2026-12-14). The add-on
pools (AI, LokiStack, BGP and the others) download images or models from the
internet, so the preset leaves them off.

#### Reaching the private cluster

The bastion has no public IP and no inbound rules; you reach it with AWS SSM
Session Manager (install the
[Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)).
Forward its proxy port to your laptop, and keep this running in its own
terminal:

```bash
aws ssm start-session --region <aws_region> \
  --target "$(terraform output -raw zero_egress_bastion_id)" \
  --document-name AWS-StartPortForwardingSession \
  --parameters portNumber=3128,localPortNumber=3128
```

Then create the admin as usual (the `rosa` CLI talks to OpenShift Cluster
Manager on the internet, so run it without the proxy), and log in through the
proxy. `--proxy-url` stores the proxy in the kubeconfig for this cluster only,
so later `oc` commands use it without any environment variable:

```bash
CLUSTER=<name>
( umask 077; rosa create admin --cluster "$CLUSTER" > ~/"$CLUSTER"-admin.txt )
export KUBECONFIG=~/.kube/"$CLUSTER"
API=$(rosa describe cluster -c "$CLUSTER" -o json | jq -r '.api.url')
grep -o -- '--password [^ ]*' ~/"$CLUSTER"-admin.txt | cut -d' ' -f2 \
  | HTTPS_PROXY=http://localhost:3128 oc login "$API" -u cluster-admin
oc config set-cluster "$(oc config view --minify -o jsonpath='{.clusters[0].name}')" \
  --proxy-url=http://localhost:3128
oc get nodes
rm ~/"$CLUSTER"-admin.txt   # once the login works
```

Access can take a few minutes to activate; until then the login returns 401.

For the console, point a browser at the same proxy, for example a separate
Chrome profile started with `--proxy-server=http://localhost:3128`.

Tested on 2026-12-14 (eu-west-2, three AZs, OpenShift 4.22.12): 69
resources in 17 minutes. Nodes Ready and the cluster version Available; no
NAT gateway and no default route in the private route tables; `quay.io` and
`www.google.com` unreachable from a node and from the bastion; login, the
OAuth server and the console reached through the SSM port-forward; the
OpenShift GitOps operator installed from the Red Hat catalog in under a minute
(images from the ECR mirror) and Argo CD became Available.

### GPU clusters: check capacity before you apply

**Before setting `deploy_ai_machine_pool = true`, run the capacity scripts in
[`scripts/`](scripts/).** A GPU instance type is not offered in every
availability zone, and quota is not uniform across regions. Terraform does not
discover this for you: the machine pool API rejects the pool outright rather
than picking another zone, and the apply fails partway through with the rest
of the resources already created:

```
Error: Cannot create machine pool
Machine type 'g5.4xlarge' is not supported in availability zone
'eu-west-2c' for region 'eu-west-2'
```

```bash
cd scripts
./test-gpu-capacity-aws.sh eu-west-2 g5.4xlarge      # AWS: launches a real instance per AZ
./test-gpu-capacity-azure.sh westeurope Standard_NC40ads_H100_v5   # Azure: SKU/quota query
```

Feed the result back into two variables:

- `ai_gpu_instance_type`: a type the region actually offers.
- `ai_gpu_subnet_index`: the index into the VPC's private subnets, which
  selects the AZ. In `eu-west-2` index 0 is `eu-west-2a`, 1 is `eu-west-2b`
  and 2 is `eu-west-2c`. Confirm the mapping for your own cluster, since it
  depends on the subnet order the VPC module produced:

```bash
terraform state show 'module.rosa[0].module.vpc[0].aws_subnet.private[1]' | grep availability_zone
```

Note that `deploy_ai_machine_pool` creates **two** pools, not one: the GPU
pool and a separate `m5.4xlarge` RHOAI worker pool. Budget for both. It also
creates an S3 bucket and an IAM user with a long-lived access key for RHOAI.
The secret key is stored in the Terraform state in plain text, so treat the
state file as a secret.

See [`scripts/README.md`](scripts/README.md) for the full usage.

### Changing a GPU machine pool's instance type or subnet

Both `instance_type` and `subnet_id` are **immutable** on a ROSA HCP machine
pool, but the RHCS provider does not mark them as requiring replacement. It
plans an in-place update that the API then rejects:

```
Error: Attribute value cannot be changed
Attribute aws_node_pool.subnet_id, cannot be changed from
"subnet-0f09..." to "subnet-0275..."
```

Force the replacement instead:

```bash
terraform apply -var-file=<your>.tfvars \
  -replace='module.rosa[0].module.rosa-rhoai-machine-pool[0].module.rosa-ai-machine-pool-gpu-pool.rhcs_hcp_machine_pool.machine_pool'
```

That still fails on the first attempt. ROSA will not reuse a node pool name
until the old node has drained **and** its EC2 instance has terminated, even
though the node pool already returns 404 from the API:

```
A NodePool with name 'poc-andyr1-gpu' is being deleted from cluster '...'.
Please retry the operation again later.
```

Wait for the node to disappear from `oc get nodes` and the instance to reach
`terminated`, then apply again. It took about 15 minutes.

Two things to settle **before** starting, because the destroy happens first
and is not reversible if the old type has no capacity:

- Check capacity for the *new* type with `scripts/test-gpu-capacity-aws.sh`,
  and check it for the old type too if you might want to go back.
- A GPU instance is not offered in every AZ, and EBS is zone-bound. Moving
  the pool to another AZ strands any PVC in the old one. Model weights have
  to be downloaded again into a new volume.

### GCP API prerequisites (OSD on GCP)

The following APIs must be enabled in the GCP project before creating an OSD cluster:

```
gcloud services enable \
  deploymentmanager.googleapis.com \
  networksecurity.googleapis.com \
  orgpolicy.googleapis.com \
  iap.googleapis.com \
  --project=<your-gcp-project-id>
```

### OSD on GCP: two-phase apply

The OSD module uses the `osd-wif-gcp` module to provision GCP-side WIF (Workload Identity Federation) resources. Because the module's `for_each` keys depend on the OCM blueprint (which is only available after the WIF config is created), a two-phase apply is required:

```bash
# Phase 1: Create the WIF config in OCM
terraform apply -var-file=<your>.tfvars -target='module.osd[0].osdgoogle_wif_config.wif'

# Phase 2: Create GCP IAM resources and the cluster
terraform apply -var-file=<your>.tfvars -target='module.osd[0]'
```

Subsequent applies (after the WIF config exists in state) can run without `-target`.

### OSD on GCP: rebuilding soon after a destroy

The WIF config's GCP custom roles are named with a prefix: the cluster name
without dashes, so `poc-andyr2` gives `pocandyr2_*` and each cluster name gets
its own roles. GCP keeps a deleted custom role's ID reserved for about 37
days, so rebuilding a cluster with the same name sooner fails with `You can't
create a role_id ... which has been marked for deletion`. Either use the next
cluster name (`poc-andyr3`), or keep the name and set a prefix in the same
style that has not been used in the last 37 days. Pass the same value to every
later plan of that cluster: a different value changes the WIF config of the
running cluster:

```bash
terraform apply -var-file=<your>.tfvars -var osd_role_prefix=pocandyr2b \
  -target='module.osd[0].osdgoogle_wif_config.wif'
```

`osd_role_prefix` takes 1 to 16 letters or digits.

The `openshift_version` field on the WIF config is important: it tells OCM to return a version-specific IAM permissions blueprint. Without it, the generic blueprint may be missing permissions required by the installer (e.g. `compute.diskTypes.get`).

### ARO HCP post-install: global pull secret

After the ARO HCP cluster is created, you must add a global pull secret for operator content and Red Hat registry access. Follow the steps at:
https://learn.microsoft.com/en-us/azure/openshift/how-to-add-pull-secrets

### ARO HCP: node pool deletions

ARO HCP node pool deletions can be extremely slow (20-90+ minutes). If you need to tear down an ARO HCP cluster quickly, delete the Azure resource group directly rather than waiting for terraform to delete individual node pools:

```bash
az group delete --name <resource-group-name> --yes --no-wait
```

Then remove the resources from terraform state.

## Usage:

```
terraform init
terraform apply
```
