# Stage Script: Tuning OpenShift Lightspeed for Better Tool Calling

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to type and what to say. Setup, the reasons
behind each setting, RBAC and external MCP servers are in the
[README](README.md). Everything here assumes the README's Setup is done with
the tuned config (`olsconfig-tuned.yaml`) applied.

Live part: about 4 minutes. Lightspeed's answer takes about 7 seconds
(measured through its API, 2026-12-11); the rest is talk.

The audience sees Lightspeed, the AI assistant in the OpenShift console,
answer a question from live cluster data through a tool call, backed by a
self-hosted model. Then you show what changed between the default and the
tuned config to make that work, and why tool calls fail without it. You do not
switch configs on stage: the comparison is a `diff` in the terminal.

## The day before

1. Run the README's [Setup](README.md#setup): the operator, the
   `llm-credentials` Secret (from `read -rs` and stdin), the tuned
   `OLSConfig`, and the RBAC binding for the group you will present as.
2. Check the model behind Lightspeed is served. The README's Setup points at
   Granite (`granite-4-1-30b`) from
   [`../demo-claude-via-open-source-models/`](../demo-claude-via-open-source-models/README.md),
   but on a single GPU node only Qwen runs and Granite's MaaSModelRef stays
   `Pending`. The verified runs (2026-12-10 and 2026-12-11) used Granite 4.1
   30B, as the README's Setup does, so the stage cluster needs both models.
3. Rehearse the question below once in the console. It reads the cluster and
   changes nothing, so there is nothing to reset.

## 15 minutes before you go on

Run these from the demo folder and check each result:

```bash
# You are logged in: prints the user you will present as.
oc whoami

# The operator is installed: one line, Succeeded.
oc get csv -n openshift-lightspeed | grep lightspeed-operator

# Lightspeed is running: every pod Running or Completed.
oc get pods -n openshift-lightspeed

# The tuned config is the one applied: prints 4096 (the default config has 2048).
oc get olsconfig cluster -o jsonpath='{.spec.llm.providers[0].models[0].parameters.maxTokensForResponse}{"\n"}'

# The model and endpoint it uses: a model name, and a https://maas.<cluster-domain>/... URL.
oc get olsconfig cluster -o jsonpath='{.spec.ols.defaultModel}{"\n"}{.spec.llm.providers[0].url}{"\n"}'

# That model is served: its MaaSModelRef is not Pending.
oc get maasmodelrefs -n claude-code-demo

# The credentials Secret exists (this does not print the key).
oc get secret llm-credentials -n openshift-lightspeed

# Users are allowed in: a lightspeed ClusterRoleBinding is listed.
oc get clusterrolebindings | grep lightspeed

# The answer to expect on stage: note the number of Running pods.
oc get pods -n claude-code-demo
oc get pods -n claude-code-demo --field-selector=status.phase=Running --no-headers | wc -l
```

Check Lightspeed is ready: `ApiReady` and `ConsolePluginReady` must be `True`
(`AgenticConsolePluginReady` and `AlertsAdapterReady` are optional features and
stay `False`). Asking the stage question once in the console also proves the
MaaS key in `llm-credentials` still works.

```bash
oc get olsconfig cluster -o jsonpath='{range .status.conditions[*]}{.type}={.status}{"\n"}{end}' | grep -E 'ApiReady|ConsolePluginReady'
# ConsolePluginReady=True
# ApiReady=True
```

The `claude-code-demo` namespace also holds model download Jobs, whose pods
end `Completed`. If Lightspeed counts those too, its number is higher than the
`Running` count: know both numbers before you go on.

Then ask the stage question once in the console (see step 2) and check the
answer matches the count. If it answers from memory or says it cannot reach
the cluster, see the README's [Why Tool Calls Fail](README.md#why-tool-calls-fail)
now, not on stage.

Also check:

* You are logged in to the OpenShift console in the browser as the user you
  will present as, and the session will not expire during the talk.
* Start a new Lightspeed conversation, so the rehearsal's answer is not on
  screen (from the Lightspeed panel).

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | OpenShift console, with the Lightspeed chat open | An empty conversation |
| 2 | Terminal in `demo-lightspeed-tuning` | |

The Lightspeed panel opens by itself when the console loads (checked
2026-12-11).

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. Set the scene (tab 1)

> "This is OpenShift Lightspeed, the AI assistant built into the OpenShift
> console. The model behind it is not a public cloud service: it is an open
> model served by OpenShift AI, in our own cluster, through Models as a
> Service."

