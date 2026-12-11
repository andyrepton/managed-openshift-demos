# Stage Script: OpenCode AI Coding Assistant in Dev Spaces

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to type and what to say. Setup, the
reasons behind each step and clean up are in the [README](README.md).
Everything here assumes the prerequisites (`openshift-ai`,
`demo-vllm-model-serving`, `openshift-devspaces`) are deployed and that a
workspace from this demo's devfile is already open, with the tools installed.

Live part: about 3 minutes, 3.5 with the optional last step. OpenCode's
coding task takes about 8 seconds (measured 2026-12-11); the rest is talk.
Installing Dev Spaces and starting the workspace happen beforehand.

The model is the Devstral that `demo-vllm-model-serving` serves on a GPU in
the same cluster. The workspace reaches it over the cluster network: no API
key, no sign-in, nothing leaves the cluster.

## The day before

1. Deploy the prerequisites in order: `openshift-ai`,
   `demo-vllm-model-serving` (allow about 11 minutes for the predictor on a
   fresh GPU node) and `openshift-devspaces`. Run each one's checks.
2. Delete any old workspace from this devfile in the Dev Spaces dashboard. A
   reopened stopped workspace keeps its old image and home volume, so it does
   not pick up a changed devfile.
3. Open a new workspace from the factory URL, as the user you will present
   as (README step 1):

   ```bash
   oc get checluster devspaces -n openshift-operators -o jsonpath='{.status.cheURL}'
   ```

   ```
   https://<devspaces-url>#https://github.com/andyrepton/managed-openshift-demos?devfilePath=demo-opencode-devspaces/devfile.yaml
   ```

4. In the workspace, run the README's checks (step 2 and Verify) and
   rehearse the script below once.
5. Keep this workspace for the talk; do not create a new one on the day. The
   devfile downloads the latest OpenCode release when a workspace starts, so a
   new workspace may get a different OpenCode from the one you rehearsed with.

## 15 minutes before you go on

From your laptop, logged in to the cluster with `oc`:

```bash
# You are logged in to the right cluster.
oc whoami

# The model is loaded: returns at once with "condition met".
oc wait --for=condition=Ready inferenceservice/devstral -n vllm-model-serving --timeout=1m
```

Start the workspace from the Dev Spaces dashboard if it has stopped. It idles
after 30 minutes without activity (`secondsOfInactivityBeforeIdling: 1800` in
the CheCluster), so start it now and keep it in use until you go on.

Then, in a terminal inside the workspace:

```bash
# The configs point at the in-cluster Devstral: two baseURL lines and one
# apiBase line, all http://devstral-predictor.vllm-model-serving.svc.cluster.local:8000/v1
grep -h baseURL ~/.config/opencode/opencode.jsonc ~/.config/kilo/kilo.jsonc
grep apiBase ~/.continue/config.json

# The workspace reaches the model: JSON that lists "devstral".
curl -s http://devstral-predictor.vllm-model-serving.svc.cluster.local:8000/v1/models

# OpenCode works end to end: prints WORKING.
opencode run "Reply with exactly the word: WORKING"
```

If `opencode` is not found, open a new terminal: the devfile adds
`~/.local/bin` to the `PATH` in `~/.bashrc`.

Also check:

* You are logged in to the Dev Spaces dashboard and the OpenShift console in
  the browser, and neither session will expire during the talk.
* If you plan to show the Continue or Kilo Code sidebars, open each once
  beforehand: both work (checked by Andy, 2026-12-11), but the first time the
  editor asks you to trust the repository's authors before enabling them.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | Dev Spaces dashboard, **Workspaces** | The `opencode-devspaces` workspace, Running |
| 2 | The workspace editor, with a terminal open at `/projects` | The repository in the explorer |
| 3 | Laptop terminal, logged in to the cluster | |

Zoom the editor, its terminal and the browser so the back row can read them.

## Running it

### 1. A workspace in the browser (tabs 1 and 2)

