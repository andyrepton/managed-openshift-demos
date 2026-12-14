# Stage Script: Source-to-Image (S2I) and Dev Spaces

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup and clean up
are in the [README](README.md); the older presenter notes are in
[before-your-demo.md](before-your-demo.md) and
[during-your-demo.md](during-your-demo.md).

Live part: about 4 minutes (steps 1 and 2 timed on 2026-12-11 on ROSA HCP
4.22.12; the Dev Spaces steps 3 to 5 are estimates, because the workspace has
to be opened in a browser and was not on the test run). Image
builds and workspace starts are too slow to wait for on stage, so before you
go on the S2I build of `hello` has finished, the binary build `demo` has run
once and is deployed, and the Dev Spaces workspace is open. On stage you
expose `hello` with a secure route, then edit the code in Dev Spaces and run
one binary build, which is the step to time.

The point of the demo: a developer goes from code in a Git repository to a
running, secured application on OpenShift without writing a Dockerfile or a
Kubernetes manifest, then iterates on it from a browser IDE in the cluster.

## The day before

1. Install Dev Spaces with [openshift-devspaces](../openshift-devspaces),
   including its verify (the CheCluster phase is `Active`). Any ROSA build
   works; the all-in-one test build, `test_all_rosa.tfvars`, needs no extra
   flag for this demo.
2. Rehearse the README's steps 1 to 6 once, end to end, then run its
   [Clean Up](README.md#clean-up) and delete the workspace. The rehearsal
   pulls the Go builder and the workspace images; the first workspace start
   can take up to 5 minutes (before-your-demo.md).
3. Build the stage state. From your laptop, the README's steps 1 and 2:

   ```bash
   oc new-project s2i-demo
   oc new-app golang~https://github.com/andyrepton/hello.git
   oc logs -f buildconfig/hello
   ```

   Do not run step 3 (expose): that is done on stage.

   `oc logs -f` can fail with `error: no builds found for "hello"` if you run
   it straight after `oc new-app`: on the test run the build was only created
   42 s after `oc new-app`. Wait until `oc get builds` lists `hello-1`, then
   rerun it. The build itself took 54 s, and the `hello` pod was Running about
   95 s after `oc new-app`.

4. In the Dev Spaces dashboard, create a workspace from
   `https://github.com/andyrepton/hello.git` (or open
   `https://<devspaces-url>#https://github.com/andyrepton/hello`; on the test
   cluster that is
   `https://devspaces.apps.rosa.poc-andyr1.1iju.p3.openshiftapps.com#https://github.com/andyrepton/hello`). In its terminal, run the
   README's steps 5 and 6 once, so `demo` is built, deployed and routed:

   ```bash
   oc project s2i-demo
   oc new-build --binary --image-stream openshift/golang --name demo --strategy source
   oc start-build demo --from-dir=. --follow
   oc new-app --name demo --image-stream=demo:latest
   oc expose deployment/demo --port 8080
   oc create route edge --service=demo
   ```

The edit on stage is the page's message: in `hello-openshift-for-developers.go`,
line 15 sets the default,

```go
		response = "I love Application Platforms!"
```

Change the string in quotes. (A `RESPONSE` environment variable on the
deployment would override it; neither deployment sets one.) The workspace
clones the repository from GitHub, so a workspace created fresh after the
rehearsal starts with the original message, unless a rehearsal edit was pushed.

TODO(executor, console): steps 4 above and 3 to 5 below need a person in the
browser. Not run on the test run: the binary build `demo`, its deployment and
route, and the `oc project -q` check in the workspace terminal.

## 15 minutes before you go on

From your laptop:

```bash
export KUBECONFIG=~/.kube/<cluster>
oc project s2i-demo
```

Run these and check each result:

```bash
# You are logged in: prints cluster-admin.
oc whoami

# Dev Spaces is up: prints Active, then the dashboard URL.
oc get checluster devspaces -n openshift-operators -o jsonpath='{.status.chePhase}{"\n"}'
oc get checluster devspaces -n openshift-operators -o jsonpath='{.status.cheURL}{"\n"}'

# hello is built and deployed: hello-1 (and demo-1) Complete, and the
# hello-... and demo-... pods Running.
oc get builds
oc get pods

# hello is not exposed yet: expect 'Error from server (NotFound): services "hello" not found'
# and 'Error from server (NotFound): routes.route.openshift.io "hello" not found'.
oc get service hello
oc get route hello

# demo is deployed and routed: prints its URL.
echo "https://$(oc get route demo -o jsonpath='{.spec.host}')"
```

Then open the workspace from the Dev Spaces dashboard, and in its terminal:

```bash
# The terminal points at the demo project: prints s2i-demo.
oc project -q
```

Also check:

* You are logged in to the OpenShift console and the Dev Spaces dashboard in
  the browser, and neither session will expire during the talk.
* Open the workspace within 30 minutes of going on, and keep it busy: the
  CheCluster idles a workspace after 1800 seconds without activity
  (`secondsOfInactivityBeforeIdling` in `../openshift-devspaces/che-cluster.yaml`).
* The `demo` URL shows the original message from the repository.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | <https://github.com/andyrepton/hello> | The repository: Go code, no Dockerfile |
| 2 | Terminal on your laptop, project `s2i-demo` | |
| 3 | The `hello` page (opened in step 2) | Nothing yet |
| 4 | Dev Spaces workspace for the `hello` repository, terminal open | The code |
| 5 | The `demo` URL | The original message |

Zoom the browser and terminal so the back row can read them.

## Running it

### 1. Code, and nothing else (tabs 1 and 2)

Show the repository.

> "This is a small Go web application. No Dockerfile, no Kubernetes YAML:
> just code. We are going to go from this to a running application without
> worrying about containers, images or Kubernetes."

Show what one command did:

```bash
oc get buildconfig hello
oc logs buildconfig/hello | tail -n 20
oc get pods
```

> "Earlier I ran one command, `oc new-app golang~` and the repository URL.
> The cluster pulled the code, compiled the Go application straight into an
> image with a builder image, pushed it to its internal registry and deployed
> it."

<!-- time: 2 s command (three commands, measured 2026-12-11), about 40 s of talk (estimated) -->

### 2. Make it reachable, securely (tabs 2 and 3)

```bash
oc expose deployment hello --port 8080
oc create route edge --service=hello
oc get route hello
```

Open the route's host with `https://` in tab 3 (on the test cluster
`hello-s2i-demo.apps.<cluster-domain>`, TERMINATION `edge`). The page answers
straight away with the OpenShift image, **I love Application Platforms!** and
`CPU Architecture: amd64`.

