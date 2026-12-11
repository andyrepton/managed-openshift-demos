# Stage Script: Model as a Service (MaaS) on ROSA

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes the README's prerequisites are deployed and its Steps 1 and 2 (the
workbench and its access grants) are done.

Live part: about 4 minutes with the optional dashboard, 3 without. The
notebook's calls answer in under a second, the chat completion in about 3
seconds (measured through the MaaS API, 2026-12-11); the rest is talk.

The audience sees MaaS from a consumer's side: a data scientist in an
OpenShift AI workbench gets a time-limited key, sees which models it may use,
and calls one through an OpenAI-compatible API. Nothing runs on your laptop.

## The day before

1. Check the prerequisites are deployed: [`../openshift-ai-maas/`](../openshift-ai-maas/README.md)
   (including its Verify section) and at least one model with a MaaS
   subscription and auth policy, for example from
   [`../demo-claude-via-open-source-models/`](../demo-claude-via-open-source-models/README.md)
   (`claude-code-demo-subscription`, `claude-code-demo-auth`, model
   `publishers/claude-code-demo/models/qwen3-8-27b`).
2. Run the README's [Step 1](README.md#1-create-a-workbench): project
   `maas-notebook-demo`, workbench `maas-demo` with the `MAAS_URL`,
   `MAAS_SUBSCRIPTION` and `MAAS_MODEL` environment variables, and the
   notebook cloned or uploaded.
3. Run the README's [Step 2](README.md#2-allow-the-workbench-to-use-maas) to
   add the workbench's ServiceAccount to the subscription and the auth policy.
   Wait about 90 seconds afterwards: MaaS caches subscription owners, and the
   first key request fails with `Unable to resolve a subscription` until then.
4. Rehearse the script below once, all three cells. Re-running it only creates
   another one-hour key, so there is nothing to reset.

## 15 minutes before you go on

Run these and check each result:

```bash
# You are logged in as a cluster administrator: prints your admin user.
oc whoami

# The model is served: the qwen3-8-27b MaaSModelRef is not Pending.
# (On a single GPU node Granite's stays Pending; that is expected.)
oc get maasmodelrefs -n claude-code-demo

# The workbench's ServiceAccount is still granted: both print
# ["system:serviceaccount:maas-notebook-demo:maas-demo"].
oc get maassubscription claude-code-demo-subscription -n models-as-a-service \
  -o jsonpath='{.spec.owner.users}{"\n"}'
oc get maasauthpolicy claude-code-demo-auth -n models-as-a-service \
  -o jsonpath='{.spec.subjects.users}{"\n"}'

# The workbench is running: its pod is Running.
oc get pods -n maas-notebook-demo

# The MaaS API answers and enforces auth: prints 401.
CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')
curl -s -o /dev/null -w '%{http_code}\n' "https://maas.${CLUSTER_DOMAIN}/v1/models"

# Telemetry is on, for the usage dashboard: prints true.
oc get maastenantconfig default-tenant -n models-as-a-service -o jsonpath='{.spec.telemetry.enabled}{"\n"}'
```

Then pre-warm the usage dashboard: usage reaches it a few minutes after the
requests (Limitador, then the OpenTelemetry collector, then the RHOAI
Prometheus), so on stage it cannot show the request you just made.

1. In the workbench, run all three notebook cells once now.
2. About 5 minutes later, check the tokens arrived. Expect a line with the
   model and the user `system:serviceaccount:maas-notebook-demo:maas-demo`:

   ```bash
   oc exec -n redhat-ods-monitoring prometheus-data-science-monitoringstack-0 -c prometheus -- \
     curl -sk --get https://localhost:9090/api/v1/query \
     --data-urlencode 'query=sum by (model, user) (authorized_hits_total{user!=""})' \
     | jq '.data.result[] | {model: .metric.model, user: .metric.user, tokens: .value[1]}'
   ```

3. Open the dashboard (tab 3 below) and check the workbench's usage shows.
   Pick a time range that covers the pre-warm run (for example the last
   hour), so its usage is still on screen during the talk.

4. Clear the notebook's outputs, so the audience sees each cell run fresh.

If the key cell fails, see the README's Step 2 (the grants, and the 90 second
cache) now, not on stage.

Also check:

* You are logged in to the OpenShift AI dashboard (`https://rh-ai.<cluster-domain>`)
  in the browser, and the session will not expire during the talk.
