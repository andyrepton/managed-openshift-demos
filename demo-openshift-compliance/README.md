# Compliance Scanning with the Compliance Operator

This demo installs the OpenShift Compliance Operator on a managed OpenShift
cluster and scans the worker nodes against an industry benchmark (CIS, with
PCI-DSS 4.0 as an alternative), then reads the results per
check. Security and audit teams get repeatable, scheduled evidence of how the
cluster's nodes measure up, from inside the cluster and with no agents to
install on the nodes. It is here to show compliance scanning on ROSA, where the
hosted control plane is Red Hat's responsibility and the scans cover the
worker nodes you run.

Tested: 2026-12-11, ROSA HCP 4.22.12, Compliance Operator 1.10.1.

## Prerequisites

* A ROSA, ARO or OSD cluster.
* `oc` CLI with cluster-admin access, and `jq`.

On ROSA with hosted control planes the control plane is not visible to the
cluster, so this demo uses the node profiles (`*-node`). The operator's
`default` ScanSetting already targets only the `worker` role there.

## Setup

Run these from this folder.

### 1. Install the Compliance Operator

```bash
oc apply -f namespace.yaml
oc apply -f operator-group.yaml
oc apply -f subscription.yaml

# Wait for the operator (about 30 seconds on 2026-12-11)
until oc get csv -n openshift-compliance 2>/dev/null | grep compliance-operator | grep -q Succeeded; do sleep 10; done
oc get csv -n openshift-compliance | grep compliance-operator
```

### 2. Check the profiles

The operator loads the benchmark profiles a minute or so after it starts. The
bindings in this folder use `ocp4-cis-node` and `ocp4-pci-dss-node-4-0`:

```bash
until [ "$(oc get profiles.compliance -n openshift-compliance --no-headers 2>/dev/null | wc -l)" -gt 5 ]; do sleep 10; done
oc get profiles.compliance -n openshift-compliance --no-headers | awk '{print $1}' | grep -E '^ocp4-(cis-node|pci-dss-node-4-0)$'
```

`ocp4-cis-node` always means the newest CIS benchmark the operator ships
(`ocp4-cis-node-1-9` and `ocp4-cis-node-2-0` in 1.10.1); pin a versioned
profile in `scansettingbinding-cis.yaml` if you need a fixed benchmark version.

## Run a scan

Binding a profile to the `default` ScanSetting starts a scan straight away,
and then daily at 01:00:

```bash
oc apply -f scansettingbinding-cis.yaml

# The scan takes about 1.5 minutes
until [ "$(oc get compliancesuite cis-compliance -n openshift-compliance -o jsonpath='{.status.phase}' 2>/dev/null)" = DONE ]; do sleep 15; done
oc get compliancesuite cis-compliance -n openshift-compliance
```

## Read the results

Count the checks by status:

```bash
for st in PASS FAIL MANUAL INCONSISTENT; do
  printf '%s=%s ' "$st" "$(oc get compliancecheckresults -n openshift-compliance \
    -l compliance.openshift.io/scan-name=ocp4-cis-node-worker,compliance.openshift.io/check-status=$st \
    --no-headers 2>/dev/null | wc -l | tr -d ' ')"
done; echo
```

On 2026-12-11: 54 PASS, 0 FAIL, and 6 INCONSISTENT. The suite's result is
`INCONSISTENT` when the nodes do not all agree. Find out which node differs:

```bash
oc get compliancecheckresults -n openshift-compliance \
  -l compliance.openshift.io/check-status=INCONSISTENT -o json \
  | jq -r '.items[] | "\(.metadata.name)  \(.metadata.annotations["compliance.openshift.io/inconsistent-source"])"'
```

On the test cluster all six were Open vSwitch file-ownership checks that are
`NOT-APPLICABLE` on the one Graviton (arm64) node and pass everywhere else.

Read one check's rationale and instructions:

```bash
oc get compliancecheckresults -n openshift-compliance --no-headers | awk 'NR==1{print $1}' \
  | xargs -I{} oc get compliancecheckresult {} -n openshift-compliance -o jsonpath='{.description}{"\n"}{.instructions}{"\n"}'
```

Failed checks that the operator can fix appear as `ComplianceRemediation`
objects (`oc get complianceremediations -n openshift-compliance`). There were
none on the test cluster.

The PCI-DSS 4.0 binding runs the same way, with its own suite
(`pci-dss-compliance`; on 2026-12-11 it took about a minute: 56 PASS, 0 FAIL,
6 INCONSISTENT, the same Graviton node):

```bash
oc apply -f scansettingbinding-pci-dss.yaml
```

FedRAMP High is not included: in Compliance Operator 1.10.1 the
`ocp4-high-node`, `ocp4-high-node-rev-4` and `rhcos4-high` profiles are listed
but every scan with them ends in `ERROR` ("No profile matching suffix ... was
found" in the content). Re-check with a newer operator before adding it back.

## Clean Up

```bash
oc delete -f scansettingbinding-cis.yaml -f scansettingbinding-pci-dss.yaml --ignore-not-found
oc delete -f subscription.yaml
oc delete csv -n openshift-compliance \
  "$(oc get csv -n openshift-compliance -o name | grep compliance-operator | cut -d/ -f2)"
oc delete -f operator-group.yaml
oc delete -f namespace.yaml
```
