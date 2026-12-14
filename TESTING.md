# End-to-end test status

Each demo is tested by following its README word for word on a real cluster,
to the end state a user sees. A tested README also carries a `Tested:` line
under its summary. Status values: **passed**, **failed**, **not tested** (with
the reason), **partial** (some steps verified, the rest named in the notes),
**pending** (planned, not run yet).

Test campaign started 2026-11-04: one cluster build at a time.

| Demo | Cluster build | Platform | Status | Date | Notes |
|:---|:---|:---|:---|:---|:---|
| andys-demo-cluster-tf | 1 | ROSA HCP 4.22.12 | passed | 2026-11-04 | Build 1 (`ai_rosa.tfvars`, `-var ai_gpu_replicas=2`): 76 resources, both GPU nodes Ready; later builds add more presets |
| openshift-ai | 1. ROSA AI | ROSA HCP 4.22.12, RHOAI 3.5.2 | passed | 2026-11-04 | Tested from branch prereq-readme-fixes (fix 3) |
| openshift-ai-maas | ROSA AI, 2026-12-10 (eu-north-1) | ROSA HCP 4.22.12, RHOAI 3.5.5 | passed | 2026-12-10 | Second new cluster, from `main`: every setup block and the Verify section run as written, monitoring enabled before any model; consumers on it in the rows below (fixes 66, 70). First tested 2026-12-09 |
| demo-vllm-model-serving | 1. ROSA AI | ROSA HCP 4.22.12, RHOAI 3.5.2 | passed | 2026-11-04 | Devstral serves and answers (fixes 11, 33, 34) |
| demo-claude-via-open-source-models | ROSA AI, 2026-12-10 (eu-north-1) | ROSA HCP 4.22.12, RHOAI 3.5.5 | passed | 2026-12-10 | On `openshift-ai-maas`, both models (two GPUs): subscription Active, Granite and Qwen answer through LiteLLM. Stage prompts and usage dashboard verified on 2026-12-09 (fixes 67, 68). Not tested: Cursor, interactive `/model`, cleanup |
| openshift-devspaces | 1. ROSA AI | ROSA HCP 4.22.12, Dev Spaces 3.31.2 | passed | 2026-11-04 | Workspaces opened in dependent demos (fix 17) |
| openshift-serverless | ROSA all-in-one, 2026-12-11 | ROSA HCP 4.22.12, Serverless 1.37.4 | passed | 2026-12-11 | New README; dropped the `startingCSV` pin and OLM-managed OperatorGroup fields; CSV reached the channel head and Verify passes. A clean install from the new files was not run separately |
| demo-opencode-devspaces | 1. ROSA AI | ROSA HCP 4.22.12, Dev Spaces 3.31.2 | passed | 2026-11-04 | Workspace from the factory URL; all three configs point at Devstral; `opencode run` returns WORKING. Continue and Kilo Code sidebar not yet confirmed |
| demo-object-detection-on-rosa | 1. ROSA AI | ROSA HCP 4.22.12 | passed | 2026-11-04 | Runs on CPU (fixes 10, 15); cleanup not run |
| demo-lightspeed-tuning | ROSA AI, 2026-12-10 (eu-north-1) | ROSA HCP 4.22.12, Lightspeed 2.0.2 | passed | 2026-12-10 | On `openshift-ai-maas`: live tool-call answer as cluster-admin (`pods_list_in_namespace`, correct count) from Granite through MaaS, tokens in the usage metrics (fix 71). Group RBAC and external MCP servers not re-tested |
| demo-maas-on-rosa | ROSA AI, 2026-12-10 (eu-north-1) | ROSA HCP 4.22.12, RHOAI 3.5.5 | passed | 2026-12-10 | On `openshift-ai-maas`: notebook run by a person in an in-cluster workbench (key, model list, chat completion); the workbench ServiceAccount's 540 tokens show in the usage metrics. Simulator notebook not tested |
| demo-custom-udi | 1. ROSA AI | ROSA HCP 4.22.12, Dev Spaces 3.31.2 | passed | 2026-11-04 | Image built (from the local folder: the BuildConfig reads GitHub main, which lacks the fix until pushed); a no-devfile workspace runs on it with Python 3.14.8, Node 24.22.0, .NET 10.0.114; extension check and capabilities ConfigMap published (fixes 35, 39, 40, 44) |
| demo-source2image | 1. ROSA AI | ROSA HCP 4.22.12, Dev Spaces 3.31.2 | passed | 2026-11-04 | Steps 5-6 run inside a real workspace; edit, rebuild and live change confirmed (fixes 19, 20); cleanup not run |
| demo-developer-hub | 1. ROSA AI | ROSA HCP 4.22.12, RHDH 1.10.6 | partial | 2026-11-04 | Install, operator and plugin loader work (fixes 36-38). GitHub sign-in and Catalog skipped: no GitHub App callback for this cluster |
| demo-rhdh-cluster-planner | 1. ROSA AI | ROSA HCP 4.22.12, RHDH 1.10.6 | partial | 2026-11-04 | 219 + 61 tests pass, CLI estimate matches the README, published plugins load (fix 41). Page needs sign-in (skipped); own-image build not tested |
| demo-rhdh-devspaces-self-service | 1. ROSA AI | ROSA HCP 4.22.12, RHDH 1.10.6 | partial | 2026-11-04 | Boundary checks deny and allow as documented, 107 tests pass, published plugins load and pick up the provisioner credential (fixes 42-43). Form needs sign-in (skipped); own-image build not tested |
| demo-semantic-router-claude-code | ROSA AI, 2026-12-10 (eu-north-1) | ROSA HCP 4.22.12, RHOAI 3.5.5 | passed (partly) | 2026-12-10 | On `openshift-ai-maas`, with Red Hat's internal MaaS (`gpt-oss-120b`, LiteLLM-fronted) standing in for the frontier tier. Steps 1-4 and their checks pass; auth 401; easy prompt to `local-qwen`; hard prompt buffered gets 502 (decision 8, upstream issue 1), streamed reaches `frontier-gpt-oss` (its stream repeats `message_delta` and `message_stop`); Claude Code walkthrough steps 2-5 route as the table says. Tier usage: frontier tokens metered under the router's ServiceAccount, local calls counted but no tokens (fix 72). Not tested: a canonical Anthropic frontier model, Step 5 (MaaS-fronted path) |
| logging-operator-lokistack | ROSA AI, 2026-12-10 (eu-north-1) | ROSA HCP 4.22.12, Logging 6.6.3, Loki 6.6.3 | passed | 2026-12-10 | Both operators Succeeded, on the same cluster as the MaaS demos |
| demo-openshift-logging | ROSA AI, 2026-12-10 (eu-north-1) | ROSA HCP 4.22.12, Logging 6.6.3, Loki 6.6.3 | passed | 2026-12-10 | Cluster Observability Operator from `../openshift-ai-maas/operators/` (fix 69); LokiStack Ready, Verify: 35 infrastructure and 1 application log streams. Console Logs view not checked |
| demo-forward-logs-to-aws-cloudwatch | 2. ROSA logging | ROSA HCP 4.22.12, Logging 6.6.2 | passed | 2026-11-04 | Collectors on every node; `<cluster>.infrastructure` and `<cluster>.audit` log groups receive streams via IRSA (fix 45). Cleanup not run |
| demo-forward-metrics-to-aws-cloudwatch | 2. ROSA logging | ROSA HCP 4.22.12, agent 1.300074.1b2005 | passed | 2026-11-05 | Rewritten for IRSA (fixes 50, 51): hosted API server metrics in CloudWatch, dashboard metrics present; Clean Up then clean replay passed. Dashboard graphs not looked at by a person |
| demo-deploy-s3-buckets-with-ack | 2. ROSA logging | ROSA HCP 4.22.12, ACK S3 1.13.1 | passed | 2026-11-05 | Rewritten for IRSA (fixes 49, 51): bucket created in AWS and tagged by the controller; Clean Up deleted it; clean replay passed |
| openshift-service-mesh | ROSA all-in-one, 2026-12-11 | ROSA HCP 4.22.12, Service Mesh 3.5.1, Kiali 2.33.2 | passed | 2026-12-11 | Rewritten for Service Mesh 3. Operators 86 s, IstioCNI Healthy (13/13 nodes), Istio Healthy in 11 s, istiod scraped, Kiali 200. Coexists with OpenShift's Gateway API controller: OpenShift AI MaaS kept working throughout |
| demo-deploying-an-app-with-service-mesh | ROSA all-in-one, 2026-12-11 | ROSA HCP 4.22.12, Service Mesh 3.5.1 | passed | 2026-12-11 | Rewritten for Service Mesh 3 (Bookinfo, labels instead of SMMR/SMM). Pods 29 s, sidecars after restart 9 s, Route 200; strict mTLS: client outside the mesh 200 before, refused (exit 56) after; Thanos shows mutual_tls for every workload (fixes 91-94). Kiali Security view not checked in a browser |
| openshift-gitops | 2. ROSA logging | ROSA HCP 4.22.12, GitOps 1.22.3 | passed | 2026-11-05 | Operator and default Argo CD Available (fix 52). Cleanup not run |
| demo-deploying-segregated-gitops | 2. ROSA logging | ROSA HCP 4.22.12, GitOps 1.22.3 | passed | 2026-11-05 | Both Applications Synced/Healthy; team Argo CD Available and its route answers 200 (fix 53). New Clean Up not run |
| rh-interconnect | 2. ROSA logging | ROSA HCP 4.22.12, Skupper 1.5.0 | passed | 2026-11-05 | Option 1: catalog READY, CSV Succeeded (fix 54). Option 2 (GitOps) and cleanup not run. Upstream 1.5.0, not the supported Service Interconnect 2.x |
| demo-graviton-on-rosa | 2. ROSA logging | ROSA HCP 4.22.12 (m6g.xlarge) | passed | 2026-11-05 | Both builds Complete on their own architecture; each route's page reports amd64 / arm64 (fix 55). Console Import from Git step and cleanup not run |
| openshift-virt | 3. ROSA virtualization | ROSA HCP 4.22.12, CNV 4.22.12 | passed | 2026-11-05 | Operator and HyperConverged Available; only the m5.metal node offers KVM (fix 56). Cleanup not run |
| demo-deploying-a-vm-with-openshift-virt | 3. ROSA virtualization | ROSA HCP 4.22.12, CNV 4.22.12 | passed | 2026-11-05 | New command-line path: Fedora VM Running on the metal node with the guest agent connected, snapshot ready to use (fix 57). Console steps not run by a person |
| mtv | 6. Hetzner to ROSA | Hetzner OpenShift 4.22.12 and ROSA HCP 4.22.12, MTV 2.12.10 | passed | 2026-11-09 | New building block: CSV Succeeded and `host` provider Ready on both clusters. Cleanup not run |
| demo-mtv-migration-multi-cloud | 6. Hetzner to ROSA | Hetzner OpenShift 4.22.12 to ROSA HCP 4.22.12, CNV 4.22.12, MTV 2.12.10 | passed | 2026-11-09 | Rebuilt as an on-premises to ROSA migration (fix 63): setup, warm-up, reset and a warm command-line migration in 122 s with the audience phrase carried across, as the minimal source role. A migration from the console Start button, a second reset and the DEMO.md pre-flight checks. Clean Up run by hand in an equivalent form |
| demo-bgp-on-rosa | 4. ROSA BGP | ROSA HCP 4.22.12, bgp-cloud-connector 1.1.0 | passed | 2026-11-05 | On poc-andyr1 (metal pool replaced for BGP, fix 59): peering up, both prefixes active in the subnet route tables, two-IP layout, red cannot reach blue. Not run: EC2 reachability (no test instance in the repo), cleanup |
| demo-autonode-on-rosa | 5. Own Terraform | ROSA HCP 4.22.12 (poc-andyr1) | passed | 2026-11-05 | Composed on andys-demo-cluster-tf (fixes 60, 62): AutoNode enabled, NodeClass Ready via discovery tags, Spot t3.xlarge launched for the pending pod in ~5.5 min. Scale-down not observed (weekday budget window) |
| rosa-hcp-with-user-add | 5. Own Terraform | ROSA HCP | not tested | 2026-11-05 | Skipped at Andy's request (it builds a separate cluster). Seen from reading: pins `rosa-hcp` module `1.6.2-prerelease.1`, and the admin password is a Terraform variable, so it is stored in state |
| demo-openshift-virt-on-osd | OSD on Google Cloud, 2026-12-14 (europe-west4-c) | OSD (GCP) 4.22.13, OpenShift Virtualization 4.22.18 | passed | 2026-12-14 | Rewritten (fix 100): Terraform metal pool, Hyperdisk class, HyperConverged on `node_type=metal`; Fedora VM from demo-deploying-a-vm-with-openshift-virt boots and snapshots. Built with `osd_role_prefix` (fix 98). Clean Up not run |
| demo-gitlab-duo-on-rosa | | | not tested | | Needs a GitLab Duo licence |
| demo-multi-namespace-log-metrics-forwarding | | | not tested | | Needs a New Relic account |
| demo-multi-region-rosa | | | not tested | | Needs a Route 53 domain and certificates |
| demo-hybrid-acm | | | not tested | | On-premises demos skipped for now |
| demo-hybrid-logging | | | not tested | | On-premises demos skipped for now |
| demo-stretched-layer2-onto-rosa | | | not tested | | On-premises demos skipped for now |
| demo-cross-cluster-live-migration | | | not tested | | On-premises demos skipped for now |

