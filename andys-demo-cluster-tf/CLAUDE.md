# andys-demo-cluster-tf

One root module with a **single shared state** across ROSA, ARO, ARO HCP and
OSD. Each `*.tfvars` file is a preset for one product.

## tfvars

**Never use one product's tfvars while targeting another product's module.**
Each preset sets `create_<other> = false`, so targeting `module.aro_hcp` with
`basic_osd.tfvars` sets that module's count to 0 and destroys the ARO HCP
cluster. `-target` does not protect you: Terraform still evaluates the count
from the tfvars. To change several products at once, run separate applies with
each product's own tfvars, or write a combined tfvars with every `create_*`
that must survive set to `true`.

**Check the tfvars region matches the live cluster before planning.** A preset
with the wrong `aws_region` makes the plan replace the VPC's NAT gateways and
route table associations. Read the plan's destroy/replace lines before every
apply.

**Never switch `rosa_zero_egress` on or off for a live cluster.** It moves the
account roles to a different module address (Terraform destroys and
recreates them), removes or adds the NAT gateway, and zero egress needs
`private_cluster = true`, which ROSA only accepts at creation. Build a new
cluster with `zero_egress_rosa.tfvars` instead.

**Always `-target` a destroy.** `terraform destroy` (or `plan -destroy`)
without `-target=module.<product>` removes everything in the shared state,
every other cluster included.

## GPU machine pools

Before adding a GPU pool or deploying an AI demo, test capacity for the exact
region, AZ and instance type:

```bash
./scripts/test-gpu-capacity-aws.sh <region> <instance-type>
./scripts/test-gpu-capacity-azure.sh <region> <vm-size>
```

An instance type being *offered* in a region is not capacity, and the ROSA
machine pool API rejects a pool outright rather than falling back to another
AZ. `ai_gpu_subnet_index` picks the private subnet, and so the AZ, the pool
lands in: test that AZ, and keep it in the same AZ as any existing model PVC
(EBS volumes are zonal). The AWS script launches a real instance in a temporary
VPC, stops at the first AZ with capacity, and cleans up after itself.

In a multi-AZ cluster `ai_gpu_subnet_index` follows AZ order (0 = `a`,
1 = `b`, 2 = `c`). When the capacity test finds capacity in another AZ, pass
`-var ai_gpu_subnet_index=N` rather than editing the preset. GPU pool size is
`-var ai_gpu_replicas=N` (default 1).

## Creating a ROSA cluster

Never set `RHCS_TOKEN=$(ocm token)` for a cluster create: that is an access
token that expires in about 15 minutes, before the create finishes waiting for
its compute nodes. Use the offline token the credential setup exports. If an
apply fails with `access and refresh tokens are unavailable or expired`, the
cluster may still exist but be tainted in state, and the next apply would
recreate it. Check it in OCM, then `terraform untaint` the
`rhcs_cluster_rosa_hcp` resource before re-planning.

## Logging in to a new ROSA cluster

Terraform creates no identity provider. After apply, run
`rosa create admin --cluster <name>` with its output redirected to a mode-600
temp file, because it prints the generated password. Log in by piping the
password to `oc login -u cluster-admin` on stdin, never with `--password`
(flags show in process listings). Use a per-cluster kubeconfig
(`KUBECONFIG=~/.kube/<cluster>`) so other contexts are untouched. Access takes
a few minutes to activate; until then the login returns 401.

## ROSA HCP teardown

`terraform destroy` removes the cluster (about 30 minutes) but then **hangs on
the VPC**. ROSA creates a `<cluster-id>-vpce-private-router` security group for
its private-router VPC endpoint, deletes the endpoint but not the group, and
the group is not in Terraform state, so AWS refuses to delete the VPC.

Once Terraform is down to only `aws_vpc`:

1. Confirm the cluster is gone in OCM.
2. List what is left in the VPC (security groups, ENIs, VPC endpoints, load
   balancers), read-only.
3. If the only non-default security group is that cluster's
   `-vpce-private-router` group, delete just that group with
   `aws ec2 delete-security-group`. Terraform's retry then finishes the VPC.
   Anything else left in the VPC: stop and ask.
   A cluster built with `deploy_bgp` whose demo cleanup was skipped also
   leaves a Route Server endpoint and peer (see the Cleanup section of
   `demo-bgp-on-rosa/README.md`); the destroy then fails before reaching the
   VPC.
4. If Terraform's VPC retry runs out first, the destroy fails with
   `DependencyViolation` and only the VPC is left in state. Re-run the same
   targeted destroy: the plan should show 1 to destroy (the VPC).

Record the PV volume IDs (`oc get pv`) before destroying, so you can check for
orphaned EBS volumes afterwards.

Two other failures leave part of the cluster's resources in state. In both,
re-plan the same targeted destroy, check it lists only what is left, and apply
it:

- **`Can't poll cluster state`** while waiting for the cluster deletion (seen
  twice in December 2026). Check OCM first: both times the cluster was already
  gone, and the re-plan no longer listed it.
- **`BucketNotEmpty`** on the LokiStack bucket of a cluster built with
  `deploy_lokistack_machine_pool`: the bucket has no `force_destroy`, and S3
  will not delete a bucket that still holds Loki's logs. Emptying it deletes
  data, so ask first; delete every object version and delete marker
  (`aws s3api list-object-versions`, then `aws s3api delete-objects`).
  Empty it once the cluster is gone (when the destroy stops on this error),
  not before: Loki keeps writing until its nodes are deleted, so a bucket
  emptied before the destroy fills up again (seen on 2026-12-11).

## OSD on Google Cloud teardown

