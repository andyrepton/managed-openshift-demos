# Stage Script: Graviton on ROSA

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. It is the
README's [During the demo](README.md#during-the-demo) section, reordered so
that everything slow (the base image import and the two builds, 43 s for
amd64 and 67 s for arm64 when measured) is done before you go on. Clean up is in the [README](README.md).

Live part: about 2 minutes (commands about 20 s, measured 2026-12-11; the rest is talk, estimated).

## The day before

1. The cluster: [andys-demo-cluster-tf](../andys-demo-cluster-tf) with
   `deploy_graviton_machine_pool = true`. The all-in-one
   `test_all_rosa.tfvars` preset sets it, and adds one `m6g.xlarge` Graviton
   node.
2. If the demo has run on this cluster before, run the README's
   [Clean Up](README.md#clean-up) first.
3. Rehearse the script below once, then reset it as in
   [After the talk](#after-the-talk).

## Before you go on (allow 15 minutes)

These are the slow parts of the README's "During the demo", run ahead of time
from `demo-graviton-on-rosa/`.

```bash
# The namespace and the image stream for the two builds.
oc apply -f namespace.yaml
oc project multiarch-demo-proj
oc apply -f image-stream.yaml

# Bring the other architectures of the Go builder image into the cluster.
# About 3 s; it prints the whole golang image stream.
oc import-image golang:1.18-ubi8 --confirm --import-mode="PreserveOriginal" -n openshift

# One build per architecture. Both start at once; measured 2026-12-11, the
# amd64 build took 43 s and the arm64 build 67 s, both Complete after about
# 80 s. Wait for both before going on: oc get builds
oc apply -f amd64-build-config.yaml
oc apply -f arm64-build-config.yaml

# The services and routes, so the browser tabs can be opened before the demo.
oc apply -f services.yaml
oc apply -f routes.yaml
```

The console part of the README's first step, done ahead of time too: in the
console's developer view click **Add**, then **Import from Git**, and use
`https://github.com/andyrepton/hello` as the source. Wait until it runs.

TODO(executor, console): the README names no project for the Import from Git
app, and that step was not run in testing (it needs a browser). Pick a project
name, run it once, write the name here, and time it (estimated: about 3 minutes
of clicking plus about 1 minute for the source-to-image build and rollout).

## 15 minutes before you go on

Run these from `demo-graviton-on-rosa/` and check each result:

```bash
# You are logged in, in the demo project.
oc whoami
oc project multiarch-demo-proj

# A Graviton node is Ready: one node, STATUS Ready.
oc get nodes -l kubernetes.io/arch=arm64

# Both builds are Complete.
oc get builds
# NAME            TYPE     FROM          STATUS     STARTED   DURATION
# hello-amd64-1   Source   Git@...       Complete   ...       43s
# hello-arm64-1   Source   Git@...       Complete   ...       1m7s

# Both tags exist: hello:amd64 and hello:arm64, each pointing at
# image-registry.openshift-image-registry.svc:5000/multiarch-demo-proj/hello@sha256:...
oc get imagestreamtags

# No deployments yet: "No resources found".
oc get deployments

# The two URLs for the browser tabs, of the form
# https://hello-amd64-multiarch-demo-proj.apps.rosa.<cluster domain>
# Both return HTTP 503 ("Application is not available") until step 3.
echo "https://$(oc get route hello-amd64 -o jsonpath='{.spec.host}')"
echo "https://$(oc get route hello-arm64 -o jsonpath='{.spec.host}')"
```

All of the above takes about 3 s to run (measured 2026-12-11).

Also check:

* You are logged in to the OpenShift console in the browser, and the session
  will not expire during the talk.
* The venue network can reach both URLs.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | OpenShift console, developer view, **Topology** of the Import from Git project | The hello app, running |
| 2 | First URL (`hello-amd64`) | "Application is not available" |
| 3 | Second URL (`hello-arm64`) | "Application is not available" |
| 4 | Terminal in `demo-graviton-on-rosa`, in project `multiarch-demo-proj` | |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. Source to image (tab 1)

Show the hello app in Topology.

> "This is our hello app, deployed with source-to-image: I gave OpenShift a
> Git repository, and it built and ran it. No Dockerfile."

<!-- time: 0 s command (console only; not run, no browser), about 20 s of talk (estimated) -->

### 2. The same build, two architectures (tab 4)

```bash
oc get bc -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.nodeSelector.kubernetes\.io/arch}{"\n"}{end}'
oc get builds
oc get imagestreamtags
```

The first command prints:

```
hello-amd64	amd64
hello-arm64	arm64
```

> "Now the same app, from the same repository, built twice: once on an x86
> node and once on a Graviton node. The only difference between the two build
> configs is that node selector. Both results land in one image stream, as
> two tags: amd64 and arm64."

<!-- time: 1 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

### 3. Deploy both (tab 4)

```bash
oc apply -f deployments.yaml
oc rollout status deploy/hello-amd64
oc rollout status deploy/hello-arm64
```

Both rollouts finish in about 12 s together; each prints
`Waiting for deployment ... 0 of 1 updated replicas are available...` and then
`successfully rolled out`.

> "Two deployments, one per tag, each with a node selector for its
> architecture."

<!-- time: 13 s command (measured 2026-12-11), about 15 s of talk (estimated) -->

### 4. The reveal (tabs 2, 3 and 4)

Reload tabs 2 and 3. Each page names the architecture it runs on: `amd64` in
tab 2, `arm64` in tab 3.

> "Same app, same code, one on x86 and one on AWS Graviton, in the same
> cluster. The developer did nothing extra to target ARM."

Then show where they run, in the terminal:

```bash
oc get pods -l deployment=hello -o json | jq '.items[] | .metadata.name + " | " + .spec.nodeName'
for NODE in $(oc get pods -l deployment=hello -o json | jq -r '.items[] | .spec.nodeName'); do oc get node $NODE -o json | jq .status.nodeInfo.architecture; done
```

The first command prints one line per pod, `"hello-amd64-<hash> | <node>"`
and `"hello-arm64-<hash> | <node>"`, on two different nodes. The second
prints `"amd64"` and `"arm64"`.

If the browser is not available, the same check from the terminal:

```bash
for r in hello-amd64 hello-arm64; do echo "$r: $(curl -s https://$(oc get route $r -o jsonpath='{.spec.host}')/ | grep -io 'arm64\|amd64' | sort -u)"; done
# hello-amd64: amd64
# hello-arm64: arm64
```

<!-- time: 3 s command, plus 1 s for the optional curl loop (measured 2026-12-11), about 40 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Do I need separate clusters for ARM? | No: this is one ROSA cluster with x86 machine pools and a Graviton pool. |
| What did the developer change? | Nothing in the code. The two build configs differ only in their node selector, and the deployments in their tag and node selector. |
| Why the `oc import-image` step? | By default the cluster only has the AMD64 version of the Go builder image. `--import-mode=PreserveOriginal` brings in the other architectures from Red Hat's registry, so the ARM build has a base image. |
| Which Graviton instance is this? | One `m6g.xlarge` node, from a Terraform machine pool. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| A rollout does not finish | Show `oc get pods -l deployment=hello -o wide` and explain. Check `oc get nodes -l kubernetes.io/arch=arm64` afterwards: the ARM pod needs the Graviton node |
| A tab still shows "Application is not available" after the rollout | Give it a few seconds and reload, or use the `curl` loop from step 4 |
| A page shows neither architecture | Use the node architecture command from step 4: it shows the same thing from the nodes |

## After the talk

To reset for another run, remove only the deployments, so the builds, image
stream tags and routes stay ready:

```bash
oc delete -f deployments.yaml -n multiarch-demo-proj
```

If this was the last run, run the README's [Clean Up](README.md#clean-up),
and delete the Import from Git project the same way.
