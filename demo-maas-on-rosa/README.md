# Model as a Service (MaaS) on ROSA

This demo shows Model as a Service (MaaS) on Red Hat OpenShift Service on AWS
(ROSA) from a consumer's point of view. Two Jupyter notebooks create a
time-limited API key for a subscription tier, list the models it can use, and
send chat completion requests to an OpenAI-compatible endpoint, one against a
chat model in your subscription (for example Granite 4.1 30B from
`../demo-claude-via-open-source-models/`) and one against a simulator. Teams can use self-hosted models
through a familiar API with per-key access control. It is here to show ROSA
running shared, governed model endpoints for internal users. It assumes MaaS is
already deployed.

Tested: 2026-12-10, ROSA HCP 4.22.12, RHOAI 3.5.5, on `openshift-ai-maas/`, in an OpenShift AI workbench created by a person in the dashboard. 2026-12-15, RHOAI 3.5.6: the simulator notebook too, run by a person in the workbench (against Granite 4.1 30B, set in `MAAS_MODEL`, as no simulator model was deployed). 2026-12-16, RHOAI 3.5.6: the notebooks' three API calls (key at `/v1/api-keys` on `claude-code-demo-subscription`, model list, chat completion with Granite) replayed with curl from a laptop, not in a workbench.

## Overview

* **MaaS API** -- An OpenAI-compatible model-serving endpoint running on ROSA, providing API key management and chat completions.
* **Two notebooks** -- `oss-gpt-demo.ipynb` (any chat model in your subscription, chosen with `MAAS_SUBSCRIPTION` and `MAAS_MODEL`; without them it falls back to its original defaults, the GPT OSS 20B model and the `gpt-oss-20b-premium` subscription) and `simulator-demo.ipynb` (the same notebook, defaulting to `claude-code-demo-subscription`; set `MAAS_SUBSCRIPTION` and `MAAS_MODEL` for a simulator model, which this repo does not deploy).
* **Three-step workflow** -- (1) Generate an API key, (2) List available models and extract the serving URL, (3) Submit chat completion requests.

## Prerequisites

* A ROSA cluster with [`../openshift-ai-maas/`](../openshift-ai-maas/) deployed
  (OpenShift AI Models-as-a-Service), and at least one model with a MaaS
  subscription and auth policy, for example from
  [`../demo-claude-via-open-source-models/`](../demo-claude-via-open-source-models/)
  (this README uses its `claude-code-demo-subscription` and `claude-code-demo-auth`).
* `oc` logged in as a cluster administrator, to grant the workbench access.

The notebooks run in an OpenShift AI workbench inside the cluster and
authenticate as the workbench's ServiceAccount, so nothing runs on your laptop.

## How to Run the Demo

### 1. Create a workbench

Create the workbench in the OpenShift AI dashboard (`https://rh-ai.<cluster-domain>`).
There is no `oc` way here: a workbench is a `Notebook` resource that the
dashboard fills with its own annotations (image, authentication, routing), and
writing one by hand has not been tested on RHOAI 3.5.

1. **Projects > Create project**, for example `maas-notebook-demo`.
2. **Create workbench** in it, for example `maas-demo`, with a standard Jupyter
   data science image, size Small, and these **environment variables**:
   * `MAAS_URL`: the MaaS hostname, `maas.<cluster-domain>`
   * `MAAS_SUBSCRIPTION`: the subscription to create a key for, for example
     `claude-code-demo-subscription`
   * `MAAS_MODEL`: the model to call, for example
     `publishers/claude-code-demo/models/granite-4-1-30b`. Without it the notebook
     uses the first model listed, which your key may not be allowed to use.
3. **Open** the workbench and clone this repository (**Git > Clone a
   Repository**), or upload the notebook.

### 2. Allow the workbench to use MaaS

The workbench runs as a ServiceAccount named after it. Add it to the
subscription and its auth policy:

```bash
SA_USER="system:serviceaccount:maas-notebook-demo:maas-demo"
oc patch maassubscription claude-code-demo-subscription -n models-as-a-service \
  --type merge -p "{\"spec\":{\"owner\":{\"users\":[\"$SA_USER\"]}}}"
oc patch maasauthpolicy claude-code-demo-auth -n models-as-a-service \
  --type merge -p "{\"spec\":{\"subjects\":{\"users\":[\"$SA_USER\"]}}}"
```

These replace any `users` already listed there; add them to the list if you
have some. MaaS caches subscription owners, so the first key request can fail
with `Unable to resolve a subscription` for about 90 seconds.

### 3. Run the notebook

Open `demo-maas-on-rosa/notebooks/oss-gpt-demo.ipynb` and run the cells in
order:

1. **Generate API Key**: creates a one-hour MaaS API key at `/v1/api-keys`
   with the workbench's ServiceAccount token.
2. **List Models**: queries `/v1/models` and picks `MAAS_MODEL`.
3. **Chat Completion**: sends a prompt to `/v1/chat/completions` and prints the
   response, including the model's reply and token usage.

`notebooks/simulator-demo.ipynb` is the same notebook for MaaS setups that have
a simulator model. This repo deploys none, so its default subscription is
`claude-code-demo-subscription`; point `MAAS_SUBSCRIPTION` and `MAAS_MODEL` at
your simulator's subscription and model to use one.

## Notes

* The notebooks verify the MaaS route's TLS certificate. On ROSA the default
  ingress certificate is publicly trusted, so no extra setup is needed.
* `MAAS_URL` is required: the notebooks stop with an error if it is not set.
* Set `OC_TOKEN` to use another OpenShift token instead of the workbench's
  ServiceAccount token, for example to run the notebook outside the cluster.

## Clean Up

The API keys expire after an hour. Remove the workbench's access and its
project:

```bash
oc patch maassubscription claude-code-demo-subscription -n models-as-a-service \
  --type json -p '[{"op": "remove", "path": "/spec/owner/users"}]'
oc patch maasauthpolicy claude-code-demo-auth -n models-as-a-service \
  --type json -p '[{"op": "remove", "path": "/spec/subjects/users"}]'
oc delete project maas-notebook-demo
```
