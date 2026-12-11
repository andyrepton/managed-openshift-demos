# Stage Script: vLLM Model Serving with Devstral

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes the README's Setup (steps 1 to 3) and Verify are done: the weights are
on the volume and the model is loaded on the GPU before you go on.

Live part: about 4 minutes with the optional audience prompt, 3 without.
The longest wait is the generated function (about 10 seconds, measured
2026-12-11); the rest is talk. Downloading the weights (about 4 minutes)
and loading the model (about 17 minutes on a new GPU node) happen beforehand.

The model has no public URL: it is an OpenAI-compatible API inside the
cluster, for other workloads such as coding assistants in Dev Spaces. The
audience sees it answer through `oc exec`, from inside the model's own pod.

## The day before

1. Run the README's Setup, steps 1 to 3, and its Verify section. Allow time:
   the download Job can take up to 30 minutes, and on a fresh GPU node the
   predictor takes about 11 minutes to become Ready (about 7 minutes pulling
   the vLLM image, 2 minutes reading the weights from a new EBS volume, then
   start-up).
2. Rehearse the script below once. It only reads and asks the model
   questions, so there is nothing to reset.
3. The GPU machine pool stays up overnight: `andys-demo-cluster-tf` builds it
   with fixed replicas and no autoscaling. Only the optional `gpu-autoscale`
   CronJobs from `../demo-claude-via-open-source-models/` scale it down; if they
   are installed, bring the pool back well over 15 minutes before you go on,
   because the predictor then needs its full start-up (about 17 minutes).

## 15 minutes before you go on

Log in to the cluster with `oc` (or point `KUBECONFIG` at its kubeconfig),
then run these from `demo-vllm-model-serving/` and check each result:

```bash
# You are logged in to the right cluster.
oc whoami

# The weights volume is there: STATUS Bound.
oc get pvc model-weights -n vllm-model-serving

# The model is loaded: returns at once with "condition met".
oc wait --for=condition=Ready inferenceservice/devstral -n vllm-model-serving --timeout=1m

# vLLM serves it under the name the clients use: prints devstral.
oc exec -n vllm-model-serving deploy/devstral-predictor -c kserve-container -- \
  curl -s http://localhost:8000/v1/models | jq -r '.data[].id'

# It answers: prints a short reply, not an error or nothing.
oc exec -n vllm-model-serving deploy/devstral-predictor -c kserve-container -- \
  curl -s http://localhost:8000/v1/chat/completions -H "Content-Type: application/json" \
  -d '{"model":"devstral","messages":[{"role":"user","content":"Hello"}],"max_tokens":64}' \
  | jq -r '.choices[0].message.content'
```

If the `oc wait` times out, the predictor is not ready: do not start it now
and hope. Check `oc get pods -n vllm-model-serving` and the README, and be
ready to tell the story from the YAML files instead.

Also check:

* You are logged in to the OpenShift console in the browser, and the session
  will not expire during the talk.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | Terminal in `demo-vllm-model-serving`, logged in | |
| 2 | OpenShift console, **Workloads > Pods**, project `vllm-model-serving` | The `devstral-predictor` pod, Running |
| 3 | Optional: the OpenShift AI dashboard, project `vllm-model-serving` (its namespace carries the `opendatahub.io/dashboard` label; not checked in rehearsal, so look before relying on it) | |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. The model answers (tab 1)

Ask it which models it serves:

```bash
oc exec -n vllm-model-serving deploy/devstral-predictor -c kserve-container -- \
  curl -s http://localhost:8000/v1/models | jq -r '.data[].id'
```

It prints `devstral`.

> "This is Devstral, Mistral's agentic coding model, open weights under
> Apache 2.0, served by vLLM on OpenShift AI in this cluster. It speaks the
> same OpenAI-compatible API as the hosted services, so any tool that can talk
> to OpenAI can talk to this."

<!-- time: 0.5 s command (measured 2026-12-11), about 20 s of talk (estimated) -->

### 2. Ask it to write code (tab 1)

```bash
oc exec -n vllm-model-serving deploy/devstral-predictor -c kserve-container -- \
  curl -s http://localhost:8000/v1/chat/completions -H "Content-Type: application/json" \
  -d '{"model":"devstral","messages":[{"role":"user","content":"Write a Python function to reverse a linked list"}],"max_tokens":512}' \
  | jq -r '.choices[0].message.content'
```

Talk while it generates:

> "No API key, no data leaving the cluster: the prompt and the answer stay on
> our own GPU. That is the point for anyone who cannot send their code to a
> public model."

When it prints, scroll through the function it wrote.