<!-- time: about 30 s of talk (estimated) -->

### 2. Ask about the live cluster (tab 1)

Type:

```text
How many pods are running in the claude-code-demo namespace right now? Use the cluster tools.
```

> "A model on its own can't know this: the answer changes every minute. To
> get it right, Lightspeed has to call a tool against the cluster's API and
> read the result."

When it answers, point at:

* The number: the same as your check in the terminal before the talk.
* The tool call, `pods_list_in_namespace`, if the panel shows it.

> "And it ran with my permissions. A user who may not list pods in that
> namespace gets an answer saying so, not the data."

Through Lightspeed's API the answer took 7 seconds (2026-12-11). In the console it answered
correctly without asking you to approve the tool call: with
`approvalType: tool_annotations`, read-only tools like this one run without a
prompt (checked 2026-12-11).

<!-- time: about 7 s for the answer (measured through the API, 2026-12-11), about 60 s with talk (estimated) -->

### 3. What changed: default against tuned (tab 2)

Run:

```bash
diff olsconfig-default.yaml olsconfig-tuned.yaml
```

> "Out of the box, tool calling with a self-hosted model is hit and miss.
> These are the changes that made that answer work."

Walk down the diff, one line each:

* `maxTokensForResponse: 2048` to `4096`: room for the tool call's JSON, so
  it is not cut off halfway.
* `toolBudgetRatio: 0.3`: less of the context spent on tool descriptions,
  more left for the conversation, with only a few tools.
* `querySystemPrompt`: tells the model to always use the tools for live
  cluster state instead of answering from memory. The README calls this the
  single biggest lever.
* `maxIterations: 10`: room to chain calls, for example list, then get, then
  describe.
* `toolFilteringConfig` (and the `ToolFiltering` feature gate): a less
  aggressive pre-filter, so the right tool still reaches the model.
* `mcpKubeServerConfig.timeout: 120`: slow or large list calls do not time
  out.

<!-- time: the diff prints instantly (37 lines), about 75 s of talk (estimated) -->

### 4. Why tool calls fail (tab 2)

Sum up from the README's [Why Tool Calls Fail](README.md#why-tool-calls-fail):

> "When Lightspeed's tool calls fail, it is usually one of a few
> things: the response budget is too small and the tool call is cut off, the
> filter hides the right tool, the prompt doesn't tell the model to use tools,
> the iteration limit stops a chain halfway, or a timeout hits on a slow
> cluster. Each one is a setting in this one resource, the OLSConfig."

> "It is all configuration, applied with `oc apply`, like everything else
> in OpenShift."

<!-- time: about 60 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Which model is this? | IBM Granite 4.1 30B, served by vLLM through OpenShift AI Models-as-a-Service on this cluster. Any model with good tool calling support works, for example Granite, Llama 3.1+ or Mistral. |
| Can it reach other systems, not just the cluster? | Yes, through external MCP servers in `spec.mcpServers`. Tested with an MCP server OpenShift AI runs in the cluster (`../openshift-ai-mcp-server`, no authentication); servers that need an authentication header are configured the same way, but that was not tested. |
| Who can use Lightspeed? | Only users bound to the operator's `lightspeed-operator-query-access` ClusterRole. The operator binds nobody by default; `rbac.yaml` binds a group. |
| Does it see more than I can? | No. Tool calls run with the asking user's own permissions. |
| Why `openai` as the provider type? | MaaS exposes an OpenAI-compatible API. The README suggests `rhoai_vllm` when the model is on the same cluster. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| "You do not have sufficient permissions to access OpenShift Lightspeed." | Your user is not in the bound group. Go to step 3 and explain the config from the diff; fix the RBAC binding afterwards (README [RBAC](README.md#rbac-granting-user-access)) |
| It answers from memory, or with a wrong number | Ask once more with "Use the cluster tools." If it still misses, turn it into the point of step 4: this is what a failed tool call looks like |
| It does not answer at all | The model behind MaaS may be down. Go to step 3 and explain the diff; check `oc get maasmodelrefs -n claude-code-demo` afterwards |
| The number differs from your check by the Completed pods | It counted the finished Job pods too. Say so: both numbers are right for their question |

## After the talk

Nothing to reset: the demo only reads the cluster. To leave the cluster on the
default config instead, see the README's
[Switching Between Configs](README.md#switching-between-configs).
