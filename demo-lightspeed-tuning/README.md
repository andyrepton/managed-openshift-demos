# Tuning OpenShift Lightspeed for Better Tool Calling

This demo tunes Red Hat OpenShift Lightspeed, the AI assistant in the OpenShift
console, so it gets better at tool calling (MCP tools and live Kubernetes API
queries). Comparing a default `OLSConfig` with a tuned one shows which settings
matter, from token budgets and iteration limits to tool filtering, timeouts and
a system prompt that tells the model to check live cluster state. It also adds
an external MCP server run by OpenShift AI and RBAC for users, with
the model served by Red Hat OpenShift AI. It is here to show Lightspeed
answering from live cluster data when backed by a self-hosted model.

Tested: 2026-12-11, ROSA HCP 4.22.12, Lightspeed operator 2.0.2, Granite 4.1 30B through MaaS from `openshift-ai-maas/`. 2026-12-15, same versions with RHOAI 3.5.6: the external MCP server from `../openshift-ai-mcp-server`, applied with `olsconfig-with-mcp-server.yaml` as written; Lightspeed called its `inspect_route` tool and answered correctly (the authentication header types were not tested). 2026-12-16, RHOAI 3.5.6, Granite alone on one GPU node: the `/v1/query` check in Check Lightspeed answers, run as written.

## Why Tool Calls Fail

Common causes of poor tool calling in Lightspeed:

1. **Token budget too small** (`maxTokensForResponse: 2048`): tool call JSON gets truncated mid-output, producing malformed calls. Bump to 4096+.
2. **Tool filtering too aggressive**: the default `toolFilteringConfig` may exclude relevant tools before the model sees them. Lowering `threshold` and `alpha` while raising `topK` gives the model more tools to choose from.
3. **System prompt doesn't guide tool use**: the default prompt doesn't instruct the model to prefer tools over memorized answers. A custom `querySystemPrompt` that explicitly says "use tools for live cluster state" makes a big difference.
4. **Low iteration limit** (`maxIterations: 5`): complex queries need chained tool calls (list -> get -> describe). 5 iterations isn't always enough.
5. **Short timeouts**: `mcpKubeServerConfig.timeout` defaults to 60s, `mcpServers[].timeout` defaults to 5s. Large list operations or slow clusters can hit these.
6. **Tool budget ratio** (`toolBudgetRatio: 0.5`): controls what fraction of context is allocated to tool schemas. If you have many tools, lowering this leaves more room for conversation history. If you have few tools, 0.3 is fine.

## Tunable Fields

| Field | Default | Tuned | Why |
|-------|---------|-------|-----|
| `parameters.maxTokensForResponse` | 2048 | 4096 | Prevents truncated tool call JSON |
| `parameters.toolBudgetRatio` | 0.5 | 0.3 | Frees context for history when tool count is low |
| `ols.maxIterations` | 5 | 10 | Allows longer tool call chains |
| `toolFilteringConfig.alpha` | 0.8 | 0.6 | Less aggressive hybrid filtering |
| `toolFilteringConfig.topK` | 10 | 15 | More candidate tools surfaced |
| `toolFilteringConfig.threshold` | 0.01 | 0.005 | Lower cutoff keeps marginal tools in |
| `mcpKubeServerConfig.timeout` | 60s | 120s | Handles slow API responses |
| `ols.querySystemPrompt` | (default) | (custom) | Explicitly guides tool usage |

## Prerequisites

This demo assumes the LLM is served by OpenShift AI (RHOAI) with vLLM through
Models-as-a-Service, potentially on a different cluster. You need:

- [`openshift-ai-maas/`](../openshift-ai-maas/) deployed on the cluster serving
  the model
