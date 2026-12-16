# Compliance Scanning with the Compliance Operator

This demo installs the OpenShift Compliance Operator on a managed OpenShift
cluster and scans the nodes against an industry benchmark (CIS, with
PCI-DSS 4.0 as an alternative), then reads the results per
check. Security and audit teams get repeatable, scheduled evidence of how the
cluster's nodes measure up, from inside the cluster and with no agents to
install on the nodes. It is here to show compliance scanning on managed
OpenShift, where the control plane is Red Hat's responsibility. On ROSA with
hosted control planes (HCP) the scans cover the worker nodes you run; on OSD,
ROSA classic and ARO they also cover the control-plane nodes.

Tested: 2026-12-11, ROSA HCP 4.22.12, and 2026-12-14, OSD on Google Cloud
4.22.13, both with Compliance Operator 1.10.1.

## Prerequisites

* A ROSA, ARO or OSD cluster.
* `oc` CLI with cluster-admin access, and `jq`.

This demo uses the node profiles (`*-node`), which work on every managed
cluster. On ROSA HCP the control plane is not visible to the cluster, and the
operator's `default` ScanSetting targets only the `worker` role, so each
binding produces one scan (`<profile>-worker`). On OSD, ROSA classic and ARO
the `default` ScanSetting targets the `master` and `worker` roles, so each
binding produces a `<profile>-master` and a `<profile>-worker` scan; infra
nodes are part of the worker scan. Check the roles on your cluster with
`oc get scansetting default -n openshift-compliance -o jsonpath='{.roles}'`.

## Setup

Run these from this folder.

### 1. Install the Compliance Operator

```bash
oc apply -f namespace.yaml
oc apply -f operator-group.yaml
oc apply -f subscription.yaml

# Wait for the operator (about a minute)
until oc get csv -n openshift-compliance 2>/dev/null | grep compliance-operator | grep -q Succeeded; do sleep 10; done
oc get csv -n openshift-compliance | grep compliance-operator
```

### 2. Check the profiles

The operator loads the benchmark profiles from two profile bundles (`ocp4`
and `rhcos4`) a minute or so after it starts; wait until both are `VALID`. The
bindings in this folder use `ocp4-cis-node` and `ocp4-pci-dss-node-4-0`, and
`ocp4-cis` for the optional platform scan. On ROSA HCP the operator does not
offer the platform profiles, so the command lists only the first two:

```bash
until [ "$(oc get profilebundles.compliance -n openshift-compliance -o jsonpath='{.items[*].status.dataStreamStatus}' 2>/dev/null)" = "VALID VALID" ]; do sleep 10; done
oc get profiles.compliance -n openshift-compliance --no-headers | awk '{print $1}' | grep -E '^ocp4-(cis|cis-node|pci-dss-node-4-0)$'
```

`ocp4-cis-node` always means the newest CIS benchmark the operator ships
(`ocp4-cis-node-1-9` and `ocp4-cis-node-2-0` in 1.10.1); pin a versioned
profile in `scansettingbinding-cis.yaml` if you need a fixed benchmark version.

## Run a scan

Binding a profile to the `default` ScanSetting starts a scan straight away,
and then daily at 01:00:

```bash
oc apply -f scansettingbinding-cis.yaml

# The scan takes about 1.5 minutes on ROSA HCP, about 2 minutes when the
# control-plane nodes are included
until [ "$(oc get compliancesuite cis-compliance -n openshift-compliance -o jsonpath='{.status.phase}' 2>/dev/null)" = DONE ]; do sleep 15; done
oc get compliancesuite cis-compliance -n openshift-compliance
```

A node scan does not start while a node in its role is cordoned, for example
during a machine config update: the scan stays `PENDING`, with an
`UnschedulableNode` event, until the node is schedulable again
(`oc get events -n openshift-compliance | grep Unschedulable`).

## Read the results

Count the checks by status, per scan in the suite (`ocp4-cis-node-worker`,
plus `ocp4-cis-node-master` where the control plane is scanned):

```bash
for scan in $(oc get compliancesuite cis-compliance -n openshift-compliance -o jsonpath='{.status.scanStatuses[*].name}'); do
  printf '%s: ' "$scan"
  for st in PASS FAIL MANUAL INCONSISTENT; do
    printf '%s=%s ' "$st" "$(oc get compliancecheckresults -n openshift-compliance \
      -l compliance.openshift.io/scan-name=$scan,compliance.openshift.io/check-status=$st \
      --no-headers 2>/dev/null | wc -l | tr -d ' ')"
  done; echo
done
```

On the ROSA HCP test cluster (2026-12-11) the worker scan had 54 PASS, 0 FAIL,
and 6 INCONSISTENT. On the OSD test cluster (2026-12-14) the suite was
`COMPLIANT`: the worker scan had 57 PASS and the master scan 94 PASS, with no
FAIL and no INCONSISTENT. The suite's result is `INCONSISTENT` when the nodes
do not all agree. Find out which node differs:

