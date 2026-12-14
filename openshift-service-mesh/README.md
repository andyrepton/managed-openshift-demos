# OpenShift Service Mesh 3 and Kiali

This folder installs Red Hat OpenShift Service Mesh 3 on a managed OpenShift
cluster such as ROSA or OSD: the Service Mesh 3 Operator, an Istio control plane
(`Istio` in `istio-system`), the Istio CNI plugin (`IstioCNI` in `istio-cni`),
and Kiali wired to OpenShift user workload monitoring. Service Mesh gives
applications mutual TLS, traffic control and observability without changing
application code, and Service Mesh 3 is based directly on upstream Istio, so
it follows current Istio releases. It deploys no applications and no gateways
on its own. It is here as the shared base for the repo's mesh demos, such as
[demo-deploying-an-app-with-service-mesh](../demo-deploying-an-app-with-service-mesh),
so those demos only contain the stage steps.

Tested: 2026-12-11, ROSA HCP 4.22.12 (RHCOS 9.8), Service Mesh 3.5.1 (Istio
1.31.4), Kiali 2.33.2, on a cluster also running OpenShift's built-in Gateway
API controller for OpenShift AI Models-as-a-Service, which kept working.
2026-12-14, OSD on GCP 4.22.13, Service Mesh 3.5.1 (Istio 1.31.4), Kiali
2.33.2: every step and check run, and the Kiali UI and the Service Mesh views
in the OpenShift console checked by a person in a browser.

Written against the Service Mesh 3.5 docs (Operator 3.5.1, Istio 1.31.4,
Kiali 2.33.2), which support OpenShift 4.20 and later.

Distributed tracing (Tempo and OpenTelemetry, the Service Mesh 3 replacement
for Jaeger and Elasticsearch) is left out: it needs object storage and is a
demo of its own.

## What is different from Service Mesh 2

* The `Istio` resource replaces the `ServiceMeshControlPlane`.
* Namespaces join the mesh with labels. There is no `ServiceMeshMemberRoll` or
  `ServiceMeshMember`.
* The operator installs no gateways, no Routes, no NetworkPolicies, and no
  Prometheus, Grafana, Jaeger or Kiali. Kiali has its own operator, and
  metrics come from OpenShift user workload monitoring.

## Prerequisites

* A ROSA or OSD cluster (tested on ROSA HCP 4.22.12 and OSD on GCP 4.22.13),
  x86_64 worker nodes. The Service Mesh docs for ROSA list x86_64 as the only
  supported architecture, so do not run the mesh on Graviton machine pools.
* `oc` and `jq`, logged in with cluster-admin access.
* On a freshly installed cluster, wait until `oc get mcp` shows `UPDATED`
  `True` for every pool. On the fresh OSD test cluster a `master`
  MachineConfigPool rollout kept one CNI pod `Pending` for about 6 minutes.
* No Service Mesh 2 on the cluster. Service Mesh 2 and 3 must not run in the
  same cluster. This must print nothing:

  ```bash
  oc get csv -A 2>/dev/null | grep 'servicemeshoperator\.v2'
  ```

* No other Service Mesh 3 install. OpenShift 4.19 and later implement the
  Gateway API (for example for OpenShift AI, GatewayClass
  `data-science-gateway-class`) with a Service Mesh 3 control plane of their
  own, and other demos may have installed the operator already. Check:

  ```bash
  oc get gatewayclass
  oc get subscription -A -o json | jq -r '.items[] | select(.spec.name == "servicemeshoperator3") | "\(.metadata.namespace)/\(.metadata.name) channel=\(.spec.channel)"'
  oc get csv -A 2>/dev/null | grep servicemeshoperator3
  oc get istio,istiocni,istiorevisions 2>/dev/null
  ```

  > **Check before going on.** On the 2026-12-11 test cluster OpenShift's
  > Gateway API controller ran its own Istio (`istiod-openshift-gateway` in
  > `openshift-ingress`, GatewayClass `data-science-gateway-class`) with no
  > `servicemeshoperator3` subscription and no `Istio` or `IstioCNI` resource,
  > and installing this folder did not affect it. If a
  > `servicemeshoperator3` subscription already exists in `openshift-operators`,
  > do not apply `subscription.yaml` (a second subscription for the same
  > package in one namespace makes OLM stop). Skip step 1 for that operator
  > and use the installed one. If an `Istio` resource already exists (for
  > example one created by the OpenShift Gateway API controller), it is owned
  > by something else: do not edit or delete it. Our `Istio` is named
  > `default` and only sees namespaces labelled `istio-discovery=enabled`. An
  > existing `IstioCNI` named `default` is cluster-wide and shared: if one
  > exists, skip `istio-cni.yaml`. Record what you found in `TESTING.md`.

