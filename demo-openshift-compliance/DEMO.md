# Stage Script: Compliance Scanning with the Compliance Operator

Live part: about 4 minutes. The CIS scan itself takes about 1.5 minutes
(92 seconds on ROSA HCP on 2026-12-11; about 2 minutes on OSD, where the
control-plane nodes are scanned too) and runs on stage while you talk; every other
command answers in about a second.

The Compliance Operator scans the nodes against the CIS benchmark from
inside the cluster. On ROSA with hosted control planes the control plane is
Red Hat's and hidden, so the scan covers the worker nodes you run; on OSD,
ROSA classic and ARO it covers the control-plane nodes too.

## The day before

1. Install the operator (README Setup, steps 1 and 2) on the stage cluster and
   check the profiles are loaded.
2. Rehearse the script below once, then reset (After the talk), so no scan
   results are left from the rehearsal.

## 15 minutes before you go on

From the `demo-openshift-compliance` folder:

```bash
# You are logged in to the right cluster.
oc whoami

# The operator is installed: compliance-operator.v1.10.1 ... Succeeded
oc get csv -n openshift-compliance | grep compliance-operator

# The CIS profile is there: prints ocp4-cis-node
oc get profiles.compliance -n openshift-compliance --no-headers | awk '{print $1}' | grep -x ocp4-cis-node

# No CIS scan from a rehearsal is left: prints nothing
oc get compliancesuite cis-compliance -n openshift-compliance --ignore-not-found
```

## On screen

| Tab | What | Starting state |
|:---|:---|:---|
| 1 | Terminal in `demo-openshift-compliance` | An empty prompt |
| 2 | `scansettingbinding-cis.yaml` in an editor | Open |

## Running it

### 1. The operator and its benchmarks (tab 1)

```bash
oc get csv -n openshift-compliance | grep compliance-operator
oc get profiles.compliance -n openshift-compliance --no-headers | awk '{print $1}' | grep -E 'cis-node|pci-dss-node-4-0'
```

> "The Compliance Operator ships the benchmarks as profiles: CIS, PCI-DSS
> and more. No agents on the nodes."

<!-- time: about 1 s of commands (measured 2026-12-11), about 30 s of talk (estimated) -->

### 2. Start a CIS scan (tabs 2 and 1)

Show the binding in tab 2: one profile, `ocp4-cis-node`, bound to the
`default` ScanSetting (daily at 01:00; worker nodes on ROSA HCP, control-plane
and worker nodes on OSD, ROSA classic and ARO). Then apply it:

```bash
oc apply -f scansettingbinding-cis.yaml
oc get compliancesuite cis-compliance -n openshift-compliance -w
```

> "Binding a profile to a schedule starts a scan straight away and then every
> night. The results are Kubernetes objects, so they can feed your audit
> tooling."

Talk while the scan runs; stop the watch (Ctrl+C) when PHASE is `DONE`.

<!-- time: 92 s for the scan to finish (measured 2026-12-11), talked over -->

### 3. The results (tab 1)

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

On ROSA HCP on 2026-12-11 the worker scan printed
`PASS=54 FAIL=0 MANUAL=0 INCONSISTENT=6`. On OSD on 2026-12-14: worker
`PASS=57`, master `PASS=94`, nothing else.

<!-- time: about 1 s (measured 2026-12-11), about 30 s of talk (estimated) -->

### 4. Why some are inconsistent (tab 1)

Only on a mixed-architecture cluster; skip this step if the counts show no
INCONSISTENT results (the command prints nothing).

```bash
oc get compliancecheckresults -n openshift-compliance \
  -l compliance.openshift.io/check-status=INCONSISTENT -o json \
  | jq -r '.items[] | "\(.metadata.name)  \(.metadata.annotations["compliance.openshift.io/inconsistent-source"])"'
```

> "Inconsistent means the nodes did not all agree. Here it is one node: our
> Graviton node, where these Open vSwitch file checks do not apply. The
> operator checks every node, so a mixed fleet shows up here, not in a
> spreadsheet."

<!-- time: about 1 s (measured 2026-12-11), about 45 s of talk (estimated) -->

### 5. What a check tells you (tab 1)

```bash
oc get compliancecheckresults -n openshift-compliance --no-headers | awk 'NR==1{print $1}' \
  | xargs -I{} oc get compliancecheckresult {} -n openshift-compliance -o jsonpath='{.description}{"\n"}{.instructions}{"\n"}'
```

> "Each check carries its rationale and how to verify or fix it by hand.
> Where the operator can fix a failure itself, it creates a remediation
> object you can apply."

<!-- time: about 1 s (measured 2026-12-11), about 30 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| What about the control plane? | It is Red Hat's responsibility. On ROSA with hosted control planes it is not visible to the cluster, so these are node profiles; on OSD, ROSA classic and ARO the control-plane nodes are scanned too, and the README has an optional platform scan. Findings there go to Red Hat support, not remediations. |
| Can it fix things? | Yes, through `ComplianceRemediation` objects; there were none for the CIS scan. Do not apply them to control-plane nodes on a managed cluster. |
| Other benchmarks? | A PCI-DSS 4.0 binding is in the same folder; `oc get profiles.compliance -n openshift-compliance` lists them all. FedRAMP High scans fail in Compliance Operator 1.10.1, so it is not offered. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| The suite stays at LAUNCHING or RUNNING past 3 minutes | Move on to the talking points and show the results of the rehearsal scan from your notes |
| The counts are all 0 | The scan has not finished: re-run the watch from step 2 |

## After the talk

Reset for the next run (this deletes the scan results):

```bash
oc delete -f scansettingbinding-cis.yaml
```