## Full testing run

To test many demos at once, build one cluster with every pool and run
everything that does not depend on something else at the same time. On
2026-12-11 the infra demos waited for the AI demos to finish, and that wasted
hours on the most expensive cluster shape (three GPUs plus a metal node).

### Before the build

Settle everything that needs a person first, in one go:

- `rosa whoami` shows the account the cluster will belong to. On 2026-12-11
  the CLI had switched account and `rosa create admin` returned 403.
- Any keys the demos need (Hugging Face, a frontier MaaS endpoint), and any
  steps that need a browser (Dev Spaces workspaces, notebooks, consoles).
- GPU capacity for the GPU instance type only
  (`andys-demo-cluster-tf/scripts/test-gpu-capacity-aws.sh`). In eu-west-2,
  `g7e.2xlarge` was only offered in 2a and 2c on 2026-12-11. The other pools
  need no capacity test, and a metal instance takes about 20 minutes to start.

### Build

From `andys-demo-cluster-tf/`, with the GPU AZ the capacity test found:

```bash
terraform plan -var-file=test_all_rosa.tfvars \
  -var rosa_cluster_name=<name> -var ai_gpu_subnet_index=<N> -out=tfplan
terraform apply tfplan
```

One apply builds everything: three GPU nodes, the RHOAI, Graviton, LokiStack
and metal pools, BGP, AutoNode and the CloudWatch and ACK IAM roles (115
resources). A ROSA build takes about 20 minutes. Then create an admin and log
in as the Terraform README describes.