* User workload monitoring enabled. Kiali needs it. It was on by default on
  the ROSA test cluster: this must list running `prometheus-user-workload`
  pods.

  ```bash
  oc get pods -n openshift-user-workload-monitoring
  ```

## Setup

Run these from this folder.

### 1. Install the Service Mesh 3 and Kiali operators

```bash
oc apply -f subscription.yaml
oc apply -f kiali-subscription.yaml
```

Both install cluster-wide into `openshift-operators`, which already has an
OperatorGroup. If `oc apply -f kiali-subscription.yaml` installs nothing, check
the package name with
`oc get packagemanifest kiali-ossm -n openshift-marketplace` (taken from the
older version of this folder, not from the Service Mesh 3 docs).

Wait for both operators:

```bash
until oc get csv -n openshift-operators 2>/dev/null | grep servicemeshoperator3 | grep -q Succeeded; do sleep 10; done
until oc get csv -n openshift-operators 2>/dev/null | grep kiali-operator | grep -q Succeeded; do sleep 10; done
oc get csv -n openshift-operators | grep -E 'servicemeshoperator3|kiali-operator'
```

### 2. Create the namespaces

```bash
oc apply -f namespaces.yaml
```

`istio-system` carries the label `istio-discovery=enabled`. The control plane
only manages namespaces with this label (`discoverySelectors` in `istio.yaml`),
so every namespace that joins the mesh needs it.

### 3. Deploy the Istio CNI plugin

```bash
oc apply -f istio-cni.yaml
```

If the worker nodes run RHEL CoreOS 10 (check the `OS-IMAGE` column of
`oc get nodes -o wide`), the docs require
`spec.values.global.nativeNftables: true` in both `istio-cni.yaml` and
`istio.yaml`. Add it before applying.

Wait for the plugin to be healthy and running on every node:

```bash
until [ "$(oc get istiocni default -o jsonpath='{.status.state}')" = "Healthy" ]; do sleep 10; done
oc get ds -n istio-cni
```

The DaemonSet's `READY` count must equal the number of nodes in `oc get nodes`.
On ROSA HCP only the worker nodes are visible; on OSD, classic ROSA and ARO the
control plane and infra nodes are listed too and run a CNI pod as well. The CNI
pods run with node-level privileges that the operator sets up. This is the
first thing to check if it does not become `Healthy`
(`oc get events -n istio-cni`, `oc describe ds -n istio-cni`).

### 4. Deploy the Istio control plane

```bash
oc apply -f istio.yaml
```

Wait for it:

```bash
until [ "$(oc get istio default -o jsonpath='{.status.state}')" = "Healthy" ]; do sleep 10; done
oc get istio default
oc get istiorevisions
oc rollout status deployment/istiod -n istio-system
```

`oc get istiorevisions` shows a revision named `default` with status
`Healthy`. Because it is named `default`, workloads join the mesh with the
plain `istio-injection=enabled` namespace label.

The field `.status.state` is taken from the "State: Healthy" status the docs
show in the web console. If the loop never ends, check the field with
`oc get istio default -o yaml` and fix this README.

### 5. Enable mesh metrics

```bash
oc apply -f telemetry.yaml
oc apply -f istiod-servicemonitor.yaml
oc apply -f istio-proxies-podmonitor.yaml
```

OpenShift monitoring ignores `namespaceSelector` in `PodMonitor` objects, so
each namespace that joins the mesh needs its own copy of
`istio-proxies-podmonitor.yaml`. The demos carry that copy.

Verify that user workload monitoring scrapes istiod (the token is passed on
stdin, not on the command line):

