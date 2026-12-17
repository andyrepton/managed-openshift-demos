# vLLM Model Serving with Devstral

This demo serves Mistral's [Devstral Small 2
24B](https://huggingface.co/mistralai/Devstral-Small-2-24B-Instruct-2512) coding
model with vLLM on Red Hat OpenShift AI, using Red Hat's FP8 build
([RedHatAI/Devstral-Small-2-24B-Instruct-2512](https://huggingface.co/RedHatAI/Devstral-Small-2-24B-Instruct-2512)),
on one GPU with well over 24 GB. A Job downloads the weights to a persistent volume and
KServe serves them as an OpenAI-compatible API inside the cluster, which other
workloads, such as coding assistants in OpenShift Dev Spaces, can then use. It
is here to show OpenShift AI hosting open-weight models on GPU nodes in a
managed cluster; other demos build on it. It needs the `openshift-ai` base demo.

Tested: 2026-12-11, ROSA HCP 4.22.12, RHOAI 3.5.5, on a g7e.2xlarge GPU, with RedHatAI/Devstral-Small-2-24B-Instruct-2512 (FP8).

Devstral is Mistral's agentic coding model: 68% SWE-bench Verified, Apache 2.0, with native tool-calling support. The FP8 weights are about 25 GB, so a 24 GB A10G cannot load them; use a g7e.2xlarge (96 GB) or similar.

## Prerequisites

- [`openshift-ai/`](../openshift-ai/) demo deployed (NFD, NVIDIA GPU Operator, RHOAI)
- GPU node available with `nvidia.com/gpu` taint
- Optionally, a Hugging Face token. The model is public (Apache-2.0, not
  gated), so the download works without one; a token only avoids Hugging
  Face rate limits on anonymous downloads
- `jq`, for reading the test responses

## Setup

### 1. Create namespace and (optional) HF token secret

```bash
oc apply -f namespace.yaml
```

If you have a Hugging Face token, store it. Skip this if you do not: the
download job runs without the secret.

```bash
read -rs HF_TOKEN                   # paste your HuggingFace token, then Enter
printf '%s' "$HF_TOKEN" | oc create secret generic hf-token \
  -n vllm-model-serving --from-file=token=/dev/stdin
unset HF_TOKEN
```

### 2. Download model weights

The download job runs on the GPU node so the PVC is created in the same AZ:

```bash
oc apply -f model-pvc.yaml
oc apply -f model-download-job.yaml
oc wait --for=condition=complete job/download-devstral -n vllm-model-serving --timeout=30m
```

### 3. Deploy the model

```bash
oc apply -f serving-runtime.yaml
oc apply -f inference-service.yaml
```

Wait for the predictor pod to become ready. On a new GPU node this takes 17
to 20 minutes, most of it pulling the vLLM image (17 measured 2026-12-11, about
20 on a later run), so the wait allows 30:

```bash
# Wait on the InferenceService, not its pod: the pod does not exist yet
oc wait --for=condition=Ready inferenceservice/devstral -n vllm-model-serving --timeout=30m
```

## Verify

```bash
# Test from inside the model's own pod (it has curl)
oc exec -n vllm-model-serving deploy/devstral-predictor -c kserve-container -- \
  curl -s http://localhost:8000/v1/models | jq -r '.data[].id'
# devstral

# Test chat completion
oc exec -n vllm-model-serving deploy/devstral-predictor -c kserve-container -- \
  curl -s http://localhost:8000/v1/chat/completions -H "Content-Type: application/json" \
  -d '{"model":"devstral","messages":[{"role":"user","content":"Write a Python function to reverse a linked list"}],"max_tokens":512}' \
  | jq -r '.choices[0].message.content'
```

## In-cluster endpoint

Other services (e.g. OpenCode in Dev Spaces) can reach the model at:

```
http://devstral-predictor.vllm-model-serving.svc.cluster.local:8000/v1
```

Model name: `devstral`

## Cleanup

```bash
oc delete -f inference-service.yaml
oc delete -f serving-runtime.yaml
oc delete job download-devstral -n vllm-model-serving
oc delete -f model-pvc.yaml
oc delete secret hf-token -n vllm-model-serving
oc delete -f namespace.yaml
```
