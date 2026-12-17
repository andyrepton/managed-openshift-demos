# OpenCode AI Coding Assistant in Dev Spaces

This demo runs AI coding assistants inside OpenShift Dev Spaces against a
Devstral model that vLLM serves on the same cluster. One devfile installs and
configures three tools, the [OpenCode](https://github.com/opencode-ai/opencode)
CLI and the Continue and Kilo Code editor extensions, all pointing at the
in-cluster OpenAI-compatible endpoint, so no external API key or sign-in is
needed. Developers get AI assistance in a browser-based workspace backed by a
model you host. It is here to show OpenShift AI model serving and Dev Spaces
combined into a self-hosted developer platform, building on `openshift-ai`,
`demo-vllm-model-serving` and `openshift-devspaces`.

Tested: 2026-12-11, ROSA HCP 4.22.12, Dev Spaces 3.31.5, Devstral on a g7e.2xlarge (workspace opened by a person; OpenCode, Continue and Kilo Code checked). 2026-12-17, reported by a colleague: the whole path from a new cluster to the workspace, from the READMEs on `main` with no local changes, on Dev Spaces 3.32.0; the Devstral predictor took about 20 minutes on a new GPU node.

## Prerequisites

Deploy these in order. Each one depends on the one above it:

0. A ROSA HCP cluster with a 48 GiB+ GPU pool, built with
   [`andys-demo-cluster-tf/`](../andys-demo-cluster-tf/) and the
   `ai_rosa.tfvars` preset. Before you apply, read that README's
   "Credentials for a ROSA-only build" and run its GPU capacity check for
   your region and instance type, then pass the AZ it finds as
   `-var ai_gpu_subnet_index=N`. Give the cluster your own name with
   `-var rosa_cluster_name=<name>`:

   ```bash
   cd ../andys-demo-cluster-tf
   ./scripts/test-gpu-capacity-aws.sh eu-west-2 g7e.2xlarge
   terraform init
   terraform plan -var-file=ai_rosa.tfvars \
     -var rosa_cluster_name=<name> -var ai_gpu_subnet_index=<N> -out=rosa.tfplan
   terraform apply rosa.tfplan
   ```

   Then create an admin and log in as described in that README.
1. [`openshift-ai/`](../openshift-ai/): NFD, NVIDIA GPU Operator and RHOAI.
   Needs a GPU machine pool (`deploy_ai_machine_pool = true` in terraform).
2. [`demo-vllm-model-serving/`](../demo-vllm-model-serving/): Devstral served
   by vLLM. A Hugging Face token is optional, since the model is public.
3. [`openshift-devspaces/`](../openshift-devspaces/): Dev Spaces operator and
   CheCluster.
4. Optional: [`demo-custom-udi/`](../demo-custom-udi/), a prebuilt workspace
   image. This demo's devfile uses the stock UDI, so it works without it.

Opening the workspace needs a person in a browser (the Dev Spaces login), so
the last checks in step 3 are manual.

On AWS, pick a GPU instance type your region actually offers in the subnet
terraform selects: in eu-west-2, `g7e.2xlarge` is offered only in eu-west-2a
and eu-west-2c (checked 2026-12-11), and the machine pool API rejects the pool
outright rather than falling back to another zone.

## Setup

### 1. Open a workspace

Get your Dev Spaces dashboard URL. The CheCluster lives in
`openshift-operators`, not `openshift-devspaces`:

```bash
oc get checluster devspaces -n openshift-operators -o jsonpath='{.status.cheURL}'
```

Open the factory URL to launch a workspace with this devfile. Dev Spaces takes
the repository after a `#` fragment, with parameters appended to it. A
`/f?url=` query string does not work:

```
https://<devspaces-url>#https://github.com/andyrepton/managed-openshift-demos?devfilePath=demo-opencode-devspaces/devfile.yaml
```

The workspace's explorer shows the whole `managed-openshift-demos` repository.
That is expected: the devfile has no `projects` entry, so Dev Spaces clones the
repository the URL names, and the devfile copies the three tools' configs from
that clone (`/projects/managed-openshift-demos/demo-opencode-devspaces/`). For
the demo, work in a new folder under `/projects` or in any of the demos.

### 2. Check the configs

The devfile's postStart command installs everything and writes all three
configs, so there is nothing to copy by hand. Each points at the Devstral
service deployed by `demo-vllm-model-serving/`:

```
http://devstral-predictor.vllm-model-serving.svc.cluster.local:8000/v1
```

| Tool | Kind | Config |
|:---|:---|:---|
| OpenCode | terminal | `~/.config/opencode/opencode.jsonc` |
| Continue | extension | `~/.continue/config.json` |
| Kilo Code | extension | `~/.config/kilo/kilo.jsonc` |

```bash
grep -h baseURL ~/.config/opencode/opencode.jsonc ~/.config/kilo/kilo.jsonc
grep apiBase ~/.continue/config.json
```

The two extensions are installed by che-code from `DEFAULT_EXTENSIONS` at
editor startup, which takes a moment after the workspace opens. They total
about 210 MB of downloads, so the first start is slow.

### 3. Run them

OpenCode, from the terminal:

```bash
opencode                                   # interactive
opencode run "Reply with exactly: WORKING" # one-shot, useful for a smoke test
```

Continue and Kilo Code appear in the editor's left sidebar once installed.
Both are preconfigured against Devstral: no API key or sign-in needed, since
vLLM runs unauthenticated inside the cluster.

Kilo Code is the agentic one of the three: it sends a system prompt of about
20.6k tokens before you type anything (the Kilo CLI's is about 16.1k). The
InferenceService runs with `--max-model-len=65536`, leaving roughly 45k
tokens for the actual conversation.

**This needs a GPU with well over 24 GiB.** Devstral's FP8 weights take 23.3
GiB of GPU memory (measured 2026-12-11), so a 24 GiB A10G (`g5.4xlarge`) cannot
load the model at all. On a `g7e.2xlarge` (96 GB RTX PRO 6000) about 61 GiB is
left for KV cache, about 400,000 tokens. With too little KV cache, the Kilo CLI
still works but the extension fails on its own system prompt and gives up, as
an earlier, smaller build did on an A10G:

```
This model's maximum context length is 24576 tokens. However, you requested
8192 output tokens and your prompt contains 20660 input tokens, for a total
of 28852 tokens.
...
Compaction exhausted: context still exceeds model limits after 3 attempts.
```

vLLM refuses to start rather than degrading when the KV cache cannot hold
`max-model-len`, so too large a value is a crash loop rather than a slow
model. Check GPU capacity before changing instance type. See
[`andys-demo-cluster-tf/scripts/`](../andys-demo-cluster-tf/scripts/).

> **Config precedence trap.** Kilo reads legacy `opencode.json` files as well
> as its own, and a *project-level* config overrides the global one. An
> `opencode.json` in the repository root therefore silently overrides
> `~/.config/kilo/kilo.jsonc`, including its token limits. Keep OpenCode's
> config in `~/.config/opencode/` only.

> **Permissions must be granted explicitly.** Kilo defaults every tool with no
> matching rule to `ask`, and auto-approves nothing. Without a `permission`
> block the agent reads files but silently fails to write or run anything: it
> waits on an approval it never receives and reports "Task completed" having
> done nothing. `kilocode-config.jsonc` grants `read`, `edit` and `bash`,
> which suits a throwaway workspace. Tighten it for anything longer lived.

## How it works

```
┌─────────────────────────────────────────────────┐
│  Dev Spaces Workspace                           │
│  ┌───────────┐     ┌─────────────────────────┐  │
│  │ OpenCode  │────▶│ vLLM (Devstral FP8)     │  │
│  │ (terminal)│     │ vllm-model-serving ns    │  │
│  └───────────┘     └─────────────────────────┘  │
│       ▲                      ▲                  │
│       │ OpenAI-compatible    │ GPU node          │
│       │ /v1/chat/completions │ (g7e.2xlarge)     │
└───────┴──────────────────────┴──────────────────┘
```

- OpenCode runs in the Dev Spaces workspace container (no GPU needed)
- It calls the vLLM endpoint over the cluster network using the OpenAI-compatible API
- The model runs on a GPU node with the `nvidia.com/gpu` taint

## Verify

KServe creates `devstral-predictor` as a **headless** service, so its DNS name
resolves straight to the pod and the service's 80 → 8000 port mapping never
applies. Address port 8000 explicitly; port 80 just times out.

```bash
# Check the model is reachable from the workspace
curl -s http://devstral-predictor.vllm-model-serving.svc.cluster.local:8000/v1/models

# Test a completion
curl -s http://devstral-predictor.vllm-model-serving.svc.cluster.local:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"devstral","messages":[{"role":"user","content":"Hello"}],"max_tokens":64}'
```

Then from the workspace terminal, non-interactively:

```bash
opencode run "Reply with exactly the word: WORKING"
```

## Cleanup

Close the workspace from the Dev Spaces dashboard. No cluster resources to clean up beyond the workspace itself. The model serving and Dev Spaces infrastructure are managed by their respective demos.
