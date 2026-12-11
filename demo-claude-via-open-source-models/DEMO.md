# Stage Script: Claude Code with Open Source Models on ROSA / ARO

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to type and what to say. Setup, the reasons
behind each step, troubleshooting and clean up are in the [README](README.md).
Everything here assumes [`../openshift-ai-maas/`](../openshift-ai-maas/) is
deployed and the README's Steps 1 to 7 are done, including the Step 7 tests.

Live part: about 4 minutes. The three Claude Code tasks took 34, 58 and
42 seconds on the cluster (Qwen 3.8 27B INT4, measured 2026-12-11), within
the Summit script's 60 seconds each; the switchover to Claude on Vertex AI
answers in about 3 seconds.

The audience watches one terminal running Claude Code. The demo files it works
on are in [`stage-demo/`](stage-demo/): a small FastAPI service
([`stage-demo/app.py`](stage-demo/app.py)) with planted bugs, its
[`stage-demo/README.md`](stage-demo/README.md), and a sales CSV
([`stage-demo/data.csv`](stage-demo/data.csv)).

## The day before

1. Check the README's Steps 1 to 7 still pass, including the Step 7 warm-up
   and the Granite and Qwen tests. A model on a new GPU node takes about 17
   minutes to become READY, so do not leave this until the day.
2. Rehearse the script below once, in a fresh copy of the demo files (see the
   next section), so the rehearsal does not change `stage-demo/`.
3. Check the switchover in step 5 works on the stage laptop: in a normal
   terminal, run `claude` and check `/status` shows Claude on Vertex AI (your
   usual login). The demo has two logins: the cluster's LiteLLM key for the
   open-source models, and Vertex AI for Claude.

## 15 minutes before you go on

From the repo root, check the cluster side:

```bash
cd demo-claude-via-open-source-models

# You are logged in to the right cluster.
oc whoami

# Both models are READY True (only qwen3-8-27b on a single GPU node).
oc get llminferenceservice -n claude-code-demo

# The LiteLLM gateway pod is Running.
oc get pods -n claude-code-demo -l app=litellm-gateway
```

Make a fresh copy of the demo files, so each run starts from the planted bugs
and nothing from the last run (such as the script step 2 writes) is left over.
Copy only the three demo files, so the model sees nothing else in the folder.

```bash
STAGE_DIR=$(mktemp -d)
cp stage-demo/app.py stage-demo/data.csv stage-demo/README.md "$STAGE_DIR"/

# The off-by-one bug is in place: prints the "for i in range(1, len(products)):" line.
grep -n 'range(1, len(products))' "$STAGE_DIR/app.py"
```

In the terminal you will present from, set up the cluster connection. A
laptop set up for Claude on Vertex AI silently uses Vertex instead of the
cluster, so `cluster_claude` starts Claude Code without the Vertex AI variables,
in a subshell: your terminal keeps them for the switchover in step 5, and the
key never appears on a command line. The LiteLLM key is the one you saved in
the README's Step 6; `read -rs` keeps it off the screen:

```bash
LITELLM_URL="https://$(oc get route litellm-gateway -n claude-code-demo -o jsonpath='{.spec.host}')"
read -rs LITELLM_KEY   # paste the LiteLLM key, then Enter
[ -n "$LITELLM_KEY" ] || echo "KEY MISSING"
echo "$LITELLM_URL"
# https://litellm-gateway-claude-code-demo.apps.<cluster-domain>

cluster_claude() {
  ( unset CLAUDE_CODE_USE_VERTEX ANTHROPIC_VERTEX_PROJECT_ID CLOUD_ML_REGION
    export ANTHROPIC_BASE_URL="$LITELLM_URL" ANTHROPIC_API_KEY="$LITELLM_KEY"
    claude --model claude-opus-4-20250514 )
}
```

Warm up the model the demo uses. `claude-opus-4-20250514` is mapped to Qwen
(`qwen3-8-27b`) in `litellm-gateway/litellm-config.yaml`. The first request
after vLLM starts compiles CUDA graphs and can take 30 to 60 seconds; the key
goes to curl on stdin, not as an argument:

```bash
printf 'x-api-key: %s\n' "$LITELLM_KEY" \
  | curl -s -X POST "$LITELLM_URL/v1/messages" -H @- \
      -H "anthropic-version: 2023-06-01" -H "Content-Type: application/json" \
      -d '{"model": "claude-opus-4-20250514", "max_tokens": 16, "messages": [{"role": "user", "content": "Hi"}]}' \
  | jq -r '.content[0].text'
# A short greeting. Run it again until it answers in a few seconds.
```

Check Claude Code really uses the cluster, then exit it:

```bash
cd "$STAGE_DIR"
cluster_claude
```

```
/status
```

`Anthropic base URL` must show the LiteLLM route from the `echo` above. If it
shows nothing, or mentions Vertex AI, Claude Code is not using the cluster: fix
`LITELLM_URL` and `LITELLM_KEY` before going on. Then `/exit` and `clear` the
terminal. Leave the terminal in `$STAGE_DIR`.

