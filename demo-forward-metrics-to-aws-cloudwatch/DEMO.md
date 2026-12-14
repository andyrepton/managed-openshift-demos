# Stage Script: Forward Metrics to AWS CloudWatch

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes the README's steps 1 to 3 (agent, verify, dashboard) are done.

Live part: about 2.5 minutes (timed 2026-12-11: the step 1 commands take
about 1 second, the rest is talk and the AWS console, estimated). Nothing is
deployed on stage: the dashboard needs up to 15 minutes to fill the first time,
so the agent and the dashboard are running well before you go on, and the live
part shows how the metrics get there and where they land.

The point of the demo: OpenShift API server metrics from a managed cluster
appear in CloudWatch next to the customer's other AWS resources, and the agent
that sends them holds no AWS keys.

## The day before

1. Build the cluster with [andys-demo-cluster-tf](../andys-demo-cluster-tf)
   and `deploy_cloudwatch_metrics = true` (the all-in-one test build,
   `test_all_rosa.tfvars`, sets it). This creates the agent's IAM role, output
   as `cloudwatch_metrics_iam_role_arn`.
2. Run the README's steps 1 to 3, including the verify.
3. Open **CloudWatch > Dashboards > OpenShift-API-Server-&lt;cluster&gt;** and
   check that the graphs have data. Leave the agent running: the longer it
   runs, the more history the graphs show on stage.

The dashboard's "etcd Object Count per Resource Type" widget stays empty: it
queries `etcd_object_counts`, which this API server no longer exposes (it was
replaced by `apiserver_storage_objects`). On 2026-12-11 the log events held
`apiserver_storage_objects` but no `etcd_object_counts`, and `list-metrics`
showed no etcd metric. Do not point at that widget on stage.

TODO(executor, console): check on the rehearsal that the other three widgets
(request count, request success ratio, work queue) show data. On 2026-12-11
their metrics were in CloudWatch about 6 minutes after the agent started.

## 15 minutes before you go on

Set the variables from the repository root. The role ARN comes from
`andys-demo-cluster-tf/` (the folder that holds the Terraform state). On the
all-in-one test build, the cluster name and region are `rosa_cluster_name`
and `aws_region` in its tfvars:

```bash
export KUBECONFIG=~/.kube/<cluster>
cd demo-forward-metrics-to-aws-cloudwatch
CLUSTER_NAME=<your-cluster-name>
AWS_REGION=<your-region>
ROLE_ARN=$(cd ../andys-demo-cluster-tf && terraform output -raw cloudwatch_metrics_iam_role_arn)
```

Run these and check each result:

```bash
# You are logged in: prints cluster-admin.
oc whoami

# The agent runs: one pod, Running, 0 restarts.
oc get pods -n amazon-cloudwatch

# The agent is writing: prints kubernetes-apiservers.
aws logs describe-log-streams --region "$AWS_REGION" \
  --log-group-name "/aws/containerinsights/${CLUSTER_NAME}/prometheus" \
  --query 'logStreams[].logStreamName' --output text

# CloudWatch has turned the events into metrics: lists workqueue_depth,
# workqueue_adds_total and workqueue_retries_total, and apiserver_request_total
# three times (once per dimension set). Empty for the first 5 to 6 minutes
# after the agent starts.
aws cloudwatch list-metrics --region "$AWS_REGION" --namespace ContainerInsights/Prometheus \
  --dimensions Name=ClusterName,Value="$CLUSTER_NAME" --query 'Metrics[].MetricName' --output text

# The dashboard exists: prints OpenShift-API-Server-<cluster>.
aws cloudwatch list-dashboards --region "$AWS_REGION" \
  --dashboard-name-prefix "OpenShift-API-Server-${CLUSTER_NAME}" \
  --query 'DashboardEntries[].DashboardName' --output text
```

If the pod is not `Running`, or the log stream is missing, see the README's
step 2 now, not on stage. The agent logs a `failed to read certificate` error
for an EKS add-on certificate: the README says it does not affect this demo.

Also check:

* You are logged in to the AWS console in the browser, in the cluster's
  region, and the session will not expire during the talk.
* The dashboard's graphs show data for the last hour (all but the etcd widget,
  see [The day before](#the-day-before)).

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows |
|:---|:---|:---|
| 1 | Terminal in `demo-forward-metrics-to-aws-cloudwatch`, with the variables set | |
| 2 | AWS console, **CloudWatch > Log groups > /aws/containerinsights/&lt;cluster&gt;/prometheus** | The `kubernetes-apiservers` log stream |
| 3 | AWS console, **CloudWatch > Dashboards > OpenShift-API-Server-&lt;cluster&gt;** | The API server graphs |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. An agent with no keys (tab 1)

```bash
oc get pods -n amazon-cloudwatch
oc get serviceaccount cwagent-prometheus -n amazon-cloudwatch \
  -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}{"\n"}'
aws iam list-attached-role-policies --role-name "${ROLE_ARN##*/}" \
  --query 'AttachedPolicies[].PolicyName' --output text
```

The last command prints `CloudWatchAgentServerPolicy`.

> "This is the Amazon CloudWatch agent, Amazon's own image, running as one
> pod on ROSA. It scrapes the Kubernetes API server's Prometheus metrics. The
> only AWS setting it has is this annotation: the IAM role it may assume with
> its ServiceAccount token. No access keys anywhere on the cluster, and the
> role has AWS's managed CloudWatchAgentServerPolicy."

<!-- time: 1 s command (measured 2026-12-11), about 45 s of talk (estimated) -->

### 2. The raw metrics in CloudWatch (tab 2)

Open the `kubernetes-apiservers` log stream and expand one event.

> "Every minute the agent sends what it scraped as embedded metric format
> events. On ROSA with hosted control planes this is the hosted API server,
> and its metrics land in your own CloudWatch."

<!-- time: console only, about 45 s (estimated) -->

### 3. The dashboard (tab 3)

Show the graphs: API server request count, request success ratio and the API
service registration controller work queue. Skip the empty "etcd Object Count
per Resource Type" widget.

> "CloudWatch turns those events into metrics, so you get the API server's
> health on a dashboard next to the rest of your AWS estate, with the same
> alarms and retention you already use."

<!-- time: console only, about 60 s (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Which metrics are sent? | The `kubernetes-apiservers` scrape job, filtered by the metric declarations in `cloud-watch.yaml`: `apiserver_request_total` and the API service registration controller's `workqueue_*` metrics. The etcd object count declaration selects `etcd_object_counts`, which current API servers no longer expose. Adding more is a change to that ConfigMap. |
| Does this replace OpenShift monitoring? | No. The cluster's own monitoring keeps running; this copies a selection of metrics to CloudWatch. |
| Where do the AWS credentials come from? | IAM Roles for Service Accounts: ROSA's pod identity webhook gives the agent a token, which AWS STS exchanges for short-lived credentials for the role. The role trusts only the `cwagent-prometheus` ServiceAccount in `amazon-cloudwatch`. |
| Can I start my own dashboard? | `basic-dash.json` in this folder is an empty dashboard to start from. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| The agent pod is not `Running` | Show the dashboard (tab 3) first: it holds the history already sent. Afterwards check the README's step 2 |
| A graph is empty | Check the time range is the last hour or more. If still empty, move on to another graph |
| The AWS console session expired | Use the `aws logs describe-log-streams` and `aws cloudwatch list-metrics` commands from the checks instead |

## After the talk

Nothing to reset: leave the agent running for the next run. If this was the
last run, run the README's [Clean Up](README.md#clean-up), then set
`deploy_cloudwatch_metrics = false` and re-apply Terraform to remove the IAM
role.
