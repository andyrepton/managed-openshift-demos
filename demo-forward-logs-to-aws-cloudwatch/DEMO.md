# Stage Script: Forward Logs to AWS CloudWatch

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes the README's Setup steps 1 to 4 are done (operator, ServiceAccount and
RBAC, role ARN Secret), and that step 5, the `ClusterLogForwarder`, is not.

Live part: about 3.5 minutes (timed 2026-12-11: the commands take about 10
seconds in total, the rest is talk and the AWS console). The live
part is the README's step 5 and its verify: one forwarder, then the logs in
CloudWatch.

The point of the demo: one `ClusterLogForwarder` sends the cluster's
infrastructure and audit logs to CloudWatch, and the cluster holds no AWS keys,
only the ARN of a role it may assume.

## The day before

1. Build the cluster with [andys-demo-cluster-tf](../andys-demo-cluster-tf)
   and `deploy_cloudwatch_logging = true` (the all-in-one test build,
   `test_all_rosa.tfvars`, sets it). This creates the IAM role, output as
   `cloudwatch_iam_role_arn`.
2. Run the README's Setup steps 1 to 4, including the wait for the operator.
3. Rehearse the live part once (step 5 and step 6 of the README), then reset
   as in [After the talk](#after-the-talk). The rehearsal also pulls the
   collector image on every node, so it is not pulled on stage.

The forwarder raises the collector's memory limit to 4Gi: at the default
2Gi the collector on a busy m5.metal node was OOMKilled into
CrashLoopBackOff on 2026-12-11. With 4Gi all collectors ran with no
restarts.

## 15 minutes before you go on

Set the variables from the repository root. The role ARN comes from
`andys-demo-cluster-tf/` (the folder that holds the Terraform state). On the
all-in-one test build, the cluster name and region are `rosa_cluster_name`
and `aws_region` in its tfvars:

```bash
export KUBECONFIG=~/.kube/<cluster>
cd demo-forward-logs-to-aws-cloudwatch
CLUSTER_NAME=<your-cluster-name>
AWS_REGION=<your-region>
ROLE_ARN=$(cd ../andys-demo-cluster-tf && terraform output -raw cloudwatch_iam_role_arn)
```

Run these and check each result:

```bash
# You are logged in: prints cluster-admin.
oc whoami

# The operator is installed: the line ends in Succeeded.
oc get csv -n openshift-logging | grep cluster-logging

# The collector's ServiceAccount exists.
oc get serviceaccount logcollector -n openshift-logging

# The Secret holds only a role ARN: prints the same value as echo "$ROLE_ARN".
oc get secret cloudwatch-role -n openshift-logging -o jsonpath='{.data.role_arn}' | base64 -d; echo

# The forwarder is not there yet: expect "NotFound".
oc get clusterlogforwarder instance -n openshift-logging

# The AWS CLI works: prints your account ID.
aws sts get-caller-identity --query Account --output text

# The log groups are gone from the last run: prints nothing.
aws logs describe-log-groups --region "$AWS_REGION" \
  --log-group-name-prefix "${CLUSTER_NAME}." --query 'logGroups[].logGroupName' --output text
```

If the forwarder or the log groups are still there, run the reset in
[After the talk](#after-the-talk) now.

Also check:

* You are logged in to the AWS console in the browser, in the cluster's
  region, and the session will not expire during the talk.
* You are logged in to the OpenShift console (`oc whoami --show-console`
  prints its URL).

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | Terminal in `demo-forward-logs-to-aws-cloudwatch`, with the variables set | |
| 2 | Editor or `cat logforwarder.yaml` in a second terminal | The forwarder |
| 3 | AWS console, **CloudWatch > Logs > Log groups**, filtered on the cluster name | No log groups |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. No keys on the cluster (tab 1)

Show what the cluster knows about AWS:

```bash
oc get secret cloudwatch-role -n openshift-logging -o jsonpath='{.data.role_arn}' | base64 -d; echo
aws iam get-role --role-name "${ROLE_ARN##*/}" \
  --query 'Role.AssumeRolePolicyDocument.Statement[0].Condition'
```

> "This is everything the cluster holds to talk to CloudWatch: the name of an
> IAM role, not a key. And this is the role's trust policy: only the
> `logcollector` ServiceAccount in `openshift-logging`, on this cluster's OIDC
> provider, may assume it. The credentials it gets are short-lived."

<!-- time: 1 s command (measured 2026-12-11), about 45 s of talk (estimated) -->

### 2. One resource to forward the logs (tab 2, then tab 1)

Show `logforwarder.yaml`: one output of type `cloudwatch` with the
`iamRole` authentication, and one pipeline with `infrastructure` and `audit`
as inputs.

> "With Logging 6 this one resource is the whole configuration. No
> Elasticsearch, no Loki on the cluster: the collector sends straight to
> CloudWatch, one log group per log type."

Apply it with this cluster's name and region:

```bash
sed -e "s/poc-andyr\./${CLUSTER_NAME}./" -e "s/region: eu-west-2/region: ${AWS_REGION}/" \
  logforwarder.yaml | oc apply -f -
oc wait clusterlogforwarder/instance -n openshift-logging --for=condition=Ready --timeout=180s
```

<!-- time: 6 s command, of which 6 s is the forwarder wait (measured 2026-12-11), about 60 s of talk and showing the file (estimated) -->

### 3. The collectors start (tab 1)

```bash
oc get pods -n openshift-logging -l app.kubernetes.io/instance=instance
```

Run straight after the `oc wait`, the list can show the first set of pods
`Terminating` while the operator replaces them; on 2026-12-11 the new set was
Running within 20 seconds. Run the command again if you see `Terminating`.

> "The operator starts a Vector collector on every node. Each one reads the
> node's logs and the API server's audit log, and assumes the IAM role with
> its own ServiceAccount token."

The selector lists only this forwarder's collectors (`instance-*`, one per
untainted node: 10 pods for 13 nodes on 2026-12-11, the GPU nodes are
tainted). Without it, the list also shows the operator and, on the all-in-one
test build, the LokiStack and its `lokistack-*` collectors.

<!-- time: under 1 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

### 4. The logs in CloudWatch (tabs 1 and 3)

```bash
aws logs describe-log-groups --region "$AWS_REGION" \
  --log-group-name-prefix "${CLUSTER_NAME}." --query 'logGroups[].logGroupName' --output text
aws logs describe-log-streams --region "$AWS_REGION" \
  --log-group-name "${CLUSTER_NAME}.infrastructure" --order-by LastEventTime --descending \
  --max-items 3 --query 'logStreams[].logStreamName' --output text
```

The first command prints `<cluster>.audit` and `<cluster>.infrastructure` on
one line; the second prints up to three log stream names on one line (named
`<node>.<namespace>_<pod>_<container>`), then `None` on a line of its own (the
AWS CLI's empty pagination token, not an error).

Reload tab 3: the two log groups are there. Open
`<cluster>.infrastructure`, then a log stream, and show the log lines.

> "Those are the cluster's logs, in the same place as the rest of your AWS
> logging, with CloudWatch's retention, search and alarms. Nothing to run or
> scale on the cluster to keep them."

<!-- time: 1 s command (measured 2026-12-11; both log groups and streams were there 52 s after the forwarder was applied), about 60 s of talk and console (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| What about application logs? | This demo forwards infrastructure and audit logs only. Application logs need `application` in the pipeline's `inputRefs` and the `collect-application-logs` ClusterRole for the collector's ServiceAccount (as [demo-openshift-logging](../demo-openshift-logging)'s `collector.yaml` grants). |
| Where do the AWS credentials come from? | IAM Roles for Service Accounts: the collector's ServiceAccount token is exchanged with AWS STS for short-lived credentials for the role. Nothing long-lived is stored on the cluster. |
| Do I need a log store on the cluster? | No. No Elasticsearch Operator and no `ClusterLogging` resource: the `ClusterLogForwarder` is the only custom resource. |
| Can I keep logs on the cluster as well? | Yes: [demo-openshift-logging](../demo-openshift-logging) forwards to a LokiStack in the same namespace, with its own forwarder. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| `oc wait` times out on the forwarder | Show `oc get clusterlogforwarder instance -n openshift-logging -o yaml` and its status conditions; afterwards check the README's Verify |
| No log groups after a minute | The collectors may still be starting, or cannot assume the role. Show the collector logs: `oc logs -n openshift-logging -l app.kubernetes.io/component=collector --tail=20`, and move on to questions |
| A collector pod shows `OOMKilled` or `CrashLoopBackOff` | Carry on: the other nodes' logs still arrive. On 2026-12-11 the collector on the m5.metal virt node crash-looped (OOMKilled at its 2Gi memory limit, still failing after 10 minutes) while all others ran; check the README's Verify after the talk |
| Log groups exist but the console shows no streams yet | The README notes the byte count lags behind. Show the `describe-log-streams` output instead |

## After the talk

To reset for another run, remove the forwarder and the log groups (both from
the README's [Clean Up](README.md#clean-up)); the operator, ServiceAccount and
Secret stay:

```bash
oc delete -f logforwarder.yaml
aws logs delete-log-group --region "$AWS_REGION" --log-group-name "${CLUSTER_NAME}.infrastructure"
aws logs delete-log-group --region "$AWS_REGION" --log-group-name "${CLUSTER_NAME}.audit"
```

If this was the last run, run the whole README [Clean Up](README.md#clean-up).