### Start everything at once after login

Each line below is independent of the others. Start them all straight after
login, each following its own README, and only wait where a line says so:

| Start | Waits for |
|:---|:---|
| `openshift-ai/` | nothing |
| Every model download (namespace, token secret, PVC and download Job) | nothing; the downloads take minutes, so start them first |
| `openshift-ai-maas/` | the RHOAI operator from `openshift-ai/` |
| Models served through MaaS, then their demos (`demo-claude-via-open-source-models`, `demo-maas-on-rosa`, `demo-semantic-router-claude-code`, `demo-lightspeed-tuning`) | the MaaS gateway, and their own downloads |
| `demo-vllm-model-serving`, then `demo-opencode-devspaces` | `openshift-ai/`; the OpenCode demo also needs `openshift-devspaces/` |
| `demo-object-detection-on-rosa` | nothing (runs on CPU) |
| `openshift-virt/`, then the VM and BGP demos | the metal node |
| `logging-operator-lokistack/` and the logging and CloudWatch demos | nothing |
| `demo-graviton-on-rosa`, `demo-deploy-s3-buckets-with-ack`, `demo-autonode-on-rosa` | nothing |
| `openshift-gitops/` and the GitOps and Source-to-Image demos | nothing |
| `openshift-devspaces/` | nothing |

When an agent runs the tests, give it one dependency group per row, following
the READMEs exactly, with no destructive steps and no commits.

### Teardown

Some demos create AWS resources that Terraform does not own, so tear down in
this order:

1. Record the PV volume IDs (`oc get pv`) to check for orphaned EBS volumes
   afterwards.
2. Run these demos' clean-up steps while the cluster still exists:
   - `demo-bgp-on-rosa`: delete the `BGPCloudConfiguration`, then check that
     no Route Server peers are left (its Cleanup section). A peer left behind
     makes the destroy fail.
   - `demo-deploy-s3-buckets-with-ack`: delete the `Bucket`, so the
     controller deletes the S3 bucket.
   - `demo-autonode-on-rosa`: delete the workload and the NodePool, so
     AutoNode terminates its EC2 instance.
3. Plan and apply the destroy with `-target=module.rosa` and the same
   `-var` overrides as the build. See the ROSA HCP teardown notes in
   `andys-demo-cluster-tf/CLAUDE.md`: the destroy stops on the LokiStack
   bucket (`BucketNotEmpty`; empty it then, not before) and on the
   `-vpce-private-router` security group.
4. Delete what the CloudWatch demos created: the `<cluster>.infrastructure`
   and `<cluster>.audit` log groups, `/aws/containerinsights/<cluster>/prometheus`
   and the `OpenShift-API-Server-<cluster>` dashboard.
5. Check nothing is left: Terraform state, the VPC, S3 buckets, EC2
   instances, the recorded EBS volumes, IAM roles named after the cluster and
   the OIDC provider.

## Fixes found

Every README problem found while testing, and what was done about it. Status:
**fixed** (README changed and the step re-run successfully), **to fix** (found,
not yet changed), **not fixable yet** (with the reason).