<!-- time: 10 s while it generates (measured 2026-12-11, 59 lines), about 60 s with the scroll-through (estimated) -->

Optional, if time allows: take a prompt from the audience instead. `jq`
builds the JSON so quotes in the prompt cannot break it, and `oc exec -i`
passes it to curl on stdin:

```bash
PROMPT='the prompt from the audience'
jq -n --arg p "$PROMPT" '{model:"devstral",messages:[{role:"user",content:$p}],max_tokens:512}' \
  | oc exec -i -n vllm-model-serving deploy/devstral-predictor -c kserve-container -- \
    curl -s http://localhost:8000/v1/chat/completions -H "Content-Type: application/json" -d @- \
  | jq -r '.choices[0].message.content'
```

Rehearsed on 2026-12-11 with quotes and an ampersand in the prompt: it answered in about 2 seconds.

<!-- time: 2 to 10 s depending on the prompt (measured 2026-12-11), about 45 s (estimated) -->

### 3. What makes it run (tab 1, then tab 2)

The InferenceService: one KServe object that says which model, where its
weights are and how to serve it.

```bash
oc get inferenceservice devstral -n vllm-model-serving
oc get inferenceservice devstral -n vllm-model-serving \
  -o jsonpath='{.spec.predictor.model.storageUri}{"\n"}{.spec.predictor.model.runtime}{"\n"}'
# pvc://model-weights/devstral
# vllm-runtime
```

> "The weights are not baked into an image: a Job downloaded Red Hat's FP8
> build of Devstral from Hugging Face onto a persistent volume, and KServe
> mounts it. Swapping the model is a change to this one object."

The ServingRuntime: the vLLM server itself, from Red Hat's registry.

```bash
oc get servingruntime vllm-runtime -n vllm-model-serving \
  -o jsonpath='{.spec.containers[0].image}{"\n"}'
# registry.redhat.io/rhaii/vllm-cuda-rhel9:3.5.0
```

The GPU: the predictor asks for one, and lands on the GPU node.

```bash
oc get deploy devstral-predictor -n vllm-model-serving \
  -o jsonpath='{.spec.template.spec.containers[0].resources.limits}{"\n"}'
# shows "nvidia.com/gpu":"1" among the limits
oc get pods -n vllm-model-serving -o wide
```

Read the node name from the predictor pod's line, then:

```bash
oc get node <node-name> -L node.kubernetes.io/instance-type
# the INSTANCE-TYPE column shows the GPU instance, g7e.2xlarge in the tested build
```

> "One GPU node in a managed cluster, scheduled like anything else: the pod
> asks for nvidia.com/gpu, tolerates the GPU taint, and OpenShift puts it
> there. The FP8 weights are about 25 GB, so this needs a GPU with well over
> 24 GB; this one has 96."

Switch to tab 2 to show the same pod in the console.

<!-- time: about 2 s of commands (measured 2026-12-11), about 75 s of talk (estimated) -->

### 4. How other workloads use it (tab 1)

```bash
oc get svc -n vllm-model-serving
```

> "Inside the cluster, anything can reach the model at
> devstral-predictor.vllm-model-serving on port 8000. That is what the next
> demo uses: a coding assistant in Dev Spaces, backed by this model."

Point out that `devstral-predictor` is headless (CLUSTER-IP `None`), which is
why clients use port 8000 directly.

<!-- time: 0.4 s command (measured 2026-12-11), about 20 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Why vLLM? | It is the serving runtime in Red Hat OpenShift AI, with an OpenAI-compatible API, and it supports Devstral's tool calling (`--enable-auto-tool-choice`, `--tool-call-parser=mistral`). |
| How big a context can it take? | 65,536 tokens (`--max-model-len=65536`), enough for agentic tools that send a large system prompt first. |
| Why a download Job and not a model image? | Loading from a volume is much faster here than OCI modelcar images, and re-running the Job only fetches missing files. |
| Is it authenticated? | No: in this demo it is only reachable inside the cluster, with no route. |
| Will it run on a smaller GPU? | Not this build: a 24 GB A10G cannot load the 25 GB of FP8 weights. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| `oc exec` says the deployment has no running pod | The predictor restarted or is still loading (minutes, not seconds). Do step 3 from the YAML files and come back to it at the end |
| The chat completion prints `null` | The request reached vLLM but failed. Run the `/v1/models` command to show it is up, and move on to step 3 |
| The completion is slow | Keep talking over it; it is generating up to 512 tokens. Drop the optional audience prompt |

## After the talk

Nothing to reset. Run the README's [Cleanup](README.md#cleanup) only if this
was the last run and no other demo (such as `demo-opencode-devspaces`) still
needs the model.
