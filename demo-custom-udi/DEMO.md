# Stage Script: Custom Universal Developer Image for Dev Spaces

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes [../openshift-devspaces](../openshift-devspaces) is installed and the
README's Setup steps 1 to 4 are done.

Live part: about 3 minutes (the `oc` commands timed on 2026-12-11 on ROSA HCP
4.22.12, Dev Spaces 3.31.5, each under 1 s; the talk and the workspace terminal
in step 4 are estimates, because the workspace has to be opened in a browser).
The image build and
the workspace start are slow, so both happen before you go on: on stage you
show a workspace that is already running on the custom image.

## The day before

1. Install [../openshift-devspaces](../openshift-devspaces), including its
   Verify step, on the test cluster (the all-in-one ROSA HCP build from
   `andys-demo-cluster-tf/test_all_rosa.tfvars`).
2. Run the README's [Setup](README.md#setup), steps 1 to 4: build the image,
   let workspaces pull it, make it the default, and verify the versions in a
   workspace created **without a devfile**.
   `oc start-build custom-udi -n custom-udi --follow` now succeeds from
   GitHub `main` (checked 2026-12-11, commit `4d2f739`; the digest checks
   printed `ok kilo-code 7.8.14`, `ok opencode-extension 1.0.0`, `ok continue 2.1.0`,
   `ok opencode-cli 1.19.3`). The build ran for 4m44s; with the wait for the
   build pod it took about 5.5 minutes. On a busy cluster `--follow` can give
   up with `unable to wait for build custom-udi-1 to run: timed out waiting
   for the condition` while the build pod waits to be scheduled; the build
   carries on, so follow it with `oc logs -f build/custom-udi-1 -n custom-udi`
   and check `oc get builds -n custom-udi` shows `Complete`.
   `oc policy add-role-to-group ... system:authenticated` prints
   `Warning: Group 'system:authenticated' not found`; that is expected (it is
   a virtual group) and the binding is still created.
3. Publish the capabilities ConfigMap with the README's
   `scripts/publish-capabilities.py --apply`, so step 4 below has something to
   show (it is also what
   [../demo-rhdh-devspaces-self-service](../demo-rhdh-devspaces-self-service)
   reads).
4. Delete the verify workspace from the dashboard. A stopped workspace reopened
   later keeps its old image and volume, so the one you show must be new.
5. Present as the `cluster-admin` user on the test cluster (its Dev Spaces
   namespace is `cluster-admin-devspaces`).

## 15 minutes before you go on

Point `KUBECONFIG` at the test cluster, then run these from `demo-custom-udi/`
and check each result:

```bash
# You are logged in as a cluster-admin.
oc whoami

# Dev Spaces is up: prints Active.
oc get checluster devspaces -n openshift-operators -o jsonpath='{.status.chePhase}{"\n"}'

# The last build finished: the newest build shows Complete, e.g.
# custom-udi-1   Docker   Git@4d2f739   Complete   ...   4m44s
oc get builds -n custom-udi

# The image exists in the image stream: prints one tag, latest.
oc get imagestream custom-udi -n custom-udi -o jsonpath='{.status.tags[*].tag}{"\n"}'

# It is the cluster default: prints the custom-udi image.
oc get checluster devspaces -n openshift-operators \
  -o jsonpath='{.spec.devEnvironments.defaultComponents[0].container.image}{"\n"}'

# Workspaces in other namespaces may pull it: the system:image-puller line lists
# system:authenticated (a second line, system:image-pullers, is the namespace's
# own service accounts).
oc get rolebinding -n custom-udi -o wide | grep system:image-puller

# What the image carries, as published for self-service: Kilo Code 7.8.14,
# OpenCode (editor button) 1.0.0, Continue 2.1.0, OpenCode CLI 1.19.3.
oc get configmap udi-capabilities -n custom-udi -o jsonpath='{.data.capabilities\.json}' \
  | jq -r '.tools[] | "\(.displayName) \(.version)"'

# The dashboard URL for the browser tab.
oc get checluster devspaces -n openshift-operators -o jsonpath='{.status.cheURL}{"\n"}'
```

Then, in the Dev Spaces dashboard
(`https://devspaces.apps.rosa.poc-andyr1.1iju.p3.openshiftapps.com` on the
test cluster), create a **new workspace with no devfile** (an empty
workspace). That is what uses the cluster default image. Wait until
the editor loads and open a terminal in it.

Start it no earlier than this: `openshift-devspaces/che-cluster.yaml` sets
`secondsOfInactivityBeforeIdling: 1800`, so an untouched workspace idles after
30 minutes.

Also check:

* You are logged in to the Dev Spaces dashboard in the browser, and the session
  will not expire during the talk.
* The workspace terminal answers (type `echo ok`).

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | `Containerfile` and `extensions.json` on GitHub or in your editor | The base image pin, the runtimes, the pinned digests |
| 2 | Terminal in `demo-custom-udi`, `KUBECONFIG` set | |
| 3 | The no-devfile workspace, with a terminal open | The editor, ready |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. The problem (tab 1)

