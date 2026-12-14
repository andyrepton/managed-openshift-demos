# OpenShift Virtualization

This folder installs OpenShift Virtualization on a managed OpenShift cluster
from the command line: it creates the namespace, OperatorGroup and
Subscription, then a default HyperConverged resource that turns the feature on.
The cluster can then run virtual machines alongside containers, so existing VM
workloads can move onto the same platform. On Red Hat OpenShift Service on AWS
(ROSA) it needs a bare-metal machine pool; on Azure Red Hat OpenShift (ARO) it
runs on ordinary Azure VMs of a supported size. It is here as the base for the
repo's virtualization demos.

Tested: 2026-11-05, ROSA HCP 4.22.12, OpenShift Virtualization 4.22.12, one m5.metal node. 2026-12-01, ARO 4.22.24 (installed as 4.21.22, upgraded), OpenShift Virtualization 4.22.16: setup steps 1 to 3.

## Prerequisites

* On ROSA: a bare-metal worker. Apply
  [andys-demo-cluster-tf](../andys-demo-cluster-tf) with
  `deploy_virt_machine_pool = true` (one `m5.metal` node, labelled
  `node_type=metal`). A metal node takes 15 minutes or more to join.
* On OSD on Google Cloud: a bare-metal pool and a Hyperdisk storage class; see
  [demo-openshift-virt-on-osd](../demo-openshift-virt-on-osd), which also
  replaces the default HyperConverged below.
* On ARO (standard architecture, 4.18 or later): no metal pool. Azure offers
  nested virtualization, but Microsoft supports OpenShift Virtualization only
  on Dsv5, Esv5 or Dsv6 workers with 8 or more cores
  ([Microsoft Learn](https://learn.microsoft.com/en-us/azure/openshift/howto-create-openshift-virtualization)).
  [demo-bgp-on-aro](../demo-bgp-on-aro) adds a Dsv6 worker and pins VMs to it.
* `oc` CLI with cluster-admin access.

## Setup

Run these from this folder.

### 1. Install the operator

```bash
oc apply -f namespace.yaml -f operator-group.yaml -f subscription.yaml
until oc get csv -n openshift-cnv 2>/dev/null | grep kubevirt-hyperconverged | grep -q Succeeded; do sleep 10; done
```

### 2. Turn on virtualization

The `HyperConverged` resource can only be created once the operator has
installed its CRD, which is why it is a separate step:

```bash
oc apply -f hyperconverged.yaml
oc wait hyperconverged/kubevirt-hyperconverged -n openshift-cnv --for=condition=Available --timeout=20m
```

### 3. Verify

The metal node is Ready, and it is the only node that offers KVM to virtual
machines (OpenShift Virtualization runs on every worker, but only bare metal
has `/dev/kvm`):

```bash
oc get nodes -l node_type=metal
oc get nodes -o custom-columns='NAME:.metadata.name,TYPE:.metadata.labels.node\.kubernetes\.io/instance-type,KVM:.status.allocatable.devices\.kubevirt\.io/kvm'
```

The metal node shows `1k` in the `KVM` column and every other node `0`. This
can take a minute or two after the node joins. **Virtualization** then appears
in the console's navigation.

On ARO there is no metal node, so the first command returns nothing, and every
worker shows `1k` in the `KVM` column: Azure gives the ordinary workers nested
virtualization too, including sizes that are not supported for VMs (the
default D4s_v3). Pin VMs to supported nodes with the HyperConverged VM
placement (`spec.deployment.nodePlacements.workload` in the `v1` API) instead,
as [demo-bgp-on-aro](../demo-bgp-on-aro) does,
and check it after applying that demo's patch:

```bash
oc get hyperconverged kubevirt-hyperconverged -n openshift-cnv -o jsonpath='{.spec.deployment.nodePlacements.workload}{"\n"}'
```

## Replacing or removing the metal node

Stop the virtual machines on it first:

```bash
oc patch vm <name> -n <namespace> --type merge -p '{"spec":{"runStrategy":"Halted"}}'
```

VMs default to the `LiveMigrate` eviction strategy, and with one metal node and
EBS (ReadWriteOnce) storage they cannot migrate, so eviction is refused and the
node never drains: a machine pool delete or replace then hangs. Set
`runStrategy: Always` again once the new node is up.

## Clean Up

Delete every virtual machine first, then:

```bash
oc delete -f hyperconverged.yaml
oc wait --for=delete hyperconverged/kubevirt-hyperconverged -n openshift-cnv --timeout=10m
oc delete subscription hco-operatorhub -n openshift-cnv
oc delete csv -n openshift-cnv \
  "$(oc get csv -n openshift-cnv -o name | grep kubevirt-hyperconverged | cut -d/ -f2)"
oc delete -f operator-group.yaml -f namespace.yaml
```
