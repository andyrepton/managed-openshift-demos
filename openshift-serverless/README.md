# OpenShift Serverless

This folder installs the Red Hat OpenShift Serverless operator on a managed
OpenShift cluster such as ROSA: it creates the `openshift-serverless`
namespace, its OperatorGroup and a Subscription to the `stable` channel. The
operator provides the Knative Serving and Knative Eventing APIs
(`KnativeServing`, `KnativeEventing`), so workloads can scale to zero and react
to events. It is a building block for demos that need Knative, rather than a
demo on its own.

Tested: 2026-12-11, ROSA HCP 4.22.12, Serverless operator 1.37.4 (the CSV
reached the channel head after this subscription replaced an older pinned
one). 2026-12-14, OSD on GCP 4.22.13, clean install from this folder,
Serverless operator 1.37.4 (CSV Succeeded in about 84 seconds).

## Prerequisites

* A managed OpenShift cluster (ROSA, ARO or OSD).
* `oc` CLI with cluster-admin access.

## Setup

Run these from this folder:

```bash
oc apply -f namespace.yaml
oc apply -f subscription.yaml
```

## Verify

The operator installs in a few minutes (about 3.5 minutes on 2026-12-11):

```bash
until oc get csv -n openshift-serverless 2>/dev/null | grep serverless-operator | grep -q Succeeded; do sleep 10; done
oc get csv -n openshift-serverless | grep serverless-operator

# The Knative operator APIs are available: prints KnativeEventing KnativeServing
oc api-resources --api-group=operator.knative.dev --no-headers | awk '{print $NF}' | tr '\n' ' '
```

To run Knative services, create a `KnativeServing` resource in the
`knative-serving` namespace, as the
[OpenShift Serverless documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_serverless/)
describes; this folder does not create one.

## Clean Up

Remove anything that uses Knative first. Then:

```bash
oc delete -f subscription.yaml
oc delete csv -n openshift-serverless \
  "$(oc get csv -n openshift-serverless -o name | grep serverless-operator | cut -d/ -f2)"
oc delete -f namespace.yaml
```