- A model behind MaaS with good tool calling support, for example Granite 4.1
  30B from [`../demo-claude-via-open-source-models/`](../demo-claude-via-open-source-models/)
  (Granite alone is enough: one GPU node, with that README's single-GPU steps)
- A MaaS API key for a subscription that includes that model

## Setup

```bash
# Install the operator and wait for it
oc apply -f operator.yaml
until oc get csv -n openshift-lightspeed 2>/dev/null | grep lightspeed-operator | grep -q Succeeded; do sleep 10; done

# Credentials: the API token for your inference endpoint (for a model behind
# Models-as-a-Service, a MaaS API key). read -rs keeps it off the screen and out
# of your shell history; piping it keeps it out of the process list.
read -rs LLM_API_TOKEN              # paste the token, then Enter
printf '%s' "$LLM_API_TOKEN" | oc create secret generic llm-credentials \
  -n openshift-lightspeed --from-file=apitoken=/dev/stdin
unset LLM_API_TOKEN

# The inference endpoint and model name. For a model served behind MaaS the
# endpoint is https://maas.<cluster-domain>/<namespace>/<model-name>/v1, for
# example the Granite model from ../demo-claude-via-open-source-models:
LLM_URL="https://maas.$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')/claude-code-demo/granite-4-1-30b/v1"
LLM_MODEL="granite-4-1-30b"
# Adjust contextWindowSize in the file if your model's context is under 32768.
sed -e "s|REPLACE_WITH_ENDPOINT_URL|$LLM_URL|" -e "s|REPLACE_WITH_MODEL_NAME|$LLM_MODEL|g" \
  olsconfig-tuned.yaml | oc apply -f -

# Grant a group access to Lightspeed (see RBAC below)
LIGHTSPEED_GROUP="lightspeed-users"
sed "s|REPLACE_WITH_GROUP|$LIGHTSPEED_GROUP|" rbac.yaml | oc apply -f -
```

A minimal default config is also provided in `olsconfig-default.yaml` for comparison.

### Check Lightspeed answers

Lightspeed is ready when the `OLSConfig` reports `ApiReady` (about 6 minutes
on a new cluster). Then send it a question through its API, as yourself: your
OpenShift token goes to curl on stdin (`-H @-`), not as an argument.

```bash
oc wait olsconfig/cluster --for=condition=ApiReady --timeout=15m
oc rollout status deploy/lightspeed-app-server -n openshift-lightspeed --timeout=10m

oc port-forward -n openshift-lightspeed svc/lightspeed-app-server 8443:8443 >/dev/null &
sleep 3
# The service's certificate is signed by the cluster's service CA and names the
# service, so trust that CA and resolve the service name to the port-forward.
SVC=lightspeed-app-server.openshift-lightspeed.svc
printf 'Authorization: Bearer %s\n' "$(oc whoami -t)" \
  | curl -sS "https://$SVC:8443/v1/query" -H @- -H 'Content-Type: application/json' \
      --resolve "$SVC:8443:127.0.0.1" \
      --cacert <(oc get configmap openshift-service-ca.crt -n openshift-lightspeed -o jsonpath='{.data.service-ca\.crt}') \
      -d '{"query": "Which pods are running in the openshift-lightspeed namespace?"}' | jq -r .response
kill %1
```

It prints the answer, listing the pods from the live cluster through a tool
call. A 403 means your user is not in the group from `rbac.yaml` (see RBAC
below).

## Files

- `operator.yaml`: Namespace, operator group, and subscription
- `credentials-secret.yaml`: the shape of the `llm-credentials` Secret (Setup creates it from stdin instead)
- `rbac.yaml`: ClusterRoleBinding to grant users/groups access to Lightspeed
- `olsconfig-default.yaml`: Minimal baseline config with defaults
- `olsconfig-tuned.yaml`: Tuned config with improved tool calling
- `olsconfig-with-mcp-server.yaml`: Tuned config with two external MCP servers: the OpenShift AI MCP server from `../openshift-ai-mcp-server` and the RAG documentation search from `../openshift-ai-rag`
- `mcp-server-secret.yaml`: the shape of a Secret for an external MCP server's header (key `header`; not needed for the OpenShift AI MCP server, and not tested)
- `kustomization.yaml`: Kustomize overlay using tuned config

## RBAC: Granting User Access

The Lightspeed operator creates a `lightspeed-operator-query-access` ClusterRole but does **not** bind it to any users or groups by default. Without a binding, users get:

> You do not have sufficient permissions to access OpenShift Lightspeed.

Set the group name when you apply `rbac.yaml`:

```bash
LIGHTSPEED_GROUP="lightspeed-users"     # must match the group claim from your IDP
sed "s|REPLACE_WITH_GROUP|$LIGHTSPEED_GROUP|" rbac.yaml | oc apply -f -

# Verify the binding exists
oc get clusterrolebindings | grep lightspeed

# Check available ClusterRoles from the operator
oc get clusterroles | grep lightspeed
```

Tool calls run with the asking user's own permissions: a user who may not list
pods in a namespace gets an answer saying so, not the data.

To grant access to multiple AD groups, duplicate the `ClusterRoleBinding` block in `rbac.yaml` for each group. To grant access to all authenticated users instead, uncomment the `system:authenticated` binding in the same file.

## Switching Between Configs

```bash
# Compare default vs tuned
diff olsconfig-default.yaml olsconfig-tuned.yaml

# Apply default (baseline); LLM_URL and LLM_MODEL as in Setup
sed -e "s|REPLACE_WITH_ENDPOINT_URL|$LLM_URL|" -e "s|REPLACE_WITH_MODEL_NAME|$LLM_MODEL|g" \
  olsconfig-default.yaml | oc apply -f -

# Apply tuned (better tool calling)
sed -e "s|REPLACE_WITH_ENDPOINT_URL|$LLM_URL|" -e "s|REPLACE_WITH_MODEL_NAME|$LLM_MODEL|g" \
  olsconfig-tuned.yaml | oc apply -f -

# Apply tuned with the external MCP servers (deploy ../openshift-ai-mcp-server
# and/or ../openshift-ai-rag's MCP server first, see External MCP Servers below)
sed -e "s|REPLACE_WITH_ENDPOINT_URL|$LLM_URL|" -e "s|REPLACE_WITH_MODEL_NAME|$LLM_MODEL|g" \
  olsconfig-with-mcp-server.yaml | oc apply -f -
```

## Provider Types

The `type` field on the provider supports: `azure_openai`, `openai`, `watsonx`, `bam`, `rhoai_vllm`, `rhelai_vllm`, `bedrock`, `google_vertex`, `google_vertex_anthropic`, `fake_provider`.

The configs in this demo use `openai` because the LLM is served by RHOAI MaaS on a separate cluster. MaaS exposes a standard OpenAI-compatible API, so `openai` is the correct type. If the RHOAI endpoint is on the **same cluster**, use `rhoai_vllm` instead. It handles internal cluster TLS and service discovery natively.

## External MCP Servers

Lightspeed's built-in OpenShift MCP server gives it access to the Kubernetes
API. External MCP servers add tools for other things: here, read-only network
edge tools (routes, the router, DNS, service endpoints), and a search of Red
Hat documentation held in a RAG server, both from MCP servers that OpenShift AI
runs in the same cluster. Lightspeed still works when a listed server is not
deployed or not reachable: it answers with the tools it has (checked on
2026-12-16 with `rag-docs` absent).

Lightspeed talks to MCP servers over Streamable HTTP: the URL ends in `/mcp`
(SSE is not supported). It lists each server's tools at startup and offers
them to the model alongside the built-in ones.

### Add the OpenShift AI MCP server

1. Deploy it with [../openshift-ai-mcp-server](../openshift-ai-mcp-server)
   (OpenShift AI's MCP Lifecycle Operator, Technology Preview in RHOAI 3.5).
2. Apply `olsconfig-with-mcp-server.yaml` (the last command under Apply
   Configs above). Its `mcpServers` entry points at the server's in-cluster
   address, with a 30 s timeout (the default, 5 s, is too short) and no
   authentication: the server is read-only and only has the `view` role.
3. Wait for Lightspeed to restart with the new config, then ask a question
   only the external tools can answer:

```bash
oc wait olsconfig/cluster --for=condition=ApiReady --timeout=10m
oc rollout status deploy/lightspeed-app-server -n openshift-lightspeed --timeout=10m
```

In the console's Lightspeed panel: *"Use the inspect_route tool to inspect the
route named console in the openshift-console namespace. What TLS termination
does it use and which service does it point to?"* It answers `reencrypt` and
the `console` Service, and the Lightspeed log shows the calls to the server:

```bash
oc logs -n openshift-lightspeed deploy/lightspeed-app-server -c lightspeed-service-api \
  | grep openshift-ai-mcp
```

### Add the RAG documentation search

1. Deploy the RAG server and its MCP server with
   [../openshift-ai-rag](../openshift-ai-rag) (Setup, then "MCP server for
   Lightspeed"), and load documents with
   [../demo-rag-on-rhoai](../demo-rag-on-rhoai).
2. Apply `olsconfig-with-mcp-server.yaml` as above. Its `rag-docs` entry points
   at `http://rag-docs.rag.svc.cluster.local:8080/mcp`, 30 s timeout, no
   authentication (the server only searches).
3. Ask a question the documents answer, without naming the tool: *"Which rosa
   create cluster flag makes a cluster with egress zero?"*. Lightspeed calls
   `search_redhat_docs` and answers `--properties zero_egress:true`, naming
   the page, in about 7 s:

```bash
oc logs -n openshift-lightspeed deploy/lightspeed-app-server -c lightspeed-service-api \
  | grep rag-docs
```

Lightspeed also has its own Red Hat product documentation search, built in.
The RAG server is for documents Lightspeed does not have: your own, or a
curated set.

### Authentication headers

Each `mcpServers` entry can send headers, with `valueFrom.type`:

| `valueFrom.type` | Value |
|------------------|-------|
| `secret` | Read from a Secret in `openshift-lightspeed` (`secretRef.name`) |
| `kubernetes` | A Kubernetes token (upstream code sends the end user's bearer token) |
| `client` | A value the client sends with each request (marked for removal upstream) |

These were not tested here (the OpenShift AI server needs no authentication).
For `secret`, the upstream service reads the key `header` from the Secret
(`mcp-server-secret.yaml` shows the shape); check that against your Lightspeed
version before relying on it.

### Timeouts

Each MCP server has its own `timeout` (default 5s). This is separate from `mcpKubeServerConfig.timeout` (default 60s) which controls the built-in Kubernetes MCP server. External servers that query slow backends (Prometheus range queries, database queries) need higher timeouts.

### Tool filtering with many MCP tools

When you add external MCP servers, the total number of available tools can grow significantly. Enable the `ToolFiltering` feature gate and tune `toolFilteringConfig` to prevent the model from being overwhelmed:

```yaml
featureGates:
  - MCPServer
  - ToolFiltering
```

Without tool filtering, all tools are sent to the model on every query, which can exhaust the context window and degrade tool selection quality.

## Notes

- **`querySystemPrompt`** is the single biggest lever for tool calling quality. The model follows the system prompt instructions on when and how to use tools.
- **`introspectionEnabled`** (default true) enables the built-in OpenShift MCP server. Without it, Lightspeed has no tools to call. Requires the `MCPServer` feature gate.
- **`toolBudgetRatio`** is a tradeoff: higher = more tool schemas in context = less room for conversation history. With few tools (< 10), 0.3 is fine.
- **`maxIterations`** controls how many agentic loop steps the model can take. Each tool call + response is one iteration. Set higher for complex multi-step queries.
- **`toolFilteringConfig`** uses hybrid RAG to pre-filter which tools the model sees. If the model isn't calling a tool you expect, these thresholds may be filtering it out. Requires the `ToolFiltering` feature gate.
- **`mcpKubeServerConfig.timeout`** (default 60s): increase if the cluster API is slow or you're listing many resources.
