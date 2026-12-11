# Stage Script: ROSA AutoNode (Karpenter-based Scaling)

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes the README's steps 1 to 4 are done (IAM role, AutoNode enabled,
NodeClass and NodePool Ready) and that no AutoNode node is running yet.

Live part: about 3 minutes for steps 1 to 3, plus about 30 seconds for step 4
when you come back to it. This is an estimate: measure it on the real run.

AutoNode creates a NodeClaim for the pending pod straight away, but the node
joins and the pod runs about five minutes later (README step 6). That is
longer than the live part, so the script starts the workload early, moves on,
and comes back for the result.

The gap between step 2 and the node being Ready was 326 seconds (about 5.5
minutes) on 2026-12-11: plan other content (slides, questions, or the next
demo) for that time and come back for step 4. TODO(Andy): which content fills
the gap.

## The day before

1. The cluster: [andys-demo-cluster-tf](../andys-demo-cluster-tf) with the
   all-in-one `test_all_rosa.tfvars` preset, then a second apply with
   `-var deploy_autonode=true` (the preset leaves it `false`: the discovery
   tags need the VPC to exist first). This is the README's step 1.
2. Run the README's steps 2 to 4, including each `oc wait`.
3. **After step 2, keep every Terraform apply on this cluster targeted**
   (`-target=...`). An untargeted plan turns AutoNode off again (README
   step 2). This matters on the all-in-one cluster, where other demos may
   need applies later.
4. Rehearse steps 2 to 4 of the script below once, then delete the project
   (`oc delete project autonode-demo`) and make sure the AutoNode node goes
   away before the talk (see the first check below).

`nodepool.yaml` stops AutoNode removing nodes on weekdays from 09:00 to 17:00
UTC, even empty ones (README step 7). A node left over from a rehearsal during
that window stays, and on stage the pod would land on it straight away with
no new node. Rehearse outside the window, or allow time for the node to go.

TODO(executor): the README gives no way to remove a leftover AutoNode node
during the budget window other than editing the budget. Decide and document
the reset for a rehearsal run during working hours.

## 15 minutes before you go on

Run these from `demo-autonode-on-rosa/` and check each result:

```bash
# You are logged in as a cluster admin.
oc whoami

# The AutoNode APIs are there: lists the karpenter resources.
oc api-resources | grep -i karpenter

# The NodeClass and NodePool are Ready: both commands print a "condition met" line.
oc wait openshiftec2nodeclass example-nodeclass --for=condition=Ready --timeout=1m
oc wait nodepools.karpenter.sh ondemand-and-spot --for=condition=Ready --timeout=1m

# No AutoNode node and no NodeClaim yet: both print "No resources found".
oc get nodes -l autonode=true
oc get nodeclaims

# The demo project does not exist yet: expect "NotFound".
oc get project autonode-demo
```

If an AutoNode node is still there, see "The day before" above: on a weekday
between 09:00 and 17:00 UTC it will not go away by itself.

Also check:

* You are logged in to the OpenShift console in the browser, and the session
  will not expire during the talk.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | OpenShift console, **Compute > Nodes** | The cluster's current nodes, none labelled `autonode=true` |
| 2 | Terminal in `demo-autonode-on-rosa` | |

TODO(executor): check whether the console shows NodePools and NodeClaims on
this cluster; if it does, add a tab for them.

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. The cluster today (tabs 1 and 2)

Show tab 1: the nodes the cluster has now, from its machine pools.

> "This is ROSA with hosted control planes. These nodes come from fixed
> machine pools: you choose an instance type and a count up front, and you
> pay for them whether or not anything runs on them."

In the terminal, show what AutoNode is allowed to launch:

```bash
oc get nodepools.karpenter.sh ondemand-and-spot -o jsonpath='{.spec.template.spec.requirements}' | jq .
```

> "With AutoNode, which is Karpenter on ROSA, I don't pick a node. I describe
> the rules: here, m5, c5 or t3 xlarge, on-demand or Spot. AutoNode picks what
> fits the pods that are waiting."

<!-- time: about 30 s of talk (estimated) -->

### 2. Ask for capacity that does not exist (tab 2)

```bash
oc new-project autonode-demo
oc apply -f stress-test.yaml -n autonode-demo
oc get pods -n autonode-demo
```

The pod is `Pending`.

> "This workload only runs on nodes AutoNode creates, and there are none. In
> a normal cluster this pod waits until somebody adds a machine pool."

<!-- time: under 1 s to apply (2026-12-11), about 30 s of talk (estimated) -->

### 3. AutoNode reacts (tab 2)

```bash
oc get nodeclaims
```

One NodeClaim is there already.

`oc get nodeclaims` prints NAME, TYPE (the instance type), CAPACITY (`spot` or
`on-demand`), ZONE, NODE, READY and AGE. On 2026-12-11 (as on 2026-11-05)
AutoNode chose a Spot `t3.xlarge` in eu-west-2a.

> "Within seconds AutoNode has decided what to launch for that one pod, and
> it is asking AWS for it. In about five minutes it joins the cluster. Let's
> come back to it."

Move on with the talk.

<!-- time: the NodeClaim appears within seconds (2026-12-11), about 45 s of talk (estimated) -->

### 4. The node joined (tabs 2 and 1, about five minutes after step 2)

```bash
oc get nodes -l autonode=true
oc get pods -n autonode-demo -o wide
```

The node is `Ready`, and the pod is `Running` on it. Show it in tab 1 too.

> "A right-sized node, launched for the work that needed it, without a
> machine pool, a ticket or a person in the loop. When the work goes away,
> AutoNode removes nodes that are empty or underused."

<!-- time: the node was Ready 326 s after step 2 (measured 2026-12-11), about 30 s to show it (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Does it scale down? | Yes: the NodePool consolidates nodes that are empty or underused, one minute after the last pod change. This demo's NodePool blocks scale-down on weekdays 09:00 to 17:00 UTC, so you will not see it during a working-day talk (README step 7). |
| Can it use Spot? | Yes: this NodePool allows on-demand and Spot, and AutoNode picks. |
| Can I use small instances? | No: AutoNode's admission policy refuses `.nano`, `.micro`, `.small`, `.medium` and `.large` sizes, so `.xlarge` is the smallest. |
| How do I track the cost of these nodes? | They carry Karpenter's own tags, not the default AWS tags your machine pools have. Add a `tags:` map under `spec` in the NodeClass. |
| Does it need AWS keys on the cluster? | No: AutoNode assumes an IAM role, trusted for the hosted control plane's `kube-system:karpenter` ServiceAccount, created by Terraform. |
| Where does it launch nodes? | In the subnets and security group tagged `karpenter.sh/discovery=<cluster-id>`, which the NodeClass selects. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| The pod is `Running` straight away in step 2 | An AutoNode node from a rehearsal is still there. Show it as the result (`oc get nodes -l autonode=true`) and explain what happened when it was created |
| No NodeClaim in step 3 | Check `oc describe nodepools.karpenter.sh ondemand-and-spot` afterwards (README Logs and Debugging). On stage, explain what should happen |
| The node has not joined when you come back | Run `oc get nodeclaims` to show it is still launching, and come back once more |

## After the talk

Run the README's [Clean Up](README.md#7-clean-up) workload removal
(`oc delete project autonode-demo`). During the weekday budget window the node
stays until the window ends. To remove AutoNode itself, follow the rest of the
README's Clean Up.