> "OpenShift Dev Spaces ships a Universal Developer Image. It tracks RHEL 9, so
> it gives you Python 3.9, Node 22 and .NET 8. There is no newer base image to
> switch to, and installing at workspace start does not work: the container
> runs as a random non-root user, and every start would download hundreds of
> megabytes."

Show the top of the `Containerfile`: `FROM registry.redhat.io/devspaces/udi-rhel9:3.31.2`,
then the `microdnf` line for Python 3.14 and .NET 10, and Node 24 from nodejs.org.

<!-- time: 0 s command, about 40 s of talk (estimated) -->

### 2. Pinned and verified tooling (tab 1)

Show `extensions.json`: each AI assistant has a version, a URL and a `sha256`.

> "The approved AI coding assistants are baked into the image, pinned, and
> checked by digest at build time. If upstream changes a file under a pinned
> version, the build fails. Nothing is pulled from 'latest', and nothing is
> downloaded when a workspace starts, so it also works on a disconnected
> cluster."

<!-- time: 0 s command, about 30 s of talk (estimated) -->

### 3. Built on the cluster, made the default (tab 2)

```bash
# The build ran on OpenShift itself, from Git: custom-udi-1   Docker   Git@<commit>   Complete
oc get builds -n custom-udi

# One setting makes it the default for every workspace without its own devfile.
oc get checluster devspaces -n openshift-operators \
  -o jsonpath='{.spec.devEnvironments.defaultComponents[0].container.image}{"\n"}'
```

> "The platform team builds the image on the cluster and sets it once, in the
> CheCluster. A devfile that names its own image still wins, by design, so
> teams can opt out."

<!-- time: 1 s command (0.3 s each, measured 2026-12-11), about 30 s of talk (estimated) -->

### 4. The reveal (tab 3)

In the workspace terminal:

```bash
python3 --version   # Python 3.14.8
node --version      # v24.22.0
dotnet --version    # 10.0.114 (or a newer 10.0 patch)
ls /opt/extensions  # continue.vsix  kilocode.vsix  opencode.vsix
ls -l /usr/bin/opencode   # a link to /opt/opencode/bin/opencode
```

> "A workspace I created with no devfile at all, so it got the cluster default:
> new runtimes, and the assistants already on disk. They sit there inert until
> a project lists them in `DEFAULT_EXTENSIONS` in its devfile. One image covers
> no assistant, Kilo, OpenCode or both."

<!-- time: estimated only, about 45 s of typing and talk (needs the workspace in a browser, not measured) -->

TODO(executor, console): the outputs above are the README's, not checked on
the 2026-12-11 run. Create an empty workspace in the dashboard and run the five
commands in its terminal to confirm them.

### 5. What the image publishes (tab 2, optional)

```bash
oc get configmap udi-capabilities -n custom-udi -o jsonpath='{.data.capabilities\.json}' \
  | jq -r '.tools[] | "\(.displayName) \(.version)"'
```

> "The image also publishes what it contains, so a self-service form can offer
> exactly what is in it, rather than a hard-coded list that drifts. That is the
> next demo, Dev Spaces self-service in Developer Hub."

<!-- time: 0.3 s command (measured 2026-12-11; prints Kilo Code 7.8.14, OpenCode (editor button) 1.0.0, Continue 2.1.0, OpenCode CLI 1.19.3), about 20 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Why not install tools at workspace start? | The container runs as an arbitrary non-root UID, so `microdnf install` fails, and user-local installs add several hundred MB to every start. |
| Why does the image not put anything in the home directory? | With `persistUserHome` a PVC is mounted over `/home/user`, replacing whatever the image put there. Tools go in `/opt` and `/usr`. |
| What happens to existing workspaces? | They keep the old image until they are deleted and recreated. Reopening a stopped workspace keeps the old image and volume. |
| How do you bump a version? | Change the version and the `sha256` together in `extensions.json` and rebuild. `scripts/check-extensions.py` reports drift but never edits the manifest. |
| Does `pip3` use Python 3.14? | Not always: a `pip3` in the persisted home can point at the old interpreter. Use `python3 -m pip` or `pip3.14`. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| The workspace has idled or stopped | Do not reopen it (it keeps the old state). Show the build and the CheCluster setting from tab 2 and the README's version table instead |
| `python3 --version` shows 3.9 | The workspace was not new, or was created from a devfile that names its own image. Explain the rule, and show the README's version table |
| The terminal will not open | Show steps 1 to 3 and the capabilities ConfigMap; check the workspace afterwards |

## After the talk

Delete the workspace from the dashboard, so the next run starts from a new one.
Run the README's [Cleanup](README.md#cleanup) only if this was the last run:
[../demo-rhdh-devspaces-self-service](../demo-rhdh-devspaces-self-service)
depends on this image.