Show the workspace in the dashboard, then open it.

> "This is OpenShift Dev Spaces: a full development environment running as a
> pod on the cluster, opened in the browser. It was created from a devfile in
> our Git repository, which also installed and configured the AI tools. A
> new developer clicks one link and gets the same setup."

<!-- time: about 45 s, browser only (estimated) -->

### 2. The model is ours (tab 2, terminal)

```bash
grep -h baseURL ~/.config/opencode/opencode.jsonc
curl -s http://devstral-predictor.vllm-model-serving.svc.cluster.local:8000/v1/models
```

> "OpenCode is pointed at an address inside the cluster: the Devstral coding
> model, served by vLLM on a GPU node right next to this workspace. No API
> key, no sign-in, and the code never leaves the cluster."

<!-- time: 0.7 s of commands (measured 2026-12-11), about 30 s of talk (estimated) -->

### 3. OpenCode does a small coding task (tab 2, terminal)

Make a scratch folder and start OpenCode in it:

```bash
mkdir -p /projects/stage-demo && cd /projects/stage-demo
opencode
```

Type this prompt:

```
Create fizzbuzz.sh, a bash script that prints FizzBuzz for the numbers 1 to 15, then run it.
```

If OpenCode asks for permission to write the file or run the command, allow
it, and say so.

Rehearsed on 2026-12-11 (OpenCode v2.5.1, Devstral): the one-shot form of this
prompt wrote and ran `fizzbuzz.sh` in about 8 seconds without asking for
permission. If the interactive screen misbehaves on stage, run the same prompt
one-shot instead:

```bash
opencode run "Create fizzbuzz.sh, a bash script that prints FizzBuzz for the numbers 1 to 15, then run it."
```

> "It is an agent, not just autocomplete: Devstral is served with tool calling
> switched on, so OpenCode can write files and run commands in the workspace."

When it finishes, quit OpenCode and show the result yourself:

```bash
cat fizzbuzz.sh
bash fizzbuzz.sh
```

<!-- time: about 8 s for OpenCode to write and run the script (measured 2026-12-11, one-shot), about 90 s with typing and talk (estimated) -->

### 4. The other side (tab 3, optional)

```bash
oc get inferenceservice devstral -n vllm-model-serving
oc get pods -n vllm-model-serving -o wide
```

> "And that is the model it was talking to: one InferenceService on one GPU
> node in the same managed cluster."

<!-- time: 0.5 s of commands (measured 2026-12-11), about 20 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Only OpenCode? | The same devfile also configures the Continue and Kilo Code editor extensions against the same model. |
| Can I use a hosted model instead? | Yes, the configs are just an OpenAI-compatible base URL and a model name. This demo keeps everything in the cluster. |
| How much context does it get? | 65,536 tokens. Agentic tools use a lot of it: Kilo Code's extension sends about 20.6k tokens of system prompt before you type anything. |
| Does the workspace need a GPU? | No. Only the model runs on the GPU node; the workspace is an ordinary pod (1 to 2 CPUs, 2 to 4 GiB). |
| Is the model endpoint secured? | Not in this demo: vLLM runs unauthenticated, reachable only inside the cluster. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| The workspace has stopped | Start it from tab 1: an existing workspace restarts in under 10 seconds (2026-12-11). |
| `opencode: command not found` | Open a new terminal (the `PATH` is set in `~/.bashrc`), or run `~/.local/bin/opencode` |
| The `curl` to the model times out | Check you used port 8000: the service is headless, so port 80 times out. If 8000 also fails, the predictor is down: show step 4 and the README instead |
| OpenCode hangs or the task fails | Quit it and run `opencode run "Reply with exactly the word: WORKING"` to show the model link works |

## After the talk

Delete `/projects/stage-demo` so the next rehearsal starts clean. Close the
workspace from the Dev Spaces dashboard if this was the last run; the model
serving and Dev Spaces are cleaned up by their own demos.
