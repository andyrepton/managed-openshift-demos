# RAG on OpenShift AI: Ask Red Hat Documentation

This demo loads ten pages of Red Hat OpenShift Service on AWS (ROSA)
documentation into the RAG server from [openshift-ai-rag](../openshift-ai-rag)
and answers questions from them with Granite, citing the page each answer came
from. It shows the RAG path Red Hat documents for OpenShift AI (OGX with a
Milvus vector database), running entirely on the cluster with a model the
cluster serves, and a check that an answer really came from the documents
rather than from the model's memory.

Tested: 2026-12-16, ROSA HCP 4.22.12, RHOAI 3.5.6: ingest, ask and check as written; check 5/5 on four runs.

## Prerequisites

* [openshift-ai-rag](../openshift-ai-rag) set up and its Verify passing.
* Python 3.10 or later, and `curl`, on your machine. macOS's own `python3` is
  3.9: install a newer one (for example `brew install python@3.12`) and use
  `python3.12` in place of `python3` below.

## Setup

Run these from this folder. Keep the port-forward running in a second terminal
for the whole demo:

```bash
oc port-forward -n rag svc/rag-ogx-service 8321:8321
```

Install the scripts' two libraries in a virtual environment:

```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
```

## Run the demo

### 1. Load the documentation

[`documents.txt`](documents.txt) lists ten ROSA documentation topics on
docs.redhat.com: prerequisites, account roles, creating a cluster, egress
zero, machine pools, break glass credentials, deleting a cluster and supported
instance types.

```bash
python ingest.py
```

```
store vs_... redhat-docs: 10 completed, 0 failed, 0 skipped
```

It takes about 3 minutes. For each page it fetches the page with `curl`, keeps
only the topic text (no site navigation), uploads it to OGX and attaches it to
the `redhat-docs` vector store, where OGX splits it into chunks of about 800
tokens and stores their embeddings in Milvus. It waits 10 seconds between page
fetches, as docs.redhat.com's `robots.txt` asks. Running it again skips the
pages already in the store (`0 completed, 0 failed, 10 skipped`). It exits
with code 1 and names the page if any page fails.

### 2. Ask a question

```bash
python ask.py "What are the minimum and maximum validity periods of a ROSA break glass credential?"
```

```
The minimum validity period for a ROSA break-glass credential is **10 minutes**, and the maximum validity period is **24 hours**.

Sources: install-rosa_hcp_sts_creating_a_break_glass_cred_cli.md
Searched: install-rosa_hcp_sts_creating_a_break_glass_cred_cli.md, install-rosa_hcp_deleting_cluster.md, ...
```

The answer takes 2 to 5 seconds. `ask.py` sends one Responses API request with
the `file_search` tool on the `redhat-docs` store: OGX searches Milvus, passes
the best passages to Granite (through MaaS), and Granite answers from them.
`Sources` is the page the answer cites, `Searched` the pages the search
returned.

Try a question the pages cannot answer, such as *"What is the capital of
France?"*: Granite says the documents do not contain it.

### 3. Check the answers

[`questions.yaml`](questions.yaml) holds five questions whose answers are each
on exactly one of the pages, with the words a correct answer contains.

```bash
python check_answers.py
```

```
PASS: What are the minimum and maximum validity periods of a ROSA break glass credential?
PASS: Which rosa create cluster flag makes a cluster with egress zero?
PASS: After deleting a ROSA cluster, which AWS IAM resources do I still need to remove?
PASS: On a multi-AZ ROSA cluster, what rule applies to the --replicas value of a new machine pool?
PASS: What command creates the account-wide IAM roles for ROSA with hosted control planes?
5 passed, 0 uncited, 0 failed, of 5
```

It takes about 30 seconds. A question passes when the answer has the expected
words and cites the expected page. Granite leaves the citation out of about
one correct answer in ten: if the search did return the expected page, that
question shows as `UNCITED` and does not fail the run. Anything else fails it,
including an answer with the right words but without the right page, which
means the answer did not come from the documents. Without the `file_search`
instructions in `ask.py`, Granite answered four of the five from memory, and
wrongly.

### 4. Ask in the Gen AI playground (optional)

The same documents can be used from the RHOAI dashboard: follow
[openshift-ai-rag's Gen AI playground](../openshift-ai-rag#gen-ai-playground)
and select the `redhat-docs` store. The playground shows the citation as
`[1]`.

### 5. Ask OpenShift Lightspeed (optional)

Lightspeed can search the same documents through the RAG MCP server:

1. Deploy it with [openshift-ai-rag's MCP server section](../openshift-ai-rag#mcp-server-for-lightspeed).
2. Set up [demo-lightspeed-tuning](../demo-lightspeed-tuning) with
   `olsconfig-with-mcp-server.yaml`, which lists the `rag-docs` server.
3. In the console's Lightspeed panel ask *"Which rosa create cluster flag
   makes a cluster with egress zero?"*. Lightspeed calls `search_redhat_docs`
   by itself and answers `--properties zero_egress:true`, naming the page; the
   call shows in its log:

```bash
oc logs -n openshift-lightspeed deploy/lightspeed-app-server -c lightspeed-service-api \
  | grep rag-docs
```

## Notes

* **Why ROSA pages.** ROSA documentation is published as topic pages under
  `docs.redhat.com/.../red_hat_openshift_service_on_aws/current/`. On
  2026-12-16 the RHOAI 3.5 documentation chapters returned 404 there (the
  same chapters for 3.4 did not), so the demo uses ROSA only. Any
  docs.redhat.com topic page works in `documents.txt`.
* **Fetching docs.redhat.com.** The site answers `curl` and browsers but
  refuses most other HTTP clients, so `ingest.py` runs `curl`.
* **Citations.** OGX on RHOAI 3.5.6 returns no citation annotations with
  remote Milvus (see [openshift-ai-rag's Notes](../openshift-ai-rag#notes)).
  `ask.py` reads the model's inline citation markers instead, and uses real
  annotations when a later OGX returns them.
* **Changing the scripts.** `python -m pytest tests` runs their tests against
  a fake OGX server (`pip install pytest` first).

## Clean Up

Delete the uploaded pages, then the vector store (which removes its Milvus
collection; deleting the store alone leaves the files), then stop the
port-forward:

```bash
VS=$(curl -s localhost:8321/v1/vector_stores | jq -r '.data[] | select(.name=="redhat-docs") | .id')
for F in $(curl -s "localhost:8321/v1/vector_stores/$VS/files?limit=100" | jq -r '.data[].id'); do
  curl -s -X DELETE localhost:8321/v1/files/$F | jq -r '"\(.id) \(.deleted)"'
done
curl -s -X DELETE localhost:8321/v1/vector_stores/$VS | jq .deleted
deactivate; rm -rf .venv
```

Then [openshift-ai-rag's Clean Up](../openshift-ai-rag#clean-up) if you are
done with the server.
