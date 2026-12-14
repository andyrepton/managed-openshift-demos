# OpenShift Dev Spaces

This folder installs Red Hat OpenShift Dev Spaces, the browser-based development
environment built on Eclipse Che, on a managed OpenShift cluster such as ROSA,
ARO or OSD. Developers can then open ready-made workspaces for any Git
repository from the dashboard or from a factory URL pointing at a devfile, with
nothing to set up on their laptop. A GitOps install through OpenShift GitOps is included too.
It is here as the base for the repo's in-cluster development demos, such as
`demo-source2image`, `demo-custom-udi` and `demo-opencode-devspaces`.

Tested: 2026-11-04, ROSA HCP 4.22.12, Dev Spaces 3.31.2. 2026-12-14, OSD on GCP
4.22.13, Dev Spaces 3.31.5 (operator install under 1 minute, CheCluster Active
in about 5 minutes; two workspaces opened side by side by a person in the
browser).

## Prerequisites

* A managed OpenShift cluster (ROSA, ARO, OSD, or OCP).
* `oc` CLI with cluster-admin access.

## Setup

### 1. Install the Dev Spaces Operator

```bash
oc apply -f subscription.yaml

# Wait for the operator to install:
until oc get csv -n openshift-operators 2>/dev/null | grep devspaces | grep -q Succeeded; do sleep 10; done
```

### 2. Create the CheCluster

```bash
oc apply -f che-cluster.yaml
```

The CheCluster lets each user run several workspaces at once, each with its
own volume (`maxNumberOfRunningWorkspacesPerUser: -1` and
`pvcStrategy: per-workspace`), so a presenter can keep two demo workspaces
open side by side.

Wait for the CheCluster to become available (a few minutes; up to about 10
minutes on a fresh cluster while images are pulled):

```bash
oc wait checluster/devspaces -n openshift-operators \
  --for=jsonpath='{.status.chePhase}'=Active --timeout=600s
```

## Verify

```bash
# CheCluster phase should be Active:
oc get checluster devspaces -n openshift-operators \
  -o jsonpath='{.status.chePhase}'

# Get the Dev Spaces dashboard URL:
oc get checluster devspaces -n openshift-operators \
  -o jsonpath='{.status.cheURL}'
```

Open the dashboard URL in a browser to confirm it loads.

## Opening a Workspace

From the Dev Spaces dashboard you can create workspaces from any Git
repository. You can also use a factory URL to open a workspace directly:

```
https://<devspaces-url>#<git-repo-url>
```

Parameters go on the git URL, after the `#`, for example
`#https://github.com/<org>/<repo>?devfilePath=<path>`.

## Alternative: GitOps

If you have OpenShift GitOps installed (see `../openshift-gitops/`):

```bash
oc apply -f gitops/application.yaml
```

## Clean Up

Delete the workspaces first, while the Dev Spaces operator is still there to
finalize them. Deleting the CheCluster first leaves them, and their
namespaces, stuck in `Terminating`.

```bash
oc delete devworkspaces --all --all-namespaces
oc delete namespace -l app.kubernetes.io/component=workspaces-namespace

oc delete checluster devspaces -n openshift-operators
oc delete subscription devspaces -n openshift-operators
oc delete -n openshift-operators $(oc get csv -n openshift-operators -o name | grep devspaces)
```

This leaves the DevWorkspace Operator, which OLM installed as a dependency,
and the CRDs. Remove them only if nothing else on the cluster uses
DevWorkspaces.
