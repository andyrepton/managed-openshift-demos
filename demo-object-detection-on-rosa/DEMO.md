# Stage Script: Object Detection on ROSA

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes the README's Setup (steps 1 to 3) and Verify are done: the
source-to-image build has finished and the service answers.

Live part: about 3 minutes. Every command answers in under a second
(measured 2026-12-11); the time is the talk around them. The slow part,
building the image from GitHub (about 4 minutes), is done beforehand.

The service has no web interface: the audience sees it through `curl` and the
OpenShift console. It runs on ordinary CPU workers, with no GPU and no
OpenShift AI.

## The day before

1. Run the README's Setup, steps 1 to 3, and its Verify section.
2. Rehearse the script below once. It only reads and sends requests, so there
   is nothing to reset.

## 15 minutes before you go on

Log in to the cluster with `oc` (or point `KUBECONFIG` at its kubeconfig),
then run these and check each result:

```bash
# You are logged in to the right cluster.
oc whoami

# The build finished and the app is rolled out: "successfully rolled out".
oc get builds -n ai-demo
oc rollout status deployment/object-detection -n ai-demo --timeout=1m

# The route answers: {"status":"ok"}
HOST=$(oc get route object-detection -n ai-demo -o jsonpath='{.spec.host}')
echo "$HOST"
curl -s "http://$HOST/status"

# Save the sample image request locally, so the stage does not depend on
# GitHub, and check it detects: two Dog lines first, then about eight
# low-score Footwear lines.
curl -s https://raw.githubusercontent.com/rh-aiservices-bu/object-detection-rest/master/sample-requests/twodogs.json \
  -o twodogs.json
curl -s -X POST -H 'Content-Type: application/json' --data @twodogs.json "http://$HOST/predictions" \
  | jq -c '.detections[] | {class, score}'
# {"class":"Dog","score":0.84...}
# {"class":"Dog","score":0.79...}

# Decode the photo to show on screen (a 1192x1192 JPEG):
jq -r .image twodogs.json | base64 -d > twodogs.jpg
```


Also check:

* You are logged in to the OpenShift console in the browser, and the session
  will not expire during the talk.
* The venue network (or VPN) can reach the route host over plain HTTP: `oc
  expose` creates an unencrypted route.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | OpenShift console, **Developer** view, **Topology**, project `ai-demo` | The `object-detection` app, with its build and route |
| 2 | The sample photo, `twodogs.jpg` (decoded from the request in the 15-minute checks), so the audience can see what the model is looking at | |
| 3 | Terminal, logged in, in the folder that holds `twodogs.json`, with `HOST` set | |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. An AI model as an ordinary app (tab 1)

Show the app in Topology: the build, the running pod and the route.

> "This is a YOLO object detection model, served as a plain REST service on
> ROSA. OpenShift built it straight from a GitHub repository with
> source-to-image: one `oc new-app` command, no Dockerfile. The model is
> bundled in the image."

Point at the pod's node:

> "It runs on an ordinary CPU worker. No GPU, no extra platform. Not every AI
> workload needs a GPU."

<!-- time: about 60 s of talk (estimated); no command -->

### 2. It is up (tab 3)

```bash
curl -s "http://$HOST/status"
```

It prints `{"status":"ok"}`.

> "It is exposed with a normal OpenShift route, like any web app."

<!-- time: 0.1 s command (measured 2026-12-11), about 20 s of talk (estimated) -->

### 3. Detect objects in a photo (tabs 2 and 3)

Show the photo in tab 2, then send it:

```bash
curl -s -X POST -H 'Content-Type: application/json' --data @twodogs.json "http://$HOST/predictions" \
  | jq -c '.detections[] | {class, score}'
```

> "The photo goes in as base64 in a JSON body, and back come the objects the
> model found, each with a confidence score."

It prints `Dog` with about 0.85 and `Dog` with about 0.80, then about eight
`Footwear` lines scoring 0.13 to 0.21.

> "Two dogs, both found with high confidence. The low scores underneath are
> guesses the application would filter out. Any application that can make an
> HTTP call can now use this model."

<!-- time: 0.6 s command (measured 2026-12-11), about 60 s of talk (estimated) -->

### 4. Show the whole answer (tab 3, optional)

```bash
curl -s -X POST -H 'Content-Type: application/json' --data @twodogs.json "http://$HOST/predictions" | jq .
```

Each detection also has a `box` (`xMin`, `xMax`, `yMin`, `yMax`, as fractions
of the image width and height) and a `label`, so an application can draw the
boxes on the photo.

<!-- time: 0.5 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Does this need OpenShift AI or a GPU? | No. It runs on CPU workers as a normal application. For large models, the vLLM demo shows OpenShift AI serving on a GPU. |
| How was it built? | Source-to-image from GitHub on a `python:3.9-ubi8` builder: `oc new-app python:3.9-ubi8~https://github.com/rh-aiservices-bu/object-detection-rest.git`. |
| Can I send my own photo? | The endpoint takes a base64-encoded image in a JSON body, like the sample. The request is a JSON object with one field, `image`: the base64-encoded photo (as in `twodogs.json`). |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| `curl` hangs or cannot connect | The venue network cannot reach the route. Show Topology and the pod logs in tab 1 instead, and the expected output from this script |
| `/status` works but `/predictions` errors | Check `twodogs.json` is in the current folder and not empty |
| The pod is not running | Show the build and pod events in tab 1, and take questions while it restarts |

## After the talk

Delete the local `twodogs.json` if you no longer need it. Run the README's
[Cleanup](README.md#cleanup) if this was the last run.
