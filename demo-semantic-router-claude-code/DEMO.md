# Stage Script: Claude Code with vLLM Semantic Router on OpenShift AI

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to type and what to say. Setup, the reasons
behind each step, troubleshooting and clean up are in the [README](README.md).
Everything here assumes the README's Steps 1 to 4 and its
[Testing](README.md#testing) section are done, on top of
[`../openshift-ai-maas/`](../openshift-ai-maas/) and
[`../demo-claude-via-open-source-models/`](../demo-claude-via-open-source-models/).

Live part: about 4 minutes. Claude Code's answers took 27, 27, 9 and 33
seconds for steps 2 to 5 (measured 2026-12-11, with the gpt-oss-120b stand-in
as the frontier tier); the rest is talk.

The audience watches two terminals side by side: Claude Code on the right, and
on the left one line per model call showing which tier vLLM Semantic Router
(vSR) picked.

## The day before

1. Run the README's Verify and [Testing](README.md#testing) steps: an easy
   prompt answers from `local-qwen`, a hard one from the frontier tier.
2. Get the MaaS API key of a **non-admin** member of `claude-code-users` (see
   the prerequisite demo's Step 5), not cluster-admin's. Keep it with your
   credentials. A user added to the group just now cannot create a key for
   about 90 seconds.
3. The frontier tier is Red Hat's internal MaaS endpoint serving
   `gpt-oss-120b` (tier `frontier-gpt-oss` in `vsr/router-config.yaml`), a
   stand-in for a paid frontier model: say so if asked. Its key must be valid
   the day before (it returned 401 once until refreshed). Claude Code always
   streams, which works; buffered requests to this tier fail (README,
   decision 8).
4. Rehearse the walkthrough below once.

## 15 minutes before you go on

From the repo root, check the router and its gateway:

```bash
cd demo-semantic-router-claude-code

# You are logged in to the right cluster.
oc whoami

# The router is up and its complexity classifier loaded.
oc rollout status deploy/semantic-router -n semantic-router --timeout=5m
# deployment "semantic-router" successfully rolled out
oc logs -n semantic-router deploy/semantic-router -c router | grep complexity_classifier_initialized
# one log line

# The gateway in front of vSR enforces authentication.
oc wait --for=condition=Enforced authpolicy/semantic-router -n semantic-router --timeout=120s
# authpolicy.kuadrant.io/semantic-router condition met

# The frontier MaaSModelRef is Ready.
oc get maasmodelref -n claude-code-demo
```

Warm up both tiers. The first request after vLLM starts is slow, and the
frontier provider can be slow to answer its first request. `read -rs` keeps
the key off the screen, and the key goes to curl on stdin:

```bash
export SR_URL="https://$(oc get route semantic-router -n openshift-ingress -o jsonpath='{.spec.host}')"
read -rs MAAS_KEY && export MAAS_KEY   # paste the non-admin user's MaaS key, then Enter

# No key is refused.
curl -s -o /dev/null -w '%{http_code}\n' -X POST "$SR_URL/v1/messages" -d '{}'
# 401

# Send one prompt to vllm-sr-auto; print the status line and the tier vSR chose
ask() {
  printf 'Authorization: Bearer %s\n' "$MAAS_KEY" \
    | curl -sS -o /dev/null -D - -H @- \
        -H 'anthropic-version: 2023-06-01' -H 'Content-Type: application/json' \
        --data "$(jq -nc --arg p "$1" '{model: "vllm-sr-auto", max_tokens: 300, messages: [{role: "user", content: $p}]}')" \
        "$SR_URL/v1/messages" \
    | grep -i -E '^HTTP/|^x-vsr-selected-model'
}

ask "Give a brief definition of a hash map."
# HTTP/1.1 200 OK
# x-vsr-selected-model: local-qwen

ask "Compare several approaches to designing a distributed rate limiter across regions and justify the trade-offs."
# HTTP/1.1 200 OK
# x-vsr-selected-model: frontier-gpt-oss (with the committed stand-in)
```

Run both again until each answers quickly.

### Terminal 1: live routing decisions

Open the left terminal and start the log view. It prints one line per model
call: the decision vSR matched and the tier it picked.

```bash
oc logs -n semantic-router deploy/semantic-router -c router -f \
  | jq -R -r --unbuffered 'fromjson? | select(.msg == "routing_decision")
      | "\(.ts[11:19]) decision=\(if (.decision // "") == "" then "-" else .decision end) -> \(.selected_model)"'
```

The warm-up requests should show up as two lines, one `-> local-qwen` and one
`-> frontier-gpt-oss`.

### Terminal 2: Claude Code

Open the right terminal. A laptop set up for Claude on Vertex AI silently uses
that instead of the cluster, so unset those variables first. Use
`ANTHROPIC_AUTH_TOKEN`, not `ANTHROPIC_API_KEY`: the latter is sent as
`x-api-key`, which the gateway does not accept. Map all the default model
aliases, or Claude Code's background calls use Claude model IDs the gateway
does not know.

```bash
unset CLAUDE_CODE_USE_VERTEX CLOUD_ML_REGION ANTHROPIC_VERTEX_PROJECT_ID ANTHROPIC_API_KEY
export ANTHROPIC_BASE_URL="https://$(oc get route semantic-router -n openshift-ingress -o jsonpath='{.spec.host}')"
read -rs ANTHROPIC_AUTH_TOKEN && export ANTHROPIC_AUTH_TOKEN   # paste the MaaS key
[ -n "$ANTHROPIC_AUTH_TOKEN" ] || echo "KEY MISSING: Claude Code would fall back to your own login"
export ANTHROPIC_MODEL=vllm-sr-auto
export ANTHROPIC_DEFAULT_OPUS_MODEL=vllm-sr-auto
export ANTHROPIC_DEFAULT_SONNET_MODEL=vllm-sr-auto
export ANTHROPIC_DEFAULT_HAIKU_MODEL=vllm-sr-auto
cd "$(mktemp -d)" && claude
```

Check Claude Code really uses the cluster:

```
/status
```

The base URL must be the `semantic-router` route and the model
`vllm-sr-auto`. If it shows nothing, or mentions Vertex AI, Claude Code is not
using the cluster: fix the variables before going on. Claude Code logging
`unrecognized_model` for `vllm-sr-auto` is expected.

Leave Claude Code running: the walkthrough happens in this session. Each
session's first answer pauses while Claude Code retries a rejected request
(`defer_loading`, see the README's [Known limitations](README.md#known-limitations)).
On 2026-12-11 the first answer (step 2) took 27 seconds including that
retry, so no warm-up prompt is needed: skipping it keeps Terminal 1 and the
session history clean for step 2.

Also check:

* The venue network (or VPN) can reach the `semantic-router` route.

## On screen

| Window | What | Shows before the demo |
|:---|:---|:---|
| Left | Terminal 1, the routing log | The warm-up lines |
| Right | Terminal 2, Claude Code in an empty folder | The `/status` output |

Use a large font in both, so the back row can read them.

## Running it

Run these in one Claude Code session, in order. Each prompt stands on its own,
so you never have to refer to step numbers.

### 1. One URL, one model name

Type:

```
/status
```

Terminal 1 shows nothing.

> "One URL, one model name. The developer does not choose a model."

<!-- time: about 20 s (estimated: /status and talk) -->

### 2. Everyday coding stays local

Type:

```
Create hello.py that prints today's date, then run it.
```

Terminal 1 shows `decision=everything_else -> local-qwen`, one line per tool
call.

> "Everyday coding runs on the open-source model on your own GPUs, at no
> per-token cost."

<!-- time: 27 s for Claude Code to finish (measured 2026-12-11, 3 tool turns, all local-qwen) -->

### 3. Hard reasoning escalates

Type:

```
Compare three architectures for a multi-region rate limiter and justify the trade-offs.
```

Terminal 1 shows `decision=hard_to_frontier -> frontier-gpt-oss` (with the
committed stand-in; the tier name changes with the frontier model).

> "The router recognised a hard reasoning task and escalated it to the
> frontier model, with no change on the developer's side."

For questions: an escalated request carries the conversation so far, code
included, to the frontier provider.

<!-- time: 27 s for the frontier answer (measured 2026-12-11 with the gpt-oss-120b stand-in) -->

### 4. History travels across models

Type:

```
Summarise the rate limiter design you recommended in two sentences.
```

Terminal 1 shows `decision=everything_else -> local-qwen`.

> "The local model just summarised an answer the frontier model wrote: the
> conversation history travels with the session across models."

<!-- time: 9 s (measured 2026-12-11, local-qwen) -->

### 5. Tool loops stay on one model

Type:

```
Add a --utc flag to hello.py and test both modes.
```

Terminal 1 shows several `-> local-qwen` lines, never switching.

> "Inside a multi-step task the router holds one model, so tool loops are
> never split across models."

To close, point out that every call in Terminal 1 went through MaaS: the user
was authenticated before routing, and each tier call was authenticated, rate
limited under the router's ServiceAccount. In the OpenShift AI usage
dashboard, the frontier tier's tokens show under that ServiceAccount; the
local tier's calls are counted but its tokens are not yet (checked
2026-12-10), so do not promise per-tier token figures.

<!-- time: 33 s (measured 2026-12-11, 4 tool turns, all local-qwen) -->

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| A pause before the first answer of a session | Expected: Claude Code's first request is rejected (`defer_loading`) and it retries without it. Talk over it |
| Step 3 is slow or returns an API error | The frontier provider. Explain what the escalation would show and move on to step 4; afterwards check the provider directly through MaaS (README, [Testing](README.md#testing)) |
| `401` or `403` | Wrong key, or the user is not in `claude-code-users` (membership takes about 90 seconds to reach MaaS) |
| Terminal 1 shows nothing | The router restarted. Re-run the `oc logs -f` command |
| `/status` shows no base URL, or Vertex AI | The variables are not set in Terminal 2. Exit, run the Terminal 2 block again |

## After the talk

Nothing to reset: the next run starts Claude Code in a new empty folder. Run
the README's [Cleanup](README.md#cleanup) if this was the last run.
