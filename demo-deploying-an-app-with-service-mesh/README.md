# Deploying an Application with OpenShift Service Mesh 3

This demo takes the Bookinfo sample application, adds it to Red Hat OpenShift
Service Mesh 3 with nothing more than namespace (or pod) labels, exposes it
through an Istio ingress gateway and an OpenShift Route, and then proves that
traffic inside the mesh is encrypted with mutual TLS: first by showing a pod
outside the mesh losing access once strict mTLS is on, then in the metrics and
in Kiali. Application teams get encryption, identity and a live traffic graph
without changing any application code, and platform teams can choose between
enrolling namespaces centrally or letting app teams opt in per workload. It is
here to show the Service Mesh 3 way of onboarding an app on ROSA, and builds
on the [openshift-service-mesh](../openshift-service-mesh) setup.

Tested: 2026-12-11, ROSA HCP 4.22.12, Service Mesh 3.5.1 (Istio 1.31.4): every
step and check run (the Kiali Security view was not looked at in a browser).
2026-12-14, OSD on GCP 4.22.13, Service Mesh 3.5.1 (Istio 1.31.4), Kiali
2.33.2: every step and check run, and the Kiali UI and the OpenShift console
checked by a person in a browser.

## Overview

* **Enrolment by label.** Service Mesh 3 has no `ServiceMeshMemberRoll` or
  `ServiceMeshMember`. A namespace joins the mesh when it carries
  `istio-discovery=enabled` (the control plane's discovery selector), and
  sidecars are injected because of `istio-injection=enabled` on the namespace
  or `sidecar.istio.io/inject: "true"` on a pod.
* **Ingress gateway** (`ingress-gateway.yaml`, `bookinfo-gateway.yaml`,
  `route.yaml`): Service Mesh 3 deploys no gateways and no Routes. The gateway
  is an ordinary Deployment that the control plane injects with an Envoy
  proxy, exposed through an OpenShift Route.
* **Strict mTLS** (`peer-authentication.yaml`): switches the `bookinfo`
  namespace from the default `PERMISSIVE` mode to `STRICT`.
* **Metrics** (`podmonitor.yaml`): lets OpenShift user workload monitoring
  scrape the sidecars in `bookinfo`, which feeds the Kiali graph.

## Prerequisites

* A ROSA or OSD cluster (tested on ROSA HCP 4.22.12 and OSD on GCP 4.22.13) with
  [openshift-service-mesh](../openshift-service-mesh) set up, including Kiali.
* `oc`, `curl` and `jq`, logged in with cluster-admin access (the namespace
  labels in step 2 need it).

Check that the control plane is ready and named `default`:

```bash
oc get istio default -o jsonpath='{.status.state}{"\n"}'
oc get istiorevisions
```

The first command prints `Healthy`, and the revision list shows `default`.

## How to Run the Demo

Run these from this folder.

### 1. Deploy Bookinfo outside the mesh

```bash
oc new-project bookinfo
oc apply -n bookinfo -f https://raw.githubusercontent.com/openshift-service-mesh/istio/057fab5aa9971ec05bf3de8064038f33d1e2b187/samples/bookinfo/platform/kube/bookinfo.yaml
oc wait --for=condition=Available deployment --all -n bookinfo --timeout=5m
oc get pods -n bookinfo
```

The manifest is pinned to the `release-1.31` branch of the OpenShift Service
Mesh Istio samples (Istio 1.31, as shipped in Service Mesh 3.5). Every pod
shows `1/1` in `READY`: one container, no sidecar yet.

### 2. Enrol the namespace (admin pattern)

The mesh administrator labels the namespace. `istio-discovery=enabled` makes
the control plane manage it, and `istio-injection=enabled` turns on sidecar
injection. Existing pods only get a sidecar when they restart:

```bash
oc label namespace bookinfo istio-discovery=enabled istio-injection=enabled
oc rollout restart deployment -n bookinfo
oc rollout status deployment -n bookinfo --timeout=5m
```

Verify that every pod now has an `istio-proxy` container next to the app.
Service Mesh 3 injects the proxy as a native sidecar: an init container with
`restartPolicy: Always`, not an entry in `spec.containers`, so the check lists
both. Pods still terminating from the restart are skipped:

```bash
oc get pods -n bookinfo -o json | \
  jq -r '.items[] | select(.metadata.deletionTimestamp == null) | "\(.metadata.name)\t\([.spec.containers[].name] + [.spec.initContainers[]? | select(.restartPolicy == "Always") | .name] | join(","))"'
```

Each line ends in `,istio-proxy`, and `oc get pods -n bookinfo` shows `2/2`.

#### Alternative: self-service enrolment per workload

Instead of the `istio-injection` namespace label, the administrator applies
only the discovery label, and the application team opts its own workloads in
with a pod label. Use this instead of step 2, not as well:

```bash
oc label namespace bookinfo istio-discovery=enabled
for d in $(oc get deployment -n bookinfo -o name); do
  oc patch "$d" -n bookinfo --type=merge -p '{"spec":{"template":{"metadata":{"labels":{"sidecar.istio.io/inject":"true"}}}}}'
done
oc rollout status deployment -n bookinfo --timeout=5m
```

The patch changes the pod template, so the pods restart with a sidecar. Run
the same `jq` check as above. A project admin can patch their own
Deployments, while namespace labels need a cluster administrator.

### 3. Let monitoring scrape the sidecars

```bash
oc apply -f podmonitor.yaml
```

This is a deliberate copy of the PodMonitor in `../openshift-service-mesh`:
OpenShift monitoring only uses a PodMonitor in its own namespace.

### 4. Expose Bookinfo through an ingress gateway

```bash
oc apply -n bookinfo -f ingress-gateway.yaml
oc apply -n bookinfo -f bookinfo-gateway.yaml
oc apply -f route.yaml
oc rollout status deployment/istio-ingressgateway -n bookinfo --timeout=5m
```

The gateway pod carries `sidecar.istio.io/inject: "true"` and the annotation
`inject.istio.io/templates: gateway`, so the control plane turns it into an
Envoy gateway. The Route sends router traffic to the gateway Service on
port 80, which forwards to the gateway's 8080 listener from
`bookinfo-gateway.yaml`.

Verify from outside the cluster:

```bash
HOST=$(oc get route istio-ingressgateway -n bookinfo -o jsonpath='{.spec.host}')
curl -s -o /dev/null -w '%{http_code}\n' "http://$HOST/productpage"
echo "http://$HOST/productpage"
```

`curl` prints `200`. Open the URL to see the Bookinfo product page. Right
after the rollout it can print `503` for a few seconds while the router and
the gateway pick up the new pod; repeat the `curl` until it prints `200`.

### 5. Generate traffic

```bash
for i in $(seq 1 100); do curl -s -o /dev/null "http://$HOST/productpage"; sleep 0.5; done
```

Leave this running in a second terminal (set `HOST` there too) while you look
at Kiali, or run it again before each check.

### 6. Prove mutual TLS

Start a client pod in a namespace that is **not** in the mesh (no labels, so
no sidecar):

```bash
oc new-project mesh-client
oc run curl -n mesh-client --image=registry.access.redhat.com/ubi9/ubi-minimal:latest --command -- sleep infinity
oc wait --for=condition=Ready pod/curl -n mesh-client --timeout=3m
```

`oc run` prints a `PodSecurity "restricted:latest"` warning: it is only a
warning, OpenShift's security context constraints fill in a compliant
security context and the pod starts. The `ubi-minimal` image ships `curl`.

With the default `PERMISSIVE` mode, the sidecars still accept plain text, so
the pod outside the mesh gets an answer:

```bash
oc exec -n mesh-client curl -- curl -s -o /dev/null -w '%{http_code}\n' http://productpage.bookinfo.svc.cluster.local:9080/productpage
```

It prints `200`.

Now require mTLS for everything in `bookinfo`:

```bash
oc apply -f peer-authentication.yaml
sleep 10
oc exec -n mesh-client curl -- curl -s -o /dev/null -w '%{http_code}\n' http://productpage.bookinfo.svc.cluster.local:9080/productpage
echo "curl exit code: $?"
```

The call fails: `curl` prints `000` and exits non-zero (typically 56,
connection reset), because the sidecar refuses a client that has no mesh
identity. Traffic through the gateway, which is in the mesh, still works:

```bash
curl -s -o /dev/null -w '%{http_code}\n' "http://$HOST/productpage"
```

It prints `200`.

### 7. Check the metrics

Run the traffic loop from step 5 again, wait a minute, then ask the OpenShift
Thanos querier how requests into `bookinfo` were secured. The token is passed
on stdin, not on the command line:

```bash
THANOS=$(oc get route thanos-querier -n openshift-monitoring -o jsonpath='{.spec.host}')
oc whoami -t | sed 's/^/Authorization: Bearer /' | \
  curl -sk -H @- "https://$THANOS/api/v1/query" \
    --data-urlencode 'query=sum by (destination_workload, connection_security_policy) (istio_requests_total{namespace="bookinfo", reporter="destination"})' | \
  jq -r '.data.result[] | "\(.metric.destination_workload)\t\(.metric.connection_security_policy)\t\(.value[1])"'
```

Every Bookinfo workload shows `mutual_tls`. One extra line,
`productpage-v1  none  1`, is the plain-text request from `mesh-client` in
step 6, made before strict mTLS was switched on. The output looks like this
(counts vary):

```text
details-v1	mutual_tls	222
productpage-v1	mutual_tls	221
productpage-v1	none	1
ratings-v1	mutual_tls	149
reviews-v1	mutual_tls	73
reviews-v2	mutual_tls	75
reviews-v3	mutual_tls	74
```

If the result is empty, check that `podmonitor.yaml` is applied and wait a
few minutes for the first scrapes.

### 8. Show it in Kiali

```bash
echo "https://$(oc get route kiali -n istio-system -o jsonpath='{.spec.host}')"
```

Open the URL and log in with your OpenShift user. Then:

1. Go to **Traffic Graph** and select the `bookinfo` namespace.
2. In **Display**, turn on **Security**. Each edge between workloads shows a
   lock icon: the requests on it used mTLS.
3. Open the `productpage` service: the **Network** section shows a lock next
   to the mTLS-protected port.

## Clean Up

```bash
oc delete project mesh-client
oc delete -f peer-authentication.yaml
oc delete -f route.yaml
oc delete -n bookinfo -f bookinfo-gateway.yaml
oc delete -n bookinfo -f ingress-gateway.yaml
oc delete -f podmonitor.yaml
oc delete project bookinfo
```

This leaves the [openshift-service-mesh](../openshift-service-mesh) setup in
place.

## References

* [Sidecar injection](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/installing/ossm-sidecar-injection)
* [Installing OpenShift Service Mesh: Bookinfo and gateway injection](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/installing/ossm-installing-service-mesh)
* [Getting traffic into a mesh](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/gateways/ossm-getting-traffic-into-a-mesh)
* [Enabling mutual Transport Layer Security](https://docs.redhat.com/en/documentation/red_hat_openshift_service_mesh/3.5/html/installing/ossm-enabling-mtls)
