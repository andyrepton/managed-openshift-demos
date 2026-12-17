# OpenShift AI Base Demo

This is the shared base install for the AI demos in this repo, not a demo on its
own. On a cluster with GPU nodes, it installs Node Feature Discovery to detect
the GPUs, the NVIDIA GPU Operator to load drivers and make them schedulable, and
Red Hat OpenShift AI with a DataScienceCluster, then verifies that GPUs are
allocatable and OpenShift AI is ready. Model-serving demos build on it, so the
GPU and OpenShift AI setup is written once instead of in every demo.

Tested: 2026-12-17, ROSA HCP upgraded in place to OpenShift 5.0.6 (RHEL CoreOS 10.2): GPU operator v26.7.3 with driver 595.112.07, ClusterPolicy `ready`, Granite served. Not yet tested with these versions: a fresh install, on 4.22 or 5.0.

## Prerequisites

- OpenShift cluster with GPU nodes (e.g. `deploy_ai_machine_pool = true` in terraform)
- `oc` CLI logged in as cluster-admin

## Setup

### 1. Deploy NFD Operator

```bash
oc apply -f nfd.yaml
```

Wait for the CSV to succeed. Match it by name: CSVs of operators installed for
all namespaces (such as RHOAI) are copied into every namespace and would match
"Succeeded" too.

```bash
until oc get csv -n openshift-nfd 2>/dev/null | grep nfd | grep -q Succeeded; do sleep 10; done
oc get csv -n openshift-nfd | grep nfd
```

### 2. Create NFD Instance

```bash
oc apply -f nfd-instance.yaml
```

### 3. Deploy NVIDIA GPU Operator

```bash
oc apply -f nvidia-gpu-operator.yaml
```

Wait for the CSV:

```bash
until oc get csv -n nvidia-gpu-operator 2>/dev/null | grep gpu-operator | grep -q Succeeded; do sleep 10; done
oc get csv -n nvidia-gpu-operator | grep gpu-operator
```

### 4. Create ClusterPolicy

```bash
oc apply -f nvidia-cluster-policy.yaml
```

### 5. Deploy RHOAI Operator

```bash
# Creates the redhat-ods-operator namespace, OperatorGroup and Subscription
oc apply -f subscription.yaml
```

Wait for the CSV:

```bash
until oc get csv -n redhat-ods-operator 2>/dev/null | grep rhods-operator | grep -q Succeeded; do sleep 10; done
oc get csv -n redhat-ods-operator | grep rhods-operator
```

### 6. Create DataScienceCluster

```bash
oc apply -f data-science-cluster.yaml
```

## Verify

```bash
# GPU detected by NFD
oc get nodes -l feature.node.kubernetes.io/pci-10de.present=true

# NVIDIA drivers running
oc get clusterpolicy gpu-cluster-policy -o jsonpath='{.status.state}'
# Expected: ready

# GPU allocatable
oc get nodes -l nvidia.com/gpu.present=true -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.allocatable.nvidia\.com/gpu}{"\n"}{end}'

# RHOAI ready
oc get datasciencecluster default-dsc -o jsonpath='{.status.phase}'
# Expected: Ready
```

## Notes

- **GPU operator and driver versions.** The GPU operator follows the `v26.7`
  channel, and the ClusterPolicy pins the NVIDIA driver to 595.112.07. The
  drivers that GPU operator v26.7.3 ships by default crash-loop on OpenShift
  5.0, whose nodes run RHEL CoreOS 10: the driver container stops at
  `Module i2c_core not found` because RHEL 10 builds that module into the
  kernel ([NVIDIA/gpu-driver-container#1063](https://github.com/NVIDIA/gpu-driver-container/pull/1063)).
  595.112.07 has the fix and logs `Module i2c_core is built into the kernel,
  skipping`.
- **Changing the GPU operator or driver on a running cluster.** The driver
  DaemonSet updates `OnDelete`, so a new channel or driver version is not
  rolled out until the old driver pod is deleted (`oc delete pod -n
  nvidia-gpu-operator -l app.kubernetes.io/component=nvidia-driver`); the new pod then
  builds and loads the driver in a few minutes.
- **A model on a single GPU node.** When the GPU node is new (a machine pool
  upgrade or replacement), a model pod can take the GPU before NVIDIA's
  validator runs; the validator then cannot get a GPU and the ClusterPolicy
  stays `notReady` although the GPU works. Scale the model to 0 until the
  ClusterPolicy is `ready`, then back to 1.

## Cleanup

```bash
oc delete datasciencecluster default-dsc
oc delete -f subscription.yaml
oc delete -f namespace.yaml
oc delete clusterpolicy gpu-cluster-policy
oc delete -f nvidia-gpu-operator.yaml
oc delete nodefeaturediscovery nfd-instance -n openshift-nfd
oc delete -f nfd.yaml
```