* The workbench is open and its kernel is idle.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | OpenShift AI dashboard, **Projects > maas-notebook-demo**, workbench `maas-demo` | The workbench, Running |
| 2 | The workbench (JupyterLab), `demo-maas-on-rosa/notebooks/oss-gpt-demo.ipynb` | Three code cells, outputs cleared |
| 3 | OpenShift AI dashboard, **Observe & monitor > Dashboard** (optional step) | Token usage per user and model, from the pre-warm run |

Zoom the browser so the back row can read the notebook output.

Do not print the `api_key` variable on screen: the notebook never prints it,
keep it that way.

## Running it

### 1. Set the scene (tab 1)

Show the project and its workbench.

> "This is OpenShift AI on ROSA. I'm a data scientist with a workbench, a
> Jupyter environment running inside the cluster. The platform team runs the
> models centrally, as a service. I don't need a GPU or a model of my own;
> I need a key and an endpoint."

Point out that the workbench was given three environment variables: the MaaS
hostname, the subscription and the model.

<!-- time: about 30 s of talk (estimated) -->

### 2. Get a key (tab 2, cell 1)

Run the first cell. It prints `Configured MAAS_URL: ...` and then
`Key generated successfully.`

> "No ticket, no shared secret in a wiki. The notebook signs in as the
> workbench's own identity and asks MaaS for an API key on a subscription.
> The key lasts one hour."

* The subscription is the governance point: the platform team decides who
  may use which models, with token limits per subscription.
* A key is bound to one subscription when it is created.

<!-- time: 0.4 s to create the key (measured through the API, 2026-12-11), about 30 s with talk (estimated) -->

### 3. See which models I may use (tab 2, cell 2)

Run the second cell. It prints the model list from `/v1/models`, then the
chosen model:

* `-> Target Model ID: publishers/claude-code-demo/models/qwen3-8-27b`
* `-> Extracted Model URL: ...`

> "This is an OpenAI-compatible model list. Any tool that speaks the OpenAI
> API can use these models, from notebooks to coding assistants."

<!-- time: 0.35 s to list the models (measured through the API, 2026-12-11), about 30 s with talk (estimated) -->

### 4. Ask the model (tab 2, cell 3)

Run the third cell. It sends "What is a fish?" to `/v1/chat/completions` and
prints the full response.

With Qwen 3.8 a two-sentence answer comes back in about 3 seconds (measured
through the same MaaS API, 2026-12-11); the reply fits on screen.

Point at two parts of the response:

* The model's reply, under `choices`.
* `usage`: prompt and completion tokens. That is what the subscription's
  token limits count, and what the dashboard shows per user.

> "A self-hosted open model, running on GPUs in our own ROSA cluster, behind
> a standard API, with per-key access control. The prompt never left our
> cluster."

<!-- time: about 3 s for the answer (measured through the API, 2026-12-11), about 60 s with talk (estimated) -->

### 5. Optional: who used what (tab 3)

Show the usage dashboard: authorized calls and token usage per user and
model. Point at the workbench's ServiceAccount from the pre-warm run.

> "And the platform team sees who used which model, and how many tokens. The
> request I just made shows up here a few minutes later."

<!-- time: about 45 s, browser only (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| What happens when a key expires? | Requests with it fail; the user creates a new one. The notebook's keys last one hour. |
| Can I use a model my subscription does not include? | No. A key is bound to one subscription, and requests for a model outside it are refused (403). |
| Does removing a user revoke their access at once? | Not on its own: a key keeps the groups its owner had when it was created. Revoke their keys as well. |
| Which tools can use this? | Anything that speaks the OpenAI API: the README's prerequisite demo uses it from LiteLLM and coding assistants. |
| Is the per-user tracking a privacy concern? | It records the user on every request (`captureUser`). Check GDPR and privacy requirements before enabling it in production. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| Cell 1 fails with `Unable to resolve a subscription` | The grants are new or were changed: MaaS caches owners for about 90 seconds. Talk about subscriptions for a minute and run it again |
| Cell 1 fails with 401 or 403 | The workbench's ServiceAccount is no longer in the subscription or auth policy. Explain the steps and move on; re-run the README's Step 2 afterwards |
| Cell 2 raises `MAAS_MODEL=... is not offered` | The model is not served right now. Show the list it printed and explain the selection; check `oc get maasmodelrefs -n claude-code-demo` afterwards |
| Cell 3 hangs | The model is slow or down. Interrupt the kernel, explain the response format and the `usage` block from the rehearsal |
| The dashboard is empty | Usage takes a few minutes to arrive. Skip the step and show the Prometheus query output from your pre-warm check instead |

## After the talk

Nothing to reset: the keys expire after an hour. Run the README's
[Clean Up](README.md#clean-up) if this was the last run.