```bash
THANOS=$(oc get route thanos-querier -n openshift-monitoring -o jsonpath='{.spec.host}')
oc whoami -t | sed 's/^/Authorization: Bearer /' | \
  curl -sk -H @- "https://$THANOS/api/v1/query" --data-urlencode 'query=up{namespace="istio-system"}' | \
  jq -r '.data.result[] | "\(.metric.job) \(.value[1])"'
```

It prints at least one line ending in `1` (the scrape can take a few minutes
to appear, and the first result can end in `0`; run the query again).

### 6. Deploy Kiali

```bash
oc apply -f kiali-rbac.yaml
oc apply -f kiali.yaml
```

Wait for Kiali and get its URL:

```bash
until oc get deployment kiali -n istio-system >/dev/null 2>&1; do sleep 10; done
oc rollout status deployment/kiali -n istio-system
KIALI=$(oc get route kiali -n istio-system -o jsonpath='{.spec.host}')
curl -sk -o /dev/null -w '%{http_code}\n' "https://$KIALI/"
echo "https://$KIALI"
```

`curl` prints `200` or a `30x` redirect to the OpenShift login. Right after
the rollout it can print `503` for a few seconds while the router picks up the
new Route; repeat the `curl`. Open the URL and log in with your OpenShift user.

Optional: the OpenShift Service Mesh Console plugin shows Kiali views inside
the OpenShift web console:

```bash
cat <<'EOF' | oc apply -f -
apiVersion: kiali.io/v1alpha1
kind: OSSMConsole
metadata:
  namespace: openshift-operators
  name: ossmconsole
spec:
  version: default
EOF
```

### 7. Verify

Everything is healthy:

```bash
oc get istiocni default -o jsonpath='{.status.state}{"\n"}'
oc get istio default -o jsonpath='{.status.state}{"\n"}'
oc get pods -n istio-system
oc get pods -n istio-cni
```

Both resources print `Healthy`, and `istiod` and `kiali` pods are `Running`.

Next, follow
[demo-deploying-an-app-with-service-mesh](../demo-deploying-an-app-with-service-mesh)
to add an application to the mesh.

## GitOps

`gitops/application.yaml` syncs this folder with OpenShift GitOps. Sync waves
install the operators first, then the namespaces, `IstioCNI`, `Istio`, the
metrics resources and Kiali. The prerequisite checks above still apply.

```bash
oc apply -f gitops/application.yaml
```

## Clean Up

Remove any applications from the mesh first (see the demos' Clean Up
sections). Then delete in reverse order. The first command removes the
optional console plugin from step 6; it has to go while the Kiali operator is
still installed, because the operator's finalizer removes the plugin from the
console:

```bash
oc delete ossmconsole ossmconsole -n openshift-operators --ignore-not-found
oc delete -f kiali.yaml
oc delete -f kiali-rbac.yaml
oc delete -f istio-proxies-podmonitor.yaml -f istiod-servicemonitor.yaml -f telemetry.yaml
oc delete -f istio.yaml
oc delete -f istio-cni.yaml
oc delete -f namespaces.yaml
oc delete -f kiali-subscription.yaml
oc delete -f subscription.yaml
oc get csv -n openshift-operators | grep -E 'servicemeshoperator3|kiali-operator'
```

Delete the CSVs that the last command lists with
`oc delete csv <name> -n openshift-operators`.

istiod creates the GatewayClasses `istio` and `istio-remote`, and OLM leaves
the operators' CRDs behind. Remove them as well:

```bash
oc delete gatewayclass istio istio-remote --ignore-not-found
oc get crd -o name | grep -E '\.(sailoperator|istio|kiali)\.io$' | xargs oc delete
```

Do not run any of this if the prerequisite checks found a Service Mesh 3
install owned by something else (for example the OpenShift Gateway API
controller): it would delete the shared operator and the Istio CRDs it uses.

## References

* [Installing OpenShift Service Mesh 3.5](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/installing/ossm-installing-service-mesh)
* [Metrics and Service Mesh](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/observability/ossm-metrics)
* [Kiali Operator provided by Red Hat](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/observability/ossm-kiali)
* [Uninstalling OpenShift Service Mesh](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/uninstalling/ossm-uninstalling-openshift-service-mesh)
