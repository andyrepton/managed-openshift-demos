# OpenShift AI Models-as-a-Service Base

This is the shared Models-as-a-Service (MaaS) install for the AI demos in this
repo, not a demo on its own. On a cluster with the [`openshift-ai/`](../openshift-ai/)
base, it switches on OpenShift AI Models-as-a-Service with everything it needs:
PostgreSQL for API keys and subscriptions, Red Hat Connectivity Link (Kuadrant
and Authorino) for key checks and token quotas, the shared MaaS gateway, an
external MaaS API endpoint, and usage dashboards that show token use per user
and model. Demos that serve models through MaaS build on it, so the gateway,
auth and monitoring setup is written and tested once instead of in every demo.

Tested: 2026-12-10, ROSA HCP 4.22.12 in eu-north-1, RHOAI 3.5.5, on a new cluster (every setup step and the Verify section run as written); first tested 2026-12-09.

## Prerequisites

- The [`openshift-ai/`](../openshift-ai/) base deployed (NFD, NVIDIA GPU
  Operator, RHOAI and the `default-dsc` DataScienceCluster)
- `oc` CLI logged in as cluster-admin


## Setup

Run every command from this folder.

### 1. Install the operators

```bash
# cert-manager (required by RHOAI v3)
oc apply -f operators/cert-manager.yaml
# Wait for the cert-manager CSV first: until it installs there is no deployment
# to wait on, and `oc wait --all` fails at once with "no matching resources".
# Match it by name: CSVs of operators installed for all namespaces (such as
# RHOAI) are copied into every namespace and would match "Succeeded" too.
until oc get csv -n cert-manager-operator 2>/dev/null | grep cert-manager-operator | grep -q Succeeded; do sleep 10; done
oc wait --for=condition=Available deployment -n cert-manager-operator --all --timeout=300s

# Red Hat Connectivity Link (provides Kuadrant + Authorino for MaaS).
# Installed early: testing in September 2026 found KServe's
# llmisvc-controller-manager cached CRD discovery at startup and missed the
# AuthPolicy CRD if RHCL arrived later. On RHOAI 3.5.2 (November 2026) a later
# install was picked up without a restart.
oc apply -f operators/rhcl.yaml

# Cluster Observability Operator (required for MaaS usage dashboards)
oc apply -f operators/cluster-observability-operator.yaml

# Red Hat build of OpenTelemetry (required for MaaS metrics collection)
oc apply -f operators/opentelemetry.yaml
```

### 2. Enable MaaS and deploy PostgreSQL

Enable MaaS, then deploy PostgreSQL, where MaaS stores API keys and
subscriptions. MaaS creates its infrastructure namespace
(`redhat-ai-gateway-infra`) when it is enabled, and PostgreSQL's connection
Secret (`maas-db-config`) must go there, so PostgreSQL has to come second. MaaS
waits for that Secret and starts once it exists.

```bash
# Enable MaaS (aigateway) on the DataScienceCluster that openshift-ai/ created.
# Patch it: applying a full DSC would switch off components other demos use.
oc patch datasciencecluster default-dsc --type merge \
  --patch-file data-science-cluster-patch.yaml

# Wait for MaaS to create its infrastructure namespace
until oc get namespace redhat-ai-gateway-infra >/dev/null 2>&1; do sleep 10; done

# Generate a password and substitute it for BOTH REPLACE_ME placeholders.
# It is only stored in the Secrets; nothing needs it later, so it is not printed.
# Skipped when PostgreSQL already exists: a new password would no longer match
# the database.
if ! oc get secret maas-db-config -n redhat-ai-gateway-infra >/dev/null 2>&1; then
  PG_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/')
  sed "s/REPLACE_ME/$PG_PASSWORD/g" maas/postgres.yaml | oc apply -f -
  unset PG_PASSWORD
fi
oc wait --for=condition=Available deployment/postgres \
  -n redhat-ods-applications --timeout=120s
```

Wait for KServe to be fully ready (this can take several minutes on first install):

```bash
oc wait --for=condition=Available deployment/kserve-controller-manager \
  -n redhat-ods-applications --timeout=600s
```

### 3. Set up the MaaS gateway and auth