Also check:

* The venue network (or VPN) can reach the LiteLLM route.
* The OpenShift AI console is logged in, if you want to show the usage
  dashboard during questions. Usage shows there a few minutes after the
  requests (see the README's [Usage Monitoring](README.md#usage-monitoring-maas)).

## On screen

| Window | What | Shows before the demo |
|:---|:---|:---|
| 1 | Terminal in `$STAGE_DIR`, with `LITELLM_URL`, `LITELLM_KEY` and `cluster_claude` set | An empty prompt |

Zoom the terminal so the back row can read it.

## Running it

### 1. Intro and connection proof (about 30 seconds in the Summit script)

Launch Claude Code on the cluster:

```bash
cluster_claude
```

Show it is connected to the cluster:

```
/status
```

Point at the Anthropic base URL:

> "This is hitting our own cluster, not the Anthropic API."

<!-- time: about 30 s (estimated: launch plus /status) -->

### 2. Code generation from a CSV (about 60 seconds in the Summit script)

Type:

```
Read data.csv and write a Python script that loads it and prints a summary: total sales per region and who the top performer is
```

This shows file reading (tool use) and code generation. The CSV is tiny, so
the answer is fast.

<!-- time: 34 s for Claude Code to answer (measured 2026-12-11, 4 turns) -->

### 3. Bug fix (about 60 seconds in the Summit script)

Type:

```
There's a bug in app.py: the GET /products/{id} endpoint doesn't return the first product. Find and fix it
```

The bug: `range(1, len(products))` skips index 0, so product ID 1 (Laptop) is
never returned. The model should spot it, explain it, and fix it with the Edit
tool.

<!-- time: 58 s for Claude Code to answer (measured 2026-12-11, 8 turns) -->

### 4. Add a feature from the README (about 60 seconds in the Summit script)

Type:

```
Read the README and add a health check endpoint to app.py that returns the total product count and whether the service is up
```

This reads one file to understand the context and edits another: the agentic
loop.

<!-- time: 42 s for Claude Code to answer (measured 2026-12-11, 5 turns) -->

### 5. The switchover (about 30 seconds in the Summit script)

Exit Claude Code (`/exit`), then start it the usual way, with your Vertex AI
login:

```bash
claude
```

```
/status
```

`/status` now shows Claude on Vertex AI instead of the cluster URL.

> "One command, and now I'm on Anthropic's Claude. Same tool, same workflow. When data sensitivity matters, point it at your
> cluster. When you need maximum quality, point it at Anthropic. Your team
> doesn't need to change anything."

<!-- time: about 3 s for Claude on Vertex AI to answer (measured 2026-12-11), about 30 s with the talking point (estimated) -->

## The bugs in app.py

Two planted issues for the model to find:

1. **Off-by-one in `get_product()`**: `range(1, len(products))` skips index 0,
   so product ID 1 (Laptop) is never returned. Fix: `range(len(products))`, or
   loop over the products directly.
2. **Route ordering**: `/products/low-stock` and `/products/total-value` are
   defined after `/products/{product_id}`, so FastAPI matches them as
   `product_id="low-stock"`. Fix: move them above the parameterised route. The
   model may or may not catch this one; bonus points if it does.

## Talking points while waiting for responses

* "The model weights never leave our infrastructure: no code, no prompts sent
  externally."
* "This is a 27 billion parameter model (Qwen3.8-27B, quantised to INT4)
  running on a single GPU inside OpenShift."
* "We're using Red Hat OpenShift AI's Models-as-a-Service for auth and token
  tracking."
* "Any open-source model works here. Swap Qwen for Llama, Granite, DeepSeek,
  whatever your team prefers." (Granite 4.1 30B is already deployed next to
  Qwen: `/model` and **Sonnet** switches to it without a restart.)

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| `/status` in step 1 shows no Anthropic base URL, or Vertex AI | `cluster_claude` or the LiteLLM variables are not set in this terminal. Exit, run the 15-minute setup block again, relaunch with `cluster_claude` |
| `400 Invalid model name` | The model ID is not mapped in `litellm-gateway/litellm-config.yaml`. Relaunch with `--model claude-opus-4-20250514` exactly; afterwards see the README's [Adding New Claude Model IDs](README.md#adding-new-claude-model-ids) |
| The first answer takes 30 to 60 seconds | vLLM was not warmed up. Use the talking points while it compiles; the next answers are fast |
| The model writes code but does not edit the file | Tool use quality varies with open-source models (README, Known Limitations). Ask it once more to apply the fix with the Edit tool, or move on to step 4 |
| A streamed answer stops halfway | See the README's [Troubleshooting](README.md#troubleshooting) ("Streaming responses cut off") afterwards; on stage, move on |

## After the talk

Nothing on the cluster to reset. The edits happened in `$STAGE_DIR`, so
`stage-demo/` is unchanged; make a new copy for the next run. Run the README's
[Cleanup](README.md#cleanup) if this was the last run.
