# RAG Server on OpenShift AI

This folder runs a retrieval augmented generation (RAG) server on Red Hat
OpenShift AI (RHOAI): OGX (the new name of Llama Stack), which RHOAI's OGX
operator runs, with Milvus as the vector database and PostgreSQL for metadata.
It gives any OpenAI-compatible client a place to store documents and get
answers grounded in them, through the Files, Vector Stores and Responses APIs,
using models the cluster already serves. It is the server behind
[demo-rag-on-rhoai](../demo-rag-on-rhoai), and its
[MCP server](#mcp-server-for-lightspeed) lets OpenShift Lightspeed search the
same documents.

Tested: 2026-12-16, ROSA HCP 4.22.12, RHOAI 3.5.6 (OGX operator 0.13.0): Setup and Verify as written.

## What runs

| Part | Where | What |
|:---|:---|:---|
| OGX server | `rag-ogx` | Files, Vector Stores and Responses APIs on port 8321 |
| Chat model | MaaS | Granite 4.1 30B from [demo-claude-via-open-source-models](../demo-claude-via-open-source-models), reached through the MaaS gateway's in-cluster Service |
| Embedding model | `granite-embedding` | [RedHatAI/granite-embedding-english-r2](https://huggingface.co/RedHatAI/granite-embedding-english-r2) (768 dimensions) on RHOAI's vLLM CPU runtime, no GPU |
| Playground embedding model | inside `rag-ogx` | `ibm-granite/granite-embedding-125m-english` (sentence-transformers), only for the Gen AI playground's own uploads (see [Gen AI playground](#gen-ai-playground)) |
| Vector database | `milvus`, `milvus-etcd` | Milvus 2.6 standalone, as in RHOAI's procedure "Select and deploy a vector database"; community image (Red Hat has no build of Milvus) |
| Metadata | `ogx-postgres` | PostgreSQL 16 (RHEL image) |

Everything is in the `rag` namespace. Only pods in `rag` can reach Milvus,
etcd and PostgreSQL (NetworkPolicy `rag-databases`).

Technology Preview in RHOAI 3.5: OGX, the vLLM CPU (x86) runtime, and the MCP
Lifecycle Operator.

## Prerequisites

* [openshift-ai](../openshift-ai) installed (RHOAI 3.5.6 or later 3.5).
* [openshift-ai-maas](../openshift-ai-maas) installed, with a chat model that
  supports tool calling behind it: Granite 4.1 30B from
  [demo-claude-via-open-source-models](../demo-claude-via-open-source-models)
  (Granite only is enough), and your user in its subscription group.
* `oc` with cluster-admin access, `curl`, `jq`, `openssl`.
* Worker nodes with 2 spare CPUs and 4 GiB for the embedding model.

## Setup

Run these from this folder.

### 1. Turn on OGX

```bash
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"ogx":{"managementState":"Managed"}}}}'
until oc get crd ogxservers.ogx.io >/dev/null 2>&1; do sleep 10; done
oc wait datasciencecluster/default-dsc --for=condition=OGXReady --timeout=10m
```

### 2. Databases

The passwords are generated and go straight into Secrets; they are never shown.
OGX reads Secrets only with the label `ogx.io/watch=true`.

```bash
oc apply -f namespace.yaml

P=$(openssl rand -hex 16)
oc create secret generic ogx-postgres -n rag --from-literal=POSTGRESQL_USER=ogx \
  --from-literal=POSTGRESQL_PASSWORD="$P" --from-literal=POSTGRESQL_DATABASE=ogx
M=$(openssl rand -hex 16)
oc create secret generic milvus -n rag --from-literal=root-password="$M" \
  --from-literal=token="root:$M"
unset P M
oc label secret ogx-postgres milvus -n rag ogx.io/watch=true

oc apply -f postgres.yaml -f milvus.yaml
oc wait deploy/ogx-postgres deploy/milvus deploy/milvus-etcd -n rag \
  --for=condition=Available --timeout=10m
```

All three are Available in about a minute.

### 3. Embedding model

```bash
oc apply -f embedding-model.yaml
oc wait isvc/granite-embedding -n rag --for=condition=Ready --timeout=20m
```

Ready in about 2 minutes: vLLM downloads the model from Hugging Face when it
starts.

### 4. MaaS API key for OGX

Create a MaaS API key named `ogx-server` and put it in a Secret, without it
appearing on screen or in your shell history. OGX reaches MaaS through the
gateway's in-cluster Service.

```bash
MAAS_API="https://maas.$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')"
printf 'Authorization: Bearer %s\n' "$(oc whoami -t)" \
  | curl -sS -H @- -H "Content-Type: application/json" -X POST \
    -d '{"name": "ogx-server"}' "${MAAS_API}/v1/api-keys" \
  | jq -j .key \
  | oc create secret generic ogx-maas -n rag --from-file=MAAS_API_KEY=/dev/stdin \
      --from-literal=MAAS_URL=https://maas-default-gateway-data-science-gateway-class.openshift-ingress.svc.cluster.local/v1
oc get secret ogx-maas -n rag -o jsonpath='{.data.MAAS_API_KEY}' | base64 -d | wc -c
```

The last command prints the key length (67), not the key. If it prints 0, the
key request failed: check that your user is in the model's subscription group
(see [openshift-ai-maas](../openshift-ai-maas), "For consumer demos").

### 5. OGX server

```bash
oc apply -f ogx-config.yaml -f ogx-server.yaml
oc wait ogxserver/rag-ogx -n rag --for=jsonpath='{.status.phase}'=Ready --timeout=10m
```

Ready in about a minute. `ogx-config.yaml` is the server's whole
configuration: the providers this server uses, taken from the RHOAI 3.5.6
`rh` distribution's own base configuration. See Notes for why it is not left
to the operator.

## Verify

Forward the OGX port to your machine, in a second terminal:

```bash
oc port-forward -n rag svc/rag-ogx-service 8321:8321
```

The server lists the chat model (found through MaaS) and the embedding model:

```bash
curl -s localhost:8321/v1/models | jq -r '.data[] | "\(.id)  \(.custom_metadata.model_type)"'
```

```
vllm-embedding/granite-embedding  embedding
sentence-transformers/ibm-granite/granite-embedding-125m-english  embedding
sentence-transformers/nomic-ai/nomic-embed-text-v1.5  embedding
sentence-transformers/Qwen/Qwen3-Reranker-0.6B  rerank
vllm-inference/publishers/claude-code-demo/models/granite-4-1-30b  llm
```

The sentence-transformers provider is there for the Gen AI playground (see
below); it lists its two built-in models as well, which are only downloaded if
used.

A round trip through a vector store: create one, add a short file, wait until
it is embedded, search it, delete both.

```bash
VS=$(curl -s localhost:8321/v1/vector_stores -H 'Content-Type: application/json' \
  -d '{"name":"smoke","embedding_model":"vllm-embedding/granite-embedding","embedding_dimension":768,"provider_id":"milvus-remote"}' | jq -r .id)
printf 'The pelican colony at Lake Tarn has 412 nesting pairs.\n' > /tmp/smoke.txt
FILE=$(curl -s localhost:8321/v1/files -F purpose=assistants -F file=@/tmp/smoke.txt | jq -r .id)
curl -s localhost:8321/v1/vector_stores/$VS/files -H 'Content-Type: application/json' -d "{\"file_id\":\"$FILE\"}" >/dev/null
until [ "$(curl -s localhost:8321/v1/vector_stores/$VS/files/$FILE | jq -r .status)" != in_progress ]; do sleep 2; done
curl -s localhost:8321/v1/vector_stores/$VS/files/$FILE | jq -r .status
curl -s localhost:8321/v1/vector_stores/$VS/search -H 'Content-Type: application/json' \
  -d '{"query":"how many pelican nesting pairs","max_num_results":1}' | jq -r '.data[0] | "\(.score)  \(.content[0].text)"'
curl -s -X DELETE localhost:8321/v1/vector_stores/$VS | jq .deleted
curl -s -X DELETE localhost:8321/v1/files/$FILE | jq .deleted
rm /tmp/smoke.txt
```

It prints `completed`, the sentence with a score around 0.9, and `true`
twice. (Deleting a vector store does not delete the files in it, hence the
last `curl`.)

## Gen AI playground

The RHOAI dashboard's Gen AI playground (Technology Preview) can chat with
Granite over the documents in this server's vector stores. On RHOAI 3.5.6 it
needs these settings, each found while testing:

```bash
# MaaS models in the dashboard, and existing vector stores in the playground
oc patch odhdashboardconfig odh-dashboard-config -n redhat-ods-applications --type merge \
  -p '{"spec":{"dashboardConfig":{"modelAsService":true,"externalVectorStores":true}}}'
# The playground looks up TrustyAI guardrails before every answer and fails
# with HTTP 500 when the TrustyAI component is not installed
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"trustyai":{"managementState":"Managed"}}}}'
oc wait datasciencecluster/default-dsc --for=condition=TrustyAIReady --timeout=10m
```

The dashboard's MaaS model list also needs the MaaS gateway's external
listener from [openshift-ai-maas](../openshift-ai-maas) (`https-external`);
without it the dashboard shows "Models as a Service could not be loaded" and
Granite is greyed out.

Then, in the dashboard (reload it after the patch): Gen AI studio, Playground,
project `rag`:

1. Select the Granite model.
2. In the RAG settings choose the external vector store source and select a
   store, for example `redhat-docs` from
   [demo-rag-on-rhoai](../demo-rag-on-rhoai).
3. Set the system prompt to:

   ```
   Answer only from the Red Hat documentation returned by the file_search tool. Always search before answering, and cite the source of every fact. If the documents do not contain the answer, say so.
   ```

   Without it Granite often answers from memory without searching.
4. Ask, for example, *"On a multi-AZ ROSA cluster, what rule applies to the
   --replicas value of a new machine pool?"*: the answer says the count must
   be a multiple of the number of zones (3 on ROSA) and cites the page as
   `[1]`.

The playground's own upload creates a personal vector store that uses
`ibm-granite/granite-embedding-125m-english`, a model name the playground does
not let you change; `ogx-config.yaml` runs that model in the OGX pod
(downloaded from Hugging Face on first use). There is no RedHatAI build of it.
The upload accepts PDF, CSV and TXT files only.

## MCP server for Lightspeed

`mcp-server/` is a small MCP server (Python, about 80 lines) with one
read-only tool, `search_redhat_docs`, that searches the `redhat-docs` vector
store from [demo-rag-on-rhoai](../demo-rag-on-rhoai) and returns the best
passages with their source page. It only searches: the calling model writes
the answer. RHOAI's MCP Lifecycle Operator runs it, as in
[openshift-ai-mcp-server](../openshift-ai-mcp-server), and
[demo-lightspeed-tuning](../demo-lightspeed-tuning) adds it to Lightspeed.

```bash
# The MCP Lifecycle Operator (skip if openshift-ai-mcp-server already did this)
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"mcplifecycleoperator":{"managementState":"Managed"}}}}'
until oc get crd mcpservers.mcp.x-k8s.io >/dev/null 2>&1; do sleep 10; done
oc wait datasciencecluster/default-dsc --for=condition=MCPLifecycleOperatorReady --timeout=5m

# Build the image in the cluster, then run it
oc apply -f mcp-server/buildconfig.yaml
oc start-build rag-mcp-server -n rag --follow
oc apply -f mcp-server/mcpserver.yaml
oc wait mcpserver/rag-docs -n rag --for=condition=Ready --timeout=5m
oc get mcpserver rag-docs -n rag
```

The build takes about a minute and ends with `Push successful`. The last
command shows `READY True` and the address
`http://rag-docs.rag.svc.cluster.local:8080/mcp`.

To list its tools, use the check in
[openshift-ai-mcp-server's Verify](../openshift-ai-mcp-server#verify) with
`U=http://rag-docs.rag.svc:8080/mcp`; it lists `search_redhat_docs`.

To change the code, run its tests with `pip install -r
mcp-server/requirements.txt -r mcp-server/requirements-test.txt` and
`python -m pytest mcp-server/tests` (Python 3.12).

## Notes

* **Why the server has its own config file.** On RHOAI 3.5.6 the
  OGXServer's typed fields (`spec.providers`, `spec.storage`) generate a
  configuration the server image rejects: the PostgreSQL connection string
  lacks the separate user field the server requires, file search is written as
  `inline::rag-runtime` (the server has `inline::file-search`), and the Milvus
  entry lacks `persistence`. Without them, the operator reads the
  distribution's base configuration from labels on its image with anonymous
  registry access, which `registry.redhat.io` refuses (`HTTP 401`). So
  `ogx-server.yaml` points `spec.overrideConfig` at `ogx-config.yaml`, which
  takes its values from environment variables (`VLLM_URL`, `MILVUS_ENDPOINT`,
  `POSTGRES_HOST` and so on). Revisit on RHOAI 3.6.
* **Embedding size.** OGX sends `dimensions: 768` with every embedding request,
  and vLLM refuses that for a model it does not know accepts it. 768 is this
  model's own size, so `embedding-model.yaml` tells vLLM it accepts exactly 768
  and nothing else.
* **Vector stores name their embedding model.** The server has no default, so
  creating a store without `embedding_model` fails with `Model 'None' not
  found`.
* **Citations.** With remote Milvus, OGX gives the model each passage's internal
  document id rather than its file id, and OGX's citation parser only
  recognises file ids, so Responses API answers have empty `annotations` and an
  inline `<|...|>` marker instead. [demo-rag-on-rhoai](../demo-rag-on-rhoai)'s
  `ask.py` turns the markers into page names; the playground shows them as
  numbered citations.
* **If the OGXServer stays `Initializing` after a change.** After several
  failed starts the operator can leave a `rag-ogx` Deployment it no longer
  owns, and stop updating it. Check with `oc get deploy rag-ogx -n rag -o
  jsonpath='{.metadata.ownerReferences}'`: if that prints nothing, delete the
  Deployment (`oc delete deploy rag-ogx -n rag`) and the operator recreates
  it.

## Clean Up

```bash
oc delete -f mcp-server/mcpserver.yaml -f mcp-server/buildconfig.yaml --ignore-not-found
oc delete -f ogx-server.yaml -f ogx-config.yaml
oc delete -f embedding-model.yaml
oc delete -f milvus.yaml -f postgres.yaml
oc delete -f namespace.yaml
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"ogx":{"managementState":"Removed"}}}}'
```

Revoke the `ogx-server` MaaS API key if you no longer need it (see
[openshift-ai-maas](../openshift-ai-maas)). If nothing else uses them, undo the
playground settings:

```bash
oc patch odhdashboardconfig odh-dashboard-config -n redhat-ods-applications --type merge \
  -p '{"spec":{"dashboardConfig":{"modelAsService":false,"externalVectorStores":false}}}'
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"trustyai":{"managementState":"Removed"}}}}'
```