```bash
# Enable User Workload Monitoring (for Prometheus metrics)
oc apply -f maas/monitoring.yaml

# Red Hat Connectivity Link (Kuadrant + Authorino) was installed in step 1.
# Wait for it: on a new cluster it can still be installing at this point.
until oc get csv -n openshift-operators 2>/dev/null | grep rhcl-operator | grep -q Succeeded; do sleep 10; done

# Create Kuadrant instance
# Note: Kuadrant requires the Gateway API provider (Istio) that KServe installs.
# If Kuadrant reports "MissingDependency", recreate the Kuadrant operator pod
# (OLM reverts `oc rollout restart` on the Deployments it owns, so the old pod
# keeps running and never re-checks):
#   oc delete pod -n openshift-operators -l app=kuadrant,control-plane=controller-manager
oc apply -f maas/kuadrant.yaml
oc wait --for=condition=Ready kuadrant/kuadrant -n kuadrant-system --timeout=300s

# Set up Authorino (API key validation)
oc apply -f maas/authorino.yaml

# Label the RHOAI applications namespace for gateway access
oc apply -f maas/namespace-label.yaml

# Create the gateway. Its first listener names the MaaS host, which the MaaS
# API and the dashboard's MaaS model list read.
CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')
sed "s/REPLACE_WITH_CLUSTER_DOMAIN/${CLUSTER_DOMAIN}/" maas/gateway.yaml | oc apply -f -
oc wait --for=condition=Programmed gateway/maas-default-gateway \
  -n openshift-ingress --timeout=120s

# Apply the gateway's streaming timeout fixes. Its defaults kill long-running
# streaming responses: the stream idle timeout and the 300s payload processing
# timeout the MaaS controller sets are both set to infinite.
oc apply -f maas/stream-timeout-envoyfilter.yaml
oc apply -f maas/payload-processing-timeout-override.yaml
```

Enable Gen AI Studio, its list of MaaS models, and the observability dashboard
in the OpenShift AI console:

```bash
oc patch odhdashboardconfig odh-dashboard-config \
  -n redhat-ods-applications --type=merge \
  -p '{"spec":{"dashboardConfig":{"genAiStudio":true,"modelAsService":true,"observabilityDashboard":true}}}'
```

### 4. Enable usage monitoring

This makes the OpenShift AI dashboard show token usage per user and model.
First, give the DSCInitialization metrics storage. This makes the RHOAI
operator create the MonitoringStack, Perses, Prometheus and Thanos querier in
`redhat-ods-monitoring`:

```bash
oc patch dsci default-dsci --type=merge -p '
spec:
  monitoring:
    metrics:
      storage:
        retention: "7d"
        size: "5Gi"
'

# Wait for the monitoring stack and Perses
for c in MonitoringStackAvailable PersesAvailable; do
  until [ "$(oc get dsci default-dsci -o jsonpath="{.status.conditions[?(@.type==\"$c\")].status}")" = True ]; do sleep 10; done
  echo "$c: True"
done
```

Then turn on MaaS telemetry for per-user and per-model metrics. MaaS creates
the `default-tenant` MaasTenantConfig once it is running:

```bash
until oc get maastenantconfig default-tenant -n models-as-a-service >/dev/null 2>&1; do sleep 10; done
oc patch maastenantconfig default-tenant -n models-as-a-service --type=merge -p '
spec:
  telemetry:
    enabled: true
    metrics:
      captureModelUsage: true
      captureUser: true
'
```

> **Note:** `captureUser` records the user's identity on every request. Check
> GDPR and privacy requirements before enabling it in production.

### 5. Expose the MaaS API

```bash
CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')
sed "s/REPLACE_WITH_CLUSTER_DOMAIN/${CLUSTER_DOMAIN}/" maas/maas-api-external-route.yaml | oc apply -f -
echo "MaaS API: https://maas.${CLUSTER_DOMAIN}"
```

## Verify

```bash
# Gateway ready
oc wait --for=condition=Programmed gateway/maas-default-gateway -n openshift-ingress --timeout=60s

# Monitoring stack and Perses available (both should show True)
for c in MonitoringStackAvailable PersesAvailable; do
  echo "$c: $(oc get dsci default-dsci -o jsonpath="{.status.conditions[?(@.type==\"$c\")].status}")"
done

# Telemetry on (should show true)
oc get maastenantconfig default-tenant -n models-as-a-service -o jsonpath='{.spec.telemetry.enabled}{"\n"}'

# MaaS API reachable and enforcing auth (should show 401). Right after setup
# it can return 503 for a minute or two while maas-api and the gateway start,
# so retry for up to 3 minutes.
CLUSTER_DOMAIN=$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')
for i in $(seq 1 18); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "https://maas.${CLUSTER_DOMAIN}/v1/models")
  [ "$code" = 401 ] && break
  sleep 10
done
echo "$code"
```

## For consumer demos

A demo that serves models through this base adds:

- The `maas.opendatahub.io/gateway-access: "true"` label on its model
  namespace, in the same manifest as the namespace's other labels. Without
  it the model's HTTPRoute gets `NotAllowedByListeners` and MaaS cannot route
  to it.
- Its models as `LLMInferenceService`s in the model namespace, with the
  `maas-default-gateway` (namespace `openshift-ingress`) as their router
  gateway.
- A `MaaSModelRef` per model, in the model namespace.
- A `MaaSAuthPolicy` and a `MaaSSubscription` in the `models-as-a-service`
  namespace, and the users or group they grant. After adding a user to a
  group, wait about 90 seconds before creating their API key: group
  membership is cached.