| # | Demo | Branch | Problem | Fix | Status |
|:--|:---|:---|:---|:---|:---|
| 1 | demo-claude-via-open-source-models | prereq-readme-fixes | Step 2: the loop waiting for the cert-manager CSV matched RHOAI's CSV, which is copied into every namespace, so `oc wait` still failed with "no matching resources" | Match the cert-manager CSV by name | fixed |
| 2 | demo-claude-via-open-source-models | prereq-readme-fixes | Step 4 creates PostgreSQL before enabling MaaS, but its `maas-db-config` Secret targets `redhat-ai-gateway-infra`, which does not exist until MaaS is enabled | Enable MaaS first, wait for its namespace, then deploy PostgreSQL; MaaS then starts with no restart (verified: maas-api 0 restarts) | fixed |
| 3 | openshift-ai | prereq-readme-fixes | Step 5 creates `redhat-ods-operator` twice (`namespace.yaml` and `subscription.yaml`) | Apply only `subscription.yaml`, which already contains the Namespace (shown by its "unchanged" output); `namespace.yaml` stays for Cleanup | fixed |
| 4 | demo-gitlab-duo-on-rosa | demo-readme-summaries | No model deploy step; `rosa create machinepool` instead of Terraform; model names differ between catalog, InferenceService and Continue config; broken image links | | not fixable yet: needs a GitLab Duo licence to test |
| 5 | demo-multi-namespace-log-metrics-forwarding | demo-readme-summaries | Says Logging 5.8+ but uses the 6.x API; wrong path `user/coo.yaml`; broken line continuations; a Secret in `clf.yaml` overwrites one created in step 2 | | not fixable yet: needs a New Relic account to test |
| 6 | demo-openshift-logging | demo-readme-summaries | Uses the Logging 5.x API, which may not work on current versions | | to fix (cluster build 2) |
| 7 | demo-deploy-s3-buckets-with-ack | demo-readme-summaries | Points to a `./create-demo.sh` that does not exist | | to fix (cluster build 2) |
| 8 | demo-autonode-on-rosa | demo-readme-summaries | README says `OpenShiftEC2NodeClass`, the manifest uses `EC2NodeClass` | | to fix (cluster build 5) |
| 9 | demo-graviton-on-rosa | demo-readme-summaries | Namespace inconsistent (`multiarch-demo` vs `multiarch-demo-proj`) | | to fix (cluster build 2) |
| 10 | demo-object-detection-on-rosa | demo-readme-summaries | Lists OpenShift AI and a GPU as prerequisites, but the steps use neither | Prerequisites now say it runs on CPU with no GPU or OpenShift AI (verified: no GPU request, scheduled on a CPU node) | fixed |
| 11 | demo-vllm-model-serving | demo-readme-summaries | Prerequisites say `HF_TOKEN`, the commands use `HUGGING_FACE_HUB_TOKEN`; the token was passed with `--from-literal` | `read -rs` and stdin | fixed |
| 12 | demo-maas-on-rosa | demo-readme-summaries | Notebooks use `verify=False` and a hardcoded cluster URL; one had saved outputs naming an old cluster | Verify TLS (the ROSA ingress certificate is trusted), require `MAAS_URL`, clear saved outputs | fixed |
| 13 | several | demo-readme-summaries | Personal values left in (cluster prefixes, an email address in tags, presenter domains) | | to fix as each demo is tested |
| 14 | demo-claude-via-open-source-models | prereq-readme-fixes | Step 6 applies `models/hf-token-secret.yaml`, which is gitignored and so missing from any fresh clone | Create the `hf-token` Secret with `read -rs` and stdin; update the models/README file tree | fixed |
| 15 | demo-object-detection-on-rosa | demo-readme-summaries | Verify says to open a web interface; the app has none (`/` returns a status), and the `/predictions` request format was not given | Verify with `curl` on `/status` and a POST of the repo's sample image, piped to `jq` | fixed |
| 16 | demo-claude-via-open-source-models | prereq-readme-fixes | Download estimates were 30-45 min (Granite) and 5-10 min (Qwen); measured 7m56s and 2m49s | Say "about 10 minutes" and "about 3 minutes" | fixed |
| 17 | openshift-devspaces | demo-readme-summaries | Verify says the CheCluster should show Available; the phase is `Active` | Say Active | fixed |
| 18 | demo-claude-via-open-source-models | prereq-readme-fixes | Step 7 passes the OpenShift / ServiceAccount token to curl as a command-line argument | Send it on stdin with `curl -H @-` | fixed |
| 19 | demo-source2image | demo-readme-summaries | Step 6 uses a placeholder, `oc new-app --name demo <image-from-imagestream>` | `oc new-app --name demo --image-stream=demo:latest` | fixed |
| 20 | demo-source2image | demo-readme-summaries | Steps 5-6 run in the Dev Spaces terminal, whose current project is the user's Dev Spaces project, so the build landed outside `s2i-demo` and Cleanup would miss it | Add `oc project s2i-demo` to step 5 (README and during-your-demo.md) | fixed |
| 21 | demo-claude-via-open-source-models | prereq-readme-fixes | Step 8 passes the LiteLLM and MaaS keys to `oc create secret` with `--from-literal`, as command-line arguments | `--from-env-file=<(printf ...)` | fixed |
| 22 | demo-claude-via-open-source-models | both | Step 10 sends the LiteLLM key as a curl argument and pretty-prints with Python | `ask` function using `curl -H @-` and `jq` (on prereq-readme-fixes; the summaries branch keeps only its summary paragraph for this README to avoid a merge conflict) | fixed |
| 23 | demo-claude-via-open-source-models | prereq-readme-fixes | Usage Monitoring check greps the DSCI YAML, which prints the condition types but not reliably their statuses | Print each condition's status with jsonpath | fixed |
| 24 | demo-claude-via-open-source-models | prereq-readme-fixes | "Accessing the Dashboard" says the dashboard flag was enabled in Step 6; it is Step 5 | Say Step 5 | fixed |
| 25 | demo-semantic-router-claude-code | demo-semantic-router-claude-code | Step 4 checks AuthPolicy Enforced immediately after creating it, before it has been enforced (prints nothing) | `oc wait --for=condition=Enforced` | fixed |
| 26 | demo-lightspeed-tuning | demo-readme-summaries | The three OLSConfig files list feature gates as objects (`- name: MCPServer`); Lightspeed operator v2.0.0 rejects them and requires plain strings | List them as strings (`- MCPServer`) | fixed |
| 27 | demo-lightspeed-tuning | demo-readme-summaries | `rbac.yaml` binds `lightspeed-operator-ols-user`, which no longer exists in operator v2.0.0, so users get 403 | Bind `lightspeed-operator-query-access` | fixed |
| 28 | demo-lightspeed-tuning | demo-readme-summaries | The token and MCP credentials went into YAML files, and one `REPLACE_ME` stood for both the endpoint URL and the model | Secrets from stdin; distinct placeholders filled with `sed` at apply time | fixed |
| 29 | demo-maas-on-rosa | demo-readme-summaries | `oss-gpt-demo.ipynb` was malformed (code cells without `outputs`), so strict Jupyter tooling refused it | Add the empty `outputs` field | fixed |
| 30 | demo-maas-on-rosa | demo-readme-summaries | The demo ran on a laptop and got its token from `oc whoami -t`, which does not exist in a workbench | Run in an OpenShift AI workbench, authenticate with its ServiceAccount token, and add that ServiceAccount to the MaaS subscription and auth policy | fixed |
| 31 | demo-maas-on-rosa | demo-readme-summaries | The notebook always used the first listed model, which the key may not be allowed to use (403) | Choose the model with `MAAS_MODEL` | fixed |
| 32 | demo-maas-on-rosa | demo-readme-summaries | Model URLs end in `/`, so the chat URL had `//v1/...` and returned 404 | Strip the trailing slash | fixed |
| 33 | demo-vllm-model-serving | demo-readme-summaries | `oc wait ... pod -l ...` right after creating the InferenceService fails with "no matching resources" | Wait on `inferenceservice/devstral` instead | fixed |
| 34 | demo-vllm-model-serving | demo-readme-summaries | Verify uses `oc run --rm -i` curl pods, which race the attach: output is lost, pods are left behind, and they trip PodSecurity warnings | `oc exec` curl inside the predictor pod, piped to `jq` | fixed |
| 35 | demo-custom-udi | demo-readme-summaries | Step 1 writes the cluster pull secret to /tmp/pull.json before creating the build Secret | Pipe it straight into `oc create secret --from-file=.dockerconfigjson=/dev/stdin` | fixed |
| 36 | demo-developer-hub | demo-readme-summaries | Step 3 passes the GitHub App client secret and generated secrets with `--from-literal`, as command-line arguments | `--from-env-file=<(printf ...)` | fixed |
| 37 | demo-developer-hub | demo-readme-summaries | Step 5 runs `oc rollout status` straight after creating the Backstage CR, before the operator has created the deployment (NotFound) | Wait for the deployment to exist first | fixed |
| 38 | demo-developer-hub | demo-readme-summaries | `backstage.yaml` mounts `devspaces-provisioner-token`, a Secret only the later self-service demo creates, so the base install never started (FailedMount) | Mark the Secret volume `optional: true` | fixed |
| 39 | demo-custom-udi | demo-readme-summaries | The Containerfile builds `FROM udi-rhel9:latest`; the current UDI (3.31.2) has no `dnf`, so the build failed, and the README script still patched the CheCluster to the missing image | Pin the base to `3.31.2` and use `microdnf` | fixed |
| 40 | demo-custom-udi | demo-readme-summaries | README expected .NET 10.0.112 and said `dnf` pins python3.9 (there is no dnf now) | Show 10.0.114 as a floating patch; say microdnf is a compiled binary (verified) | fixed |
| 41 | demo-rhdh-cluster-planner | demo-readme-summaries | The build pushed to `quay.io/<you>/aro-planner:0.1.0` while the plugin entry loads `quay.io/andyrepton/rhdh-plugins:aro-planner-1.5.9`, so a reader's build was never used; the Quay token was a command-line flag; step 2's `cd` broke step 4's relative path; the sidebar item is "Deployment Planner", not "ARO Planner"; test counts were stale; composing one demo's entry silently drops the other's | Main path loads the public published image; building your own is an optional section (shared `rhdh-plugins` repo, push secret from stdin, `sed` to repoint the entry); subshells for `cd`; note to pass both entry files | fixed |
| 42 | demo-rhdh-devspaces-self-service | demo-readme-summaries | The "denied" boundary check is a real create; run straight after applying the policy, it created namespace `not-a-workspace` because the policy takes seconds to be enforced | Both checks are `--dry-run=server`; the first loops until refused | fixed |
| 43 | demo-rhdh-devspaces-self-service | demo-readme-summaries | Step 3 runs `oc start-build devspaces-self-service`, but no BuildConfig is defined anywhere | Main path loads the public published image; optional build section defines the BuildConfig | fixed |
| 44 | demo-custom-udi | demo-readme-summaries | `scripts/check-extensions.py` uses `str \| None`, which fails on macOS's stock Python 3.9 | `from __future__ import annotations` | fixed |
| 45 | demo-forward-logs-to-aws-cloudwatch | demo-readme-summaries | `oc get csv -w` never returns and lists every copied CSV; step 5 was a manual edit of a tracked file; verify pointed at the console only; cleanup ran `oc delete csv --all` (removes any other operator in the namespace) and deleted `openshift-logging`, which ROSA creates with the cluster | Wait loop matched by name; `sed` with `CLUSTER_NAME`/`AWS_REGION` piped to `oc apply`; `aws logs` checks; delete only this demo's CSV and keep the namespace; log group cleanup | fixed |
| 46 | logging-operator-lokistack | demo-readme-summaries | Subscribed to channel `stable`, which does not exist (only `stable-6.5`, `stable-6.6`); its OperatorGroup name differed from the CloudWatch demo's in the same namespace (two OperatorGroups stop OLM); no Loki Operator and no steps, only a link | Rewritten as the shared base: Logging and Loki operators on `stable-6.6`, OperatorGroup named `openshift-logging`, numbered steps with a verify | fixed |
| 47 | demo-openshift-logging | demo-readme-summaries | Used the Logging 5 `ClusterLogging` and `logging.openshift.io/v1` forwarder (both removed in 6.x); `credentialMode: static` against an STS role; deleted the ROSA-created `openshift-logging` namespace; install was a link; `openshift-dns` "application" logs are tagged infrastructure in Logging 6, so the final step showed nothing | Rewritten for Logging 6: prerequisites on logging-operator-lokistack, Secret from Terraform outputs, token mode, collector RBAC, `observability.openshift.io` forwarder named `lokistack`, UIPlugin, a small `logging-demo` app for application logs, gateway verify with the token on stdin | fixed |
| 48 | andys-demo-cluster-tf | demo-readme-summaries | The LokiStack bucket and role were only visible in a module output (an outdated runbook heredoc) that the root module never exposed | Root outputs `lokistack_bucket_name` and `lokistack_iam_role_arn`; heredoc removed. Applied: outputs only, no resource changes | fixed |
| 49 | demo-deploy-s3-buckets-with-ack | demo-readme-summaries | Option A ran `create-demo.sh`, which no longer exists; install was a console click; credentials were a hand-made IAM user's keys passed as flags; the controller crashed because the ConfigMap it needs (including `ENABLE_CARM`) was not created; `hello-hcp-bucket` is a global name; `oc rollout restart` on the OLM-owned Deployment is reverted | Operator, ConfigMap and bucket as YAML; IRSA through the Subscription's `config` (token for audience `openshift`, role from Terraform); bucket named from the cluster in its own namespace; `aws s3api` verify; real Clean Up | fixed |
| 50 | demo-forward-metrics-to-aws-cloudwatch | demo-readme-summaries | Option A ran the missing `create-demo.sh`; credentials were a hand-made IAM user's key file; region and cluster were hand edits (and `eu-west-1` in the dashboard); the 2021 agent image writes to root-owned `/opt/aws` and crashes under the restricted SCC | IRSA via a ServiceAccount annotation and `RUN_WITH_IRSA`; current agent image with emptyDirs for its writable paths; `sed` placeholders in the manifest and dashboard; `aws logs` verify; complete Clean Up | fixed |
| 51 | andys-demo-cluster-tf | demo-readme-summaries | No way to create the IAM roles those two demos need without making an IAM user by hand | Opt-in `deploy_ack_s3` and `deploy_cloudwatch_metrics` IRSA roles with outputs, mirroring `cloudwatch-iam.tf`. Applied: 4 added, 0 changed, 0 destroyed | fixed |
| 52 | openshift-gitops | demo-readme-summaries | The README was one stray `##### 2.1.2` heading and `oc apply -f .`: no wait, no verify, no cleanup, and no word on what the cluster-admin binding allows | Wait for the CSV and the default Argo CD, verify the route, explain the binding, add Clean Up | fixed |
| 53 | demo-deploying-segregated-gitops | demo-readme-summaries | `base64 -D` works only on macOS; the access check ran before the team Argo CD existed; no Clean Up; typos | `base64 -d`; `oc wait` for the team Argo CD; Clean Up (the Applications do not prune on delete); typos fixed | fixed |
| 54 | rh-interconnect | demo-readme-summaries | No wait or verify after `oc apply`, no cleanup (including the extra CatalogSource), and nothing said the operator is the unsupported upstream build | CSV wait, support note pointing at the Red Hat operator, Clean Up | fixed |
| 55 | demo-graviton-on-rosa | demo-readme-summaries | `oc project multiarch-demo` (the namespace is `multiarch-demo-proj`); `routes.yaml` hard-coded another cluster's hostnames; the deployments' image triggers pointed at `hello:latest` in a namespace that does not exist; "Ahead of time" started with a namespace delete that is a no-op on a fresh cluster | Correct project; routes take the cluster's default host; triggers point at `hello:amd64`/`hello:arm64`; node check up front, delete moved to a Clean Up section; curl check of each route | fixed |
| 56 | openshift-virt | demo-readme-summaries | `oc apply -f .` always fails the first time (the HyperConverged CRD does not exist until the operator installs); no wait or verify; no cleanup | Two steps with a CSV wait between them; verify that only the metal node offers KVM; Clean Up | fixed |
| 57 | demo-deploying-a-vm-with-openshift-virt | demo-readme-summaries | Prep deleted the `s2i-demo` project (another demo's) and pre-warmed Dev Spaces; every step was console-only; live migration was offered although one metal node with EBS storage cannot do it | Prep is install plus golden-image check; new `vm.yaml`/`snapshot.yaml` command-line path; note on live migration | fixed |
| 58 | demo-mtv-migration-multi-cloud | demo-readme-summaries | Object names in the README did not match the manifests (`fedora-httpd` vs `demo-datavolume`/`my-multicloud-vm`), cleanup deleted a Secret that does not exist, `oc create sa` duplicated `sa.yaml`, and `oc apply -f .` created the token Secret before its ServiceAccount, so the token was deleted and never appeared | Names fixed; `sa.yaml` applied first; namespaces on every object; `oc wait` steps; `base64 -d`; cleanup by file | fixed |
| 59 | demo-bgp-on-rosa | demo-readme-summaries | Built the operator from GitHub `main` with kustomize although it is in `redhat-operators` (1.1.0); IRSA by annotation; adding `deploy_bgp` to an existing metal pool cannot work (security groups and AWS tags are create-only, the apply fails with `Attribute value cannot be changed`); VMs on the node block the replacement's drain; the VPC lookup used a Name tag that does not follow the cluster name; the allow-all security group was unexplained; relative paths assumed the repo root | Catalog Subscription with `ROLEARN` (CCO); documented `-replace` run and stopping VMs first; VPC from the Route Server association; accepted-risk comment on `allow_all` in `bgp.tf`; paths from the demo folder; OpenShift Virtualization step points at `openshift-virt` | fixed |
| 60 | demo-autonode-on-rosa | demo-readme-summaries | Built its own us-east-1 cluster on a pinned shard; tagged subnets and the security group by hand with zsh-only syntax; the role trusted only the `sts.amazonaws.com` audience (OCM refuses it); the NodeClass used `v1beta1` (only `v1` is served); `t3.large` is refused by AutoNode's admission policy; `sed > openshiftec2nodeclass.yaml` overwrote a tracked generated file; the stress test had no namespace; the NodePool budget blocks scale-down on weekdays 09:00-17:00 UTC, unmentioned | Compose on andys-demo-cluster-tf (`deploy_autonode`); both audiences; `v1`; `t3.xlarge`; template piped to `oc apply`; own project; budget and untargeted-apply warnings; generated file and own Terraform removed | fixed |
| 61 | demo-openshift-virt-on-osd | demo-readme-summaries | Adds the metal worker by `oc apply` of a hand-edited MachineSet (outside Terraform); OSD rebuilds collide on GCP custom role IDs because the role prefix is the first 8 characters of the cluster name | Opt-in `osd_deploy_virt_machine_pool` (OCM machine pool) offered as the preferred path, marked untested; the role ID collision documented | fixed (fixes 98 and 100) |
| 62 | andys-demo-cluster-tf | demo-readme-summaries | No way to give AutoNode its role and discovery tags in Terraform; `karpenter.sh/` tags would show as drift | Opt-in `rosa/modules/autonode` (role, policy, `aws_ec2_tag` discovery tags) and `karpenter.sh/` in the provider's `ignore_tags`. Applied: 7 added, then a re-plan showed no changes | fixed |
| 63 | demo-mtv-migration-multi-cloud | mtv-migration-hetzner-to-rosa | Only the source side existed, with ROSA as the source; no destination setup, Service or Route; the page was written once by cloud-init so it would not change after a migration; a 7 GiB disk from a personal image; the source role could not delete the VirtualMachineExport, so MTV left the export server running | Hetzner-to-ROSA migration with Provider, maps and Plan; page re-checks its network at every boot and keeps an audience phrase on disk; official Debian 13 image (3 GiB); `delete` on exports; export server pre-pull; reset steps; MTV install moved to the new `mtv/` folder | fixed |
| 64 | demo-claude-via-open-source-models | claude-demo-research-notes | "READY=True after ~5 minutes" for the models; on a new GPU node it took about 17 minutes (first `vllm-cuda-rhel9:3.5.0` pull about 7.5 minutes) | README says ~5 minutes once the image is cached, about 17 on a new node | fixed |
| 65 | demo-claude-via-open-source-models | maas-usage-monitoring | Usage monitoring (DSCI metrics storage, MaaS telemetry) sat in a section after Step 10, so a build that followed the numbered steps ended with no token data in the OpenShift AI dashboard | Moved into Step 5 as part of the MaaS setup, with waits for the monitoring stack and the MaasTenantConfig; added the delay note and a Prometheus check. Re-run on ROSA HCP 4.22.12, RHOAI 3.5.4: 237 tokens for `cluster-admin` shown | fixed |
| 66 | openshift-ai-maas | openshift-ai-maas | Step 3 checked the RHCL CSV once ("Should show Succeeded"); on a new cluster it printed `Pending`, because the base reaches that line about a minute after starting the install | Replaced with a wait until the CSV is `Succeeded`, as for cert-manager; the wait line run on the cluster | fixed |
| 67 | demo-claude-via-open-source-models | openshift-ai-maas | `namespace.yaml` and `maas/namespace-label.yaml` both defined the `claude-code-demo` Namespace, so each apply stripped the other's labels: the live namespace had lost `opendatahub.io/dashboard`, and re-applying `namespace.yaml` would have dropped the MaaS gateway-access label | Both labels in `namespace.yaml`; Step 3 applies only that file. On the new cluster the namespace carries both labels | fixed |
| 68 | demo-claude-via-open-source-models | openshift-ai-maas | Cleanup ended with an untargeted `terraform destroy -var-file=ai_rosa.tfvars`, which removes every cluster in the shared state | `-target=module.rosa`, as `andys-demo-cluster-tf/CLAUDE.md` requires (not run: destructive) | fixed |
| 69 | demo-openshift-logging | openshift-ai-maas | Installed the Cluster Observability Operator from the Claude Code demo's `cluster-setup/operators/`, which moved | Points at `../openshift-ai-maas/operators/`; server dry run on the cluster shows the manifest unchanged | fixed |
| 70 | openshift-ai-maas | maas-verify-api-wait | Verify's MaaS API check returned 503 instead of 401 when run straight after setup: `maas-api` and the gateway need about a minute to start serving the route | Retry for up to 3 minutes until 401; the new block run on the cluster prints 401 | fixed |
| 71 | demo-lightspeed-tuning | maas-consumer-prereqs | Prerequisites listed a generic RHOAI endpoint and token, while Setup uses a MaaS endpoint and key from the Claude Code demo's Granite | Lists `openshift-ai-maas/`, a MaaS model (Granite from the Claude Code demo, two GPU nodes) and a MaaS API key | fixed |
| 72 | demo-semantic-router-claude-code | maas-consumer-prereqs | The walkthrough said showing tier usage in the RHOAI dashboards was not verified | Verified on the shared base: the frontier tier's tokens show under the router's ServiceAccount; local-tier calls are counted but their tokens are not, so the README now says token quotas do not yet limit the local tier | fixed |
| 95 | demo-bgp-on-rosa | bgp-teardown-leftovers | A cluster destroyed without the demo cleanup kept the operator's Route Server peer; Terraform dropped the endpoint under it from state as destroyed while AWS kept it, and the destroy failed on the Route Server, both BGP security groups, the route table associations and the internet gateway | Cleanup checks for peers before Terraform and gives the recovery (delete peer, then endpoint, re-plan); the TF teardown notes point there. Recovery run in the 2026-12-11 teardown; the check query verified on the empty case only | fixed |
| 96 | andys-demo-cluster-tf | lokistack-bucket-teardown | Teardown notes said to empty the LokiStack bucket but not when; emptied before the destroy, it filled up again while Loki ran and the destroy still stopped with `BucketNotEmpty`. demo-openshift-logging said Terraform removes the bucket, which it cannot while it holds logs | Empty it after the cluster is gone, when the destroy stops on that error; the logging README points there. Seen in the 2026-12-11 teardown | fixed |
| 97 | andys-demo-cluster-tf | test-all-rosa-preset | The all-in-one test preset and the parallel test plan from the 2026-12-11 run were only on the maintainer's laptop, and the preset needed a second apply for AutoNode | `test_all_rosa.tfvars` added with AutoNode in the same apply (`terraform plan` from empty state: 115 to add, including the AutoNode subnet tags), and a "Full testing run" section in this file | fixed |
| 98 | andys-demo-cluster-tf | osd-role-prefix | OSD rebuilds within about 37 days of a destroy failed, and different clusters collided, because the GCP custom role prefix was always the first 8 characters of the cluster name (`poc-andyr1` and `poc-andyr2` both gave `pocandyr`; part of fix 61) | The default prefix is now the whole cluster name without dashes (`pocandyr2`), and `osd_role_prefix` overrides it for a same-name rebuild. Built `poc-andyr2` on 2026-12-14 with the override `pocosd1` (roles created, cluster ready); plans confirm the default gives `pocandyr2` and that a prefix over 16 characters is rejected | fixed |
| 102 | demo-deploying-segregated-gitops | osd-gitops-fixes | Tested on OSD on GCP: `oc wait argocd/application1-argocd` returned NotFound for about 30 s after the Application was applied; the route sample had an empty PATH; ROSA-only wording; openshift-gitops did not say Argo CD admin goes to the `cluster-admins` group only | Wait loop before `oc wait`, sample PATH `/`, ROSA or OSD wording, admin group note in openshift-gitops. Clean Up run as written, then the demo replayed from the start on 2026-12-14: the loop covered the gap (16 s), both Applications Synced/Healthy | fixed |
| 100 | demo-openshift-virt-on-osd | osd-virt-demo | On OSD the demo could not run a VM: the hand-edited MachineSet is not allowed on OSD; the `hyperdisk` StorageProfile had no StorageClass, so CDI deleted it, and the default `standard-csi` (pd-standard) cannot attach to C3 metal; the HyperConverged selected nodes by one instance type; the Terraform pool's `NoSchedule` taint kept VM pods off the only node with KVM (and with no taint, ordinary pods landed on the metal node and could not attach pd-standard volumes); the pool's zone and type were not settable, and `c3-standard-192-metal` was out of stock | Terraform pool only (MachineSet removed), new `osd_virt_machine_type` and `osd_availability_zones`, pool tainted `PreferNoSchedule` instead, `hyperdisk-balanced` StorageClass as the default VM class, HyperConverged on `node_type=metal` with golden images on. Pool changes need `-replace`, because the osd-google provider sends `instance_type` with every update and OCM rejects it. Fedora VM booted and snapshotted on 2026-12-14 | fixed |
| 99 | andys-demo-cluster-tf | gcp-gpu-capacity-script | There was no GPU capacity check for Google Cloud, only for AWS and Azure | `scripts/test-gpu-capacity-gcp.sh`, run on 2026-12-14: G2 reported NO CAPACITY in every zone of europe-west4 and us-central1 (confirmed as GCP stockouts), G4 retried with Hyperdisk and reported the quota limit, `n2-standard-2` launched and was deleted; no instances or networks left behind | fixed |
| 103 | mtv | mtv-wait-fix | Step 2 `oc wait deployment --all` returned at once because only `forklift-operator` existed yet, so Verify saw one pod and no `host` provider; Clean Up left the MTV CRDs, a cluster role and the console plugin entry behind | Wait for the `host` provider to exist and be Ready before `oc wait deployment --all`; Clean Up removes the leftovers. Tested on OSD on GCP 4.22.13 on 2026-12-14: Clean Up, a replay (provider appeared after 47 s, all 8 deployments Available after 90 s), the console menu checked in a browser, then the extended Clean Up as written left nothing behind | fixed |
| 104 | demo-object-detection-on-rosa | osd-object-detection-fixes | Tested on OSD on GCP: steps 2 and 3 relied on the current project, the example output left out the low-score detections the service also returns, ROSA-only wording | `-n ai-demo` on both, a `jq` filter for scores above 0.5 so the output matches the sample, ROSA or OSD wording. Clean Up run as written, then the demo replayed from the start on 2026-12-14 (build 1m49s, output matches) | fixed |
| 101 | openshift-devspaces | osd-devspaces-fixes | Tested on OSD on GCP: the step 1 and step 2 watches never exited, the CheCluster timing was short for a fresh cluster, OSD was not listed, only one workspace could run per user (and the per-user volume could not serve two workspaces on different nodes), Clean Up left workspaces stuck in Terminating and its CSV command failed, and the S2I Clean Up had no `-n` | `until`/`oc wait` waits, timing, OSD listed, `maxNumberOfRunningWorkspacesPerUser: -1` with `pvcStrategy: per-workspace`, workspaces deleted first in Clean Up, a fixed CSV command, and `oc delete project s2i-demo`. On 2026-12-14 two workspaces ran side by side in the browser; Clean Up and a replay of openshift-devspaces, demo-source2image and demo-custom-udi passed, and the Clean Ups as written removed a running workspace and everything else in 34 s | fixed |
| 106 | openshift-serverless | openshift-serverless-building-block | A clean install from these files had not been run | Clean install on OSD on GCP 4.22.13 on 2026-12-14: CSV 1.37.4 Succeeded in about 84 s, `KnativeEventing KnativeServing` listed as documented | fixed |
| 91 | demo-deploying-an-app-with-service-mesh | service-mesh-3 | The sidecar check looked only in `spec.containers`; Istio 1.31 injects `istio-proxy` as a native sidecar (an init container with `restartPolicy: Always`), and the check also listed terminating pods | The `jq` adds always-restart init containers and skips pods being deleted; re-run shows `istio-proxy` on every pod | fixed |
| 92 | demo-deploying-an-app-with-service-mesh | service-mesh-3 | The first `curl` through the gateway Route right after the rollout printed 503 | Note to repeat until it prints 200 (it did about 4 s later) | fixed |
| 93 | demo-deploying-an-app-with-service-mesh | service-mesh-3 | The mTLS step was marked unverified (whether `ubi-minimal` ships curl) | Verified: it does; notes the harmless PodSecurity warning | fixed |
| 94 | demo-deploying-an-app-with-service-mesh | service-mesh-3 | The Thanos check showed an extra `productpage-v1 none 1` line | Explained (the plain-text request from the mTLS step) with sample output | fixed |
| 105 | openshift-service-mesh | service-mesh-3 | Tested on OSD on GCP: step 3 said the CNI READY count equals the worker nodes (on OSD every node runs a CNI pod), ROSA-only wording, the first metrics query and the Kiali route can answer `0`/503 for a moment, and Clean Up left the OSSMConsole, its console plugin, the GatewayClasses and the CRDs behind | Node-count wording, an MCP prerequisite for fresh clusters, retry notes, ROSA or OSD wording, and Clean Up deletes the OSSMConsole first and then the GatewayClasses and CRDs. Clean Up and a full replay of both READMEs on 2026-12-14 (Kiali and console checked in a browser), then the extended Clean Up as written left nothing behind | fixed |