```bash
oc get compliancecheckresults -n openshift-compliance \
  -l compliance.openshift.io/check-status=INCONSISTENT -o json \
  | jq -r '.items[] | "\(.metadata.name)  \(.metadata.annotations["compliance.openshift.io/inconsistent-source"])"'
```

On the ROSA HCP test cluster all six were Open vSwitch file-ownership checks,
three files each checked under two paths (`-hugetlbfs` and `-openvswitch`): on
the one Graviton (arm64) node the `-hugetlbfs` checks are `NOT-APPLICABLE` and
the `-openvswitch` checks pass, and on the other nodes it is the other way
round. With a single-architecture cluster there are usually no INCONSISTENT
results and the command prints nothing.

Read one check's rationale and instructions:

```bash
oc get compliancecheckresults -n openshift-compliance --no-headers | awk 'NR==1{print $1}' \
  | xargs -I{} oc get compliancecheckresult {} -n openshift-compliance -o jsonpath='{.description}{"\n"}{.instructions}{"\n"}'
```

Failed checks that the operator can fix appear as `ComplianceRemediation`
objects (`oc get complianceremediations -n openshift-compliance`). The CIS
scan produced none on either test cluster.

The PCI-DSS 4.0 binding runs the same way, with its own suite
(`pci-dss-compliance`). Wait for it, then count its checks per scan:

```bash
oc apply -f scansettingbinding-pci-dss.yaml
until [ "$(oc get compliancesuite pci-dss-compliance -n openshift-compliance -o jsonpath='{.status.phase}' 2>/dev/null)" = DONE ]; do sleep 15; done
oc get compliancesuite pci-dss-compliance -n openshift-compliance

for scan in $(oc get compliancesuite pci-dss-compliance -n openshift-compliance -o jsonpath='{.status.scanStatuses[*].name}'); do
  printf '%s: ' "$scan"
  for st in PASS FAIL MANUAL INCONSISTENT; do
    printf '%s=%s ' "$st" "$(oc get compliancecheckresults -n openshift-compliance \
      -l compliance.openshift.io/scan-name=$scan,compliance.openshift.io/check-status=$st \
      --no-headers 2>/dev/null | wc -l | tr -d ' ')"
  done; echo
done
```

On the ROSA HCP test cluster (2026-12-11) it took about a minute: 56 PASS,
0 FAIL, 6 INCONSISTENT, the same Graviton node. On the OSD test cluster
(2026-12-14) the suite was `NON-COMPLIANT`: the worker scan had 59 PASS, and
the master scan 105 PASS and 3 FAIL (`directory-access-var-log-kube-audit`,
`directory-access-var-log-oauth-audit` and `directory-access-var-log-ocp-audit`),
each with a `ComplianceRemediation` in state `NotApplied`.

On a managed cluster the control plane is Red Hat's responsibility. Do not
apply remediations to the control-plane nodes or to the managed API
configuration; raise those findings with Red Hat support instead.

### Optional: scan the platform (OSD, ROSA classic, ARO)

Where the control plane is visible to the cluster, the platform profile
`ocp4-cis` checks the cluster's API and configuration objects, not the nodes.
This is not for ROSA HCP. The binding is in `scansettingbinding-cis-platform.yaml`:

```bash
oc apply -f scansettingbinding-cis-platform.yaml

until [ "$(oc get compliancesuite cis-platform-compliance -n openshift-compliance -o jsonpath='{.status.phase}' 2>/dev/null)" = DONE ]; do sleep 15; done
oc get compliancesuite cis-platform-compliance -n openshift-compliance
```

It produces a single scan, `ocp4-cis`; count its results with the loop above
and `cis-platform-compliance` in place of `cis-compliance`. On the OSD test
cluster (2026-12-14) it took about a minute: 60 PASS, 8 FAIL, 21 MANUAL. The
FAILs are mostly managed-service design choices or customer configuration,
such as `kubeadmin-removed`, `audit-log-forwarding-enabled`,
`ocp-allowed-registries` and `configure-network-policies-namespaces`. One
FAIL, `api-server-encryption-provider-cipher`, comes with a
`ComplianceRemediation` that changes the cluster `APIServer` object. The same
caution applies: do not apply remediations to the managed API configuration;
raise findings about it with Red Hat support.

FedRAMP High is not included: in Compliance Operator 1.10.1 the
`ocp4-high-node`, `ocp4-high-node-rev-4` and `rhcos4-high` profiles are listed
but every scan with them ends in `ERROR` ("No profile matching suffix ... was
found" in the content). Re-check with a newer operator before adding it back.

## Clean Up

Delete the scans and profile bundles while the operator is still running: it
removes their finalizers, and without it the namespace stays in `Terminating`.

```bash
oc delete -f scansettingbinding-cis.yaml -f scansettingbinding-pci-dss.yaml \
  -f scansettingbinding-cis-platform.yaml --ignore-not-found
oc delete compliancesuites,compliancescans,profilebundles.compliance --all -n openshift-compliance
oc delete -f subscription.yaml
oc delete csv -n openshift-compliance \
  "$(oc get csv -n openshift-compliance -o name | grep compliance-operator | cut -d/ -f2)"
oc delete -f operator-group.yaml
oc delete -f namespace.yaml
```