Users create API keys at `https://maas.<cluster-domain>/v1/api-keys`.
[`../demo-claude-via-open-source-models/`](../demo-claude-via-open-source-models/)
is the reference consumer.

## Usage dashboards

The MaaS usage dashboard is in the OpenShift AI console at
**Observe & monitor → Dashboard**. It shows authorized calls and token usage
per user and model, and rate-limited requests when token quotas are exceeded.

Usage reaches the dashboard a few minutes after the requests: Limitador's
counters go through the OpenTelemetry collector into the RHOAI Prometheus
(about 5 minutes for the first data after telemetry is enabled). Per-user
counts start from when telemetry was enabled. To check that data is arriving:

```bash
oc exec -n redhat-ods-monitoring prometheus-data-science-monitoringstack-0 -c prometheus -- \
  curl -sk --get https://localhost:9090/api/v1/query \
  --data-urlencode 'query=sum by (model, user) (authorized_hits_total{user!=""})' \
  | jq '.data.result[] | {model: .metric.model, user: .metric.user, tokens: .value[1]}'
```

## Troubleshooting

### LLMInferenceService reports `AuthPolicy CRD not available`

The `llmisvc-controller-manager` caches CRD discovery at startup. If RHCL was
installed after the controller started, it does not see the AuthPolicy CRD
even though it exists. Step 1 installs RHCL early to avoid this. To recover:

```bash
oc rollout restart deployment/llmisvc-controller-manager -n redhat-ods-applications
```

### Connections drop every 45-60 seconds

Symptoms: `ServerDisconnectedError` or `TransferEncodingError` in clients, and
`filter_chain_is_being_removed` in Envoy logs. Non-deterministic ordering in
Kuadrant regenerated the gateway's EnvoyFilter every second; fixed upstream in
[PR #2184](https://github.com/Kuadrant/kuadrant-operator/pull/2184) (Kuadrant
Operator v1.5.3), which RHOAI 3.5 should include. Check that the generation
stays still, and if it keeps climbing, scale the Kuadrant operator down:

```bash
oc get envoyfilter -n openshift-ingress kuadrant-maas-default-gateway -o jsonpath='{.metadata.generation}{"\n"}'
oc scale deployment/kuadrant-operator-controller-manager -n openshift-operators --replicas=0
```

Details: [kuadrant-reconciliation-loop-bug.md](../demo-claude-via-open-source-models/docs/kuadrant-reconciliation-loop-bug.md).

### Streaming responses cut off mid-stream

Symptoms: `TransferEncodingError: Not enough data to satisfy transfer length header`
or `ServerDisconnectedError` on responses longer than 5 minutes. The gateway's
default stream idle timeout (5 minutes) and payload processing timeout (300s)
cause this; step 3 sets both to infinite. Check that the overrides are in
place (`message_timeout` and `grpc_timeout` should show `0s`):

```bash
oc get envoyfilter -n openshift-ingress maas-stream-timeout maas-payload-processing-timeout-override
oc get envoyfilter -n openshift-ingress maas-payload-processing-timeout-override -o json | \
  jq '.spec.configPatches[] | .patch.value.typed_config | {message_timeout, grpc_timeout: .grpc_service.timeout}'
```

### Gateway pods OOMKilled

`maas/gateway.yaml` includes a ConfigMap that raises the gateway's istio-proxy
memory to 2Gi. Re-apply it if the gateway was created without it.

## Cleanup

Clean up every consumer demo first. Removing MaaS also deletes the
`redhat-ai-gateway-infra` namespace.

```bash
# External route and timeout fixes
oc delete route maas-api-external -n openshift-ingress
oc delete envoyfilter maas-payload-processing-timeout-override -n openshift-ingress
oc delete -f maas/stream-timeout-envoyfilter.yaml

# MaaS infrastructure. Deleting postgres.yaml also deletes its PVC, and with
# it all API keys and subscription records: they cannot be recovered.
oc delete -f maas/gateway.yaml
oc delete -f maas/postgres.yaml
oc delete -f maas/authorino.yaml
oc delete -f maas/kuadrant.yaml

# Switch MaaS off on the shared DataScienceCluster
oc patch datasciencecluster default-dsc --type merge \
  -p '{"spec":{"components":{"aigateway":{"managementState":"Removed"}}}}'

# Operators (optional: other workloads may depend on these)
oc delete -f operators/rhcl.yaml
oc delete -f operators/opentelemetry.yaml
oc delete -f operators/cluster-observability-operator.yaml
# Keep cert-manager while RHOAI is installed: RHOAI v3 requires it.
oc delete -f operators/cert-manager.yaml
```

The DSCInitialization metrics storage stays: other RHOAI dashboards use it.