> "An HTTPS route, with a certificate from the cluster, and a running
> application, without editing anything apart from my code."

<!-- time: 3 s command (expose 1.2 s, route 0.8 s, get 0.9 s, measured 2026-12-11), about 30 s of talk and opening the page (estimated) -->

### 3. Edit in Dev Spaces (tab 4)

> "Now the next level: Dev Spaces, an IDE in the browser, running in the
> cluster. Nothing to install on my laptop."

Open `hello-openshift-for-developers.go` and change the string on line 15,
`response = "I love Application Platforms!"`, to a new message.

<!-- time: estimated only, about 30 s of editing and talk (browser step, not measured) -->

### 4. Build the change straight from the IDE (tab 4)

In the workspace terminal:

```bash
oc start-build demo --from-dir=. --follow
```

> "This sends the code in my workspace to the cluster's build pipeline. Same
> builder, no Dockerfile, no registry login. When it finishes, the new image
> rolls out."

<!-- time: estimated only, about 75 s (not measured: needs the workspace; the source build of hello took 54 s on 2026-12-11, plus upload and rollout) -->

### 5. The change is live (tab 5)

Refresh the `demo` page: it shows the new message.

> "Once the pipeline is set up, every change is one command away from
> running on the cluster. The platform takes care of the build, the image and
> the deployment."

<!-- time: estimated only, about 20 s of talk (browser step) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Do I need a Dockerfile? | No. S2I uses a builder image (here `golang`) that knows how to build and run Go code. |
| Where does the image go? | Into the cluster's internal registry, as an image stream (`hello`, `demo`). |
| Does a Git push start a build? | Not in this demo: builds are started by hand (`oc new-app` once, then `oc start-build`). |
| What runs the IDE? | OpenShift Dev Spaces: each workspace is a pod in the user's own project on the cluster. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| `oc expose deployment hello` says the service already exists | It was left from a rehearsal. Run `oc create route edge --service=hello` and carry on |
| The workspace is stopped | Restart it from the Dev Spaces dashboard and take questions while it starts |
| The binary build fails | Show the build log, then show `demo`'s current page in tab 5; check the build after the talk |
| The `demo` page does not change after the build | The new pod may still be starting: wait a few seconds and refresh |

## After the talk

To reset for another run, remove `hello`'s service and route (from the
README's [Clean Up](README.md#clean-up)), and put the original message back:

```bash
oc delete route hello -n s2i-demo
oc delete service hello -n s2i-demo
```

Then undo the edit in the workspace and run
`oc start-build demo --from-dir=. --follow` in its terminal, so `demo` shows
the original message again.

If this was the last run, run the README's [Clean Up](README.md#clean-up) and
delete the workspace from the Dev Spaces dashboard.
