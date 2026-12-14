# Stage Script: OpenShift Logging with LokiStack on ROSA

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step, the verify and clean up are in the [README](README.md).
Everything here assumes the README's Prerequisites and "Ahead of time" are
done, and that the LokiStack (the README's "During the demo" steps 2 and 3)
was created before you go on: it takes one to three minutes to become Ready,
too long to wait for on stage.

Live part: about 4.5 minutes (timed 2026-12-11: the commands take about 50
seconds in total, the rest is talk and the console). Two steps restart the
collectors: 24 s and 13 s on a 12-node cluster. If a run goes over 5 minutes,
apply `collector.yaml` and `cluster-log-store.yaml` before
you go on as well, and start the live part at step 2 with the infrastructure
logs already in the console.

The point of the demo: logging on ROSA is yours to shape. You choose what is
collected and where it goes, and the logs are kept in your own S3 bucket, with
no AWS keys on the cluster.

## The day before

1. Build the cluster with [andys-demo-cluster-tf](../andys-demo-cluster-tf)
   and `deploy_lokistack_machine_pool = true` (two m5.4xlarge nodes, the S3
   bucket and the IAM role; the all-in-one test build, `test_all_rosa.tfvars`,
   sets it).
2. Install the Logging and Loki operators with
   [logging-operator-lokistack](../logging-operator-lokistack), including its
   verify.
3. Install the Cluster Observability Operator for the console's Logs view, if
   it is not there yet:
   `oc apply -f ../openshift-ai-maas/operators/cluster-observability-operator.yaml`.
4. Run the README's [Ahead of time](README.md#ahead-of-time) step: the
   `logging-loki-aws` Secret from the Terraform outputs.
5. Create the LokiStack and wait for it (the README's steps 2 and 3):

   ```bash
   oc apply -f lokistack-install.yaml
   oc wait lokistack/logging-loki -n openshift-logging --for=condition=Ready --timeout=10m
   ```

6. Rehearse the live part below once, check that both log types appear in
   **Observe > Logs**, then reset as in [After the talk](#after-the-talk). The
   rehearsal also pulls the collector and application images, so they are not
   pulled on stage.

TODO(executor, console): the README's test (README.md line 12) and the
2026-12-11 run checked the logs through the LokiStack gateway only (7
infrastructure streams, 1 application stream); nobody has looked at
**Observe > Logs** in the console. On 2026-12-11 the `logging` UIPlugin was
Available and `logging-view-plugin` was enabled in the console. Check on the
rehearsal that both the infrastructure and the application logs show there for
the user you present as.

## 15 minutes before you go on

```bash
export KUBECONFIG=~/.kube/<cluster>
cd demo-openshift-logging
```

Run these and check each result:

```bash
# You are logged in: prints cluster-admin.
oc whoami

# The operators are installed: each line ends in Succeeded.
oc get csv -n openshift-logging | grep cluster-logging
oc get csv -n openshift-operators-redhat | grep loki-operator
oc get csv -n openshift-cluster-observability-operator | grep cluster-observability-operator

# The LokiStack is up: prints "condition met", and every pod is Running.
oc wait lokistack/logging-loki -n openshift-logging --for=condition=Ready --timeout=1m
oc get pods -n openshift-logging -l app.kubernetes.io/instance=logging-loki

# Nothing from the last run is left: each prints "NotFound".
oc get clusterlogforwarder lokistack -n openshift-logging
oc get serviceaccount logging-collector -n openshift-logging
oc get namespace logging-demo
```

If any of the last three exist, run the reset in
[After the talk](#after-the-talk) now.

Also check:

* You are logged in to the OpenShift console (`oc whoami --show-console`
  prints its URL), and the session will not expire during the talk.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | Terminal in `demo-openshift-logging` | |
| 2 | OpenShift console, **Workloads > Pods**, project `openshift-logging` | The LokiStack pods, Running |
| 3 | OpenShift console, any page (for **Observe > Logs** once it appears) | No **Logs** under **Observe** yet |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. The log store is ready (tabs 2 and 1)

Talk about logging, and the choice of what to collect, where to forward it and
where to keep it.

```bash
oc get lokistack logging-loki -n openshift-logging
oc get pods -n openshift-logging -l app.kubernetes.io/instance=logging-loki
```

> "This is a LokiStack, the log store that comes with OpenShift Logging. Its
> data does not live on the cluster: it is in an S3 bucket in our own AWS
> account. Loki reaches it by assuming an IAM role with its ServiceAccount
> token, so there are no AWS keys on the cluster."

<!-- time: 1 s command (measured 2026-12-11), about 45 s of talk (estimated) -->

### 2. Collect infrastructure logs (tab 1)

Create the collector's ServiceAccount, then forward infrastructure logs and
add the console's Logs view:

```bash
oc apply -f collector.yaml
oc apply -f cluster-log-store.yaml
oc wait clusterlogforwarder/lokistack -n openshift-logging --for=condition=Ready --timeout=3m
```

> "One ClusterLogForwarder says what to collect and where to send it. Here:
> the infrastructure logs, into the LokiStack. The second resource adds a
> Logs page to the console."

<!-- time: 7 s command, of which 6 s is the forwarder wait (measured 2026-12-11), about 30 s of talk (estimated) -->

### 3. The collectors and the infrastructure logs (tabs 1 and 3)

```bash
oc rollout status ds/lokistack -n openshift-logging --timeout=5m
oc get pods -n openshift-logging -l app.kubernetes.io/instance=lokistack
```

> "A Vector collector on every node."

There are fewer collector pods than nodes when a node has a taint the
collector does not tolerate (on the 2026-12-11 test cluster, 9 pods for 12
nodes: the three GPU nodes are tainted).

Open **Observe > Logs** in tab 3 (refresh the page once if the menu item has
not appeared yet) and show the **infrastructure** logs.

<!-- time: 24 s command, the collector rollout on the first run including image pulls (measured 2026-12-11), about 60 s of talk and console (estimated) -->

### 4. Add an application's logs (tab 1)

Start a small application that logs a line every five seconds, then add
application logs from its namespace, `logging-demo`:

```bash
oc apply -f app.yaml
oc apply -f cluster-log-forwarder.yaml
```

> "Customising is a change to the same resource: one more input, application
> logs from the `logging-demo` namespace only, and one more pipeline. Not
> every namespace, just the one we choose."

<!-- time: 3 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

### 5. The collectors pick it up (tab 1)

```bash
oc get pods -n openshift-logging -l app.kubernetes.io/instance=lokistack
oc rollout status ds/lokistack -n openshift-logging --timeout=5m
```

> "The collectors restart with the new pipeline."

On a busy node a collector can show `OOMKilled` or `Error` and restart a few
times while it catches up on the node's existing logs, then stay Running. On
2026-12-11 the collector on the m5.metal virt node did this 4 times in its
first minute (memory limit 2Gi), while the rollout still reported success.

<!-- time: 13 s command (measured 2026-12-11), about 20 s of talk (estimated) -->

### 6. The application logs (tab 3)

Go back to **Observe > Logs**, switch to **application** logs, and show the
`logging-demo` lines (`order N processed for customer-M`) arriving within a
minute.

> "The application's logs, next to the infrastructure logs, in the console,
> kept in our own S3 bucket."

<!-- time: console only, about 60 s (estimated); the gateway showed the logging-demo stream within 3.5 minutes of step 4, not checked sooner -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Why not just collect every namespace? | You can. The demo picks one to show the control you have. Note the collector tags logs from any `openshift-*`, `kube-*` or `default` namespace as infrastructure, even through an application input. |
| Where are the logs kept, and for how long? | In the S3 bucket Terraform created for Loki. They stay there after the demo is removed, until Terraform removes the bucket. |
| Can I send the logs somewhere else as well? | Yes, a forwarder can have more outputs. [demo-forward-logs-to-aws-cloudwatch](../demo-forward-logs-to-aws-cloudwatch) sends logs to CloudWatch with its own forwarder in the same namespace. |
| How big is this LokiStack? | `1x.demo`, the smallest size, on the two m5.4xlarge nodes Terraform adds. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| **Observe > Logs** does not appear | Refresh the page once. If it is still missing, show the logs through the README's [Verify](README.md#verify) commands instead |
| The forwarder `oc wait` times out | Show `oc get clusterlogforwarder lokistack -n openshift-logging -o yaml` and its status conditions; afterwards check against the README |
| No application logs after a minute | Check the app runs: `oc get pods -n logging-demo`. Then run the README's [Verify](README.md#verify): the application count should be above zero |
| A collector pod shows `OOMKilled` or `CrashLoopBackOff` | Expected for a minute on a busy node while it reads the backlog: carry on. It settled after 4 restarts on 2026-12-11 |
| The LokiStack is not Ready | Do not wait for it on stage. Talk through what the forwarder would do, take questions, and check the LokiStack after the talk |

## After the talk

To reset for another run, remove what the live part created and keep the
LokiStack and its Secret (the first three commands of the README's
[Clean Up](README.md#clean-up)):

```bash
oc delete -f app.yaml
oc delete -f cluster-log-store.yaml
oc delete -f collector.yaml
```

If this was the last run, run the whole README [Clean Up](README.md#clean-up).