Plan and apply the destroy with `-target=module.osd` and every `-var` the
build used (including `osd_role_prefix`, `osd_virt_machine_type` and
`osd_availability_zones`). It took about 10 minutes on 2026-12-14.

Before destroying, delete what keeps GCP disks or snapshots outside the
cluster's own teardown: virtual machines and their snapshots, and the
HyperConverged, which removes the golden image volumes and snapshots. Record
the PV volume handles (`oc get pv`) and the project's disk and snapshot lists
first, to check against afterwards.

After the destroy, list the GCP project for anything named after the cluster,
whatever its infrastructure ID (`<cluster>-<infra-id>-*`), not only the ID of
the cluster just destroyed: instances, disks, snapshots, networks and their
subnets, firewall rules, Cloud Routers, forwarding rules, target proxies,
backend services, health checks, addresses, instance groups, private DNS
zones, buckets, and service accounts with the display name
`<cluster>-wif-*`. On 2026-12-14 a clean destroy left nothing, but the project
still held a whole `poc-andyr2` cluster from a September install that never
finished uninstalling (3 stopped masters, load balancers, DNS zone, network,
registry bucket) and the service accounts of two earlier WIF configs.
Deleting them is destructive: list them, then ask. Delete in dependency order:
forwarding rules, target proxies, backend services, health checks, instance
groups, instances (their boot disks auto-delete), addresses, DNS records and
then the zone, routers, firewall rules, subnets, the network, buckets, and
service accounts last.

## LokiStack (`rosa/modules/lokistack/`)

- The S3 bucket must use `AES256` (SSE-S3), not `aws:kms`. KMS needs extra IAM
  permissions, and Loki fails with "Requests specifying Server Side Encryption
  with AWS KMS managed keys require AWS Signature Version 4".
- The trust policy subject is `system:serviceaccount:openshift-logging:logging-loki`.
  The Loki Operator names the SA `logging-loki`, not `loki`.
- The trust policy audience is `openshift`, not `sts.amazonaws.com`: the Loki
  secret's `audience` field sets the projected token audience.

## ARO (standard architecture)

- **ARO can lag the OpenShift version you need.** `az aro get-versions` lists
  install versions only (4.21.x top on 2026-12-01). Install the newest, then
  upgrade in the cluster on the `fast-4.Y` channel: ARO supports a version
  once it is a `fast` update. 4.21 to 4.22 needs the boot image admin ack
  (`ack-4.21-boot-image-opt-out-in-4.22`). The module ignores
  `cluster_profile` version drift, so the upgrade does not make Terraform
  plan a replacement.
- **The admin kubeconfig has no CA.** `az aro get-admin-kubeconfig` gives no
  `certificate-authority-data`, and the API is signed by the cluster's
  `kube-apiserver-lb-signer`. Take that CA from the API's chain, compare its
  fingerprint from inside Azure (`az vm run-command` on a VM in the VNet),
  then embed it with `oc config set-cluster --certificate-authority`. Never
  skip TLS verification.
- **`virt_aro.tfvars` (demo-bgp-on-aro):** never apply `basic_aro.tfvars` to
  that cluster; it destroys Route Server, the spoke and its VM. If the spoke
  VM has no route to the BGP prefix while the cluster VNet does, the
  hub-to-spoke peering was created before Route Server: recreate both
  peerings with `-replace`.
- **Keep `private_link_service_network_policies_enabled = false` on the
  master subnet.** ARO sets it for its control-plane Private Link service;
  without it in Terraform, any apply after create turns the policies back on.
- **The cluster must depend on its VNet role assignments.** ARO needs Network
  Contributor on the VNet (cluster service principal and ARO resource
  provider) to delete the cluster too. Without the `depends_on`, a destroy
  removed them in parallel, the delete timed out (`polling after Delete:
  context deadline exceeded`) and the cluster was left `Failed`. Recovery:
  recreate both role assignments with a targeted apply, then destroy again.

## ARO HCP

- **Version shapes differ.** `aro_hcp_cluster_version` is an `X.Y` stream
  (`4.22`); `aro_hcp_node_pool_version` is a full `X.Y.Z` (`4.22.13`). Never
  guess a patch version: if only the stream is known, omit the node pool
  version and let the module default apply.
- **Pull secret.** There is no `--pull-secret` at create time, and the global
  `pull-secret` in `openshift-config` is reconciled by the hosted control
  plane. Create an `additional-pull-secret` Secret (type
  `kubernetes.io/dockerconfigjson`) in `kube-system`
  ([Microsoft docs](https://learn.microsoft.com/en-us/azure/openshift/how-to-add-pull-secrets))
  **before installing any operators**, or bundle unpack pods cannot pull from
  `registry.redhat.io`. The `global-pull-secret-syncer` DaemonSet merges it
  onto each node. Recreate any subscriptions that failed before it existed.
- **No OpenShift Groups.** There is no in-cluster OAuth server, so
  `groups.user.openshift.io` stays empty. Group-based access breaks in:
  RHOAI Dashboard `groupsConfig`, MaaS `MaaSAuthPolicy` group rules, GitOps
  RBAC `scopes: '[groups]'`, Dev Spaces `allowGroups`/`denyGroups`, LokiStack
  `adminGroups`, ACS auth provider group rules, and ACM ClusterSet bindings.
  Not affected: Service Mesh, Quay, Pipelines, Serverless, Compliance Operator.
  Plan for Entra ID group claims via OIDC, the Group Sync Operator, or
  per-user policies.
- **NVIDIA driver CrashLoopBackOff** is a kernel/DTK mismatch: see
  `../openshift-ai/CLAUDE.md`.
