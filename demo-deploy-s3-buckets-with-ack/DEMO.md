# Stage Script: Deploy S3 Buckets with AWS Controllers for Kubernetes (ACK)

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes the README's step 1 (the ACK S3 controller, with its IAM role) is
done, and that the demo bucket does not exist yet.

Live part: about 2 minutes (commands about 6 s, measured 2026-12-11; the rest is talk, estimated).

## The day before

1. The cluster: [andys-demo-cluster-tf](../andys-demo-cluster-tf) with
   `deploy_ack_s3 = true`, which creates the controller's IAM role. The
   all-in-one `test_all_rosa.tfvars` preset sets it.
2. Run the README's step 1 (install the controller) and its check. The CSV
   reached Succeeded about 70 s after the Subscription was applied (measured
   2026-12-11).
3. Rehearse the script below once (README steps 2 and 3), then reset it as in
   [After the talk](#after-the-talk), so the bucket does not exist when you go
   on.

## 15 minutes before you go on

Export your AWS credentials in the terminal (the account that holds the
cluster), then set the cluster name from `demo-deploy-s3-buckets-with-ack/`.
The bucket is named from it, as in the README:

```bash
CLUSTER_NAME=<your-cluster-name>
```

Run these and check each result:

```bash
# You are logged in as a cluster admin.
oc whoami

# The controller is installed: the CSV is Succeeded, the pod Running with no restarts.
# On 2026-12-11 the alpha channel installed ack-s3-controller.v1.16.0.
oc get csv -n ack-system | grep ack-s3-controller
oc get pods -n ack-system

# The controller gets its IAM role from the Subscription, not from keys:
# prints AWS_ROLE_ARN and AWS_WEB_IDENTITY_TOKEN_FILE.
oc get subscription ack-s3-controller -n ack-system -o jsonpath='{.spec.config.env}' | jq .

# The demo bucket does not exist yet, in the cluster or in AWS. Both fail:
# Error from server (NotFound): namespaces "ack-demo" not found
# An error occurred (404) when calling the HeadBucket operation: Not Found
oc get bucket hello-bucket -n ack-demo
aws s3api head-bucket --bucket "${CLUSTER_NAME}-ack-demo"
```

All of the above takes about 3 s to run (measured 2026-12-11).

If the bucket still exists, run the reset in [After the talk](#after-the-talk)
now.

Also check:

* You are logged in to the OpenShift console and the AWS console in the
  browser, and neither session will expire during the talk.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | AWS console, **S3 > Buckets**, searched for `<cluster-name>-ack-demo` | No bucket |
| 2 | Terminal in `demo-deploy-s3-buckets-with-ack`, with `CLUSTER_NAME` set | |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. The controller (tab 2)

```bash
oc get pods -n ack-system
oc get subscription ack-s3-controller -n ack-system -o jsonpath='{.spec.config.env}' | jq .
```

> "This is the AWS Controllers for Kubernetes S3 controller, installed from
> OperatorHub on ROSA. It has no AWS keys: it assumes an IAM role with its
> ServiceAccount token, the same way ROSA's own operators reach AWS."

<!-- time: 1 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

### 2. A bucket is just YAML (tab 2)

```bash
cat bucket.yaml
```

> "A team that needs an S3 bucket writes this, in its own namespace, next to
> its application. A kind called Bucket and a name. No AWS console, no
> ticket."

<!-- time: 0 s command (measured 2026-12-11), about 20 s of talk (estimated) -->

### 3. Apply it (tab 2)

```bash
sed "s/BUCKET_NAME_REPLACE_ME/${CLUSTER_NAME}-ack-demo/" bucket.yaml | oc apply -f -
oc wait bucket/hello-bucket -n ack-demo --for=condition=ACK.ResourceSynced --timeout=3m
oc get buckets -n ack-demo
```

It prints `namespace/ack-demo created`, `bucket.s3.services.k8s.aws/hello-bucket
created`, then `condition met` about 3 s later, and the bucket list (`NAME`
`hello-bucket`, `AGE` a few seconds; there is no status column).

> "Bucket names are global across every AWS account, so we name it after the
> cluster. `oc apply`, and the controller creates it in AWS."

<!-- time: 4 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

### 4. The reveal (tabs 2 and 1)

```bash
aws s3api head-bucket --bucket "${CLUSTER_NAME}-ack-demo"
aws s3api get-bucket-tagging --bucket "${CLUSTER_NAME}-ack-demo" --output text
```

`head-bucket` prints the bucket's `BucketArn`
(`arn:aws:s3:::<cluster-name>-ack-demo`) and `BucketRegion`. The tags show the
ACK controller version and the namespace that asked for the bucket:

```
TAGSET	services.k8s.aws/controller-version	s3-1.16.0
TAGSET	services.k8s.aws/namespace	ack-demo
```
 Refresh tab 1: the bucket is there.

> "A real S3 bucket, created and managed from OpenShift, and tagged with the
> namespace that asked for it. ROSA is a control plane for AWS services, not
> only for containers."

<!-- time: 1 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| Is ACK supported by Red Hat? | No: it is a community operator, from the `community-operators` catalog. |
| What can the controller do in AWS? | Its IAM role has `AmazonS3FullAccess`, and only the `ack-s3-controller` ServiceAccount in `ack-system` can assume it. |
| What happens if I delete the Bucket resource? | ACK deletes the bucket in AWS. It must be empty. |
| Can teams do this in their own namespaces? | Yes: the controller watches all namespaces, and the bucket is tagged with the namespace that asked for it. |
| Other AWS services? | Yes: the cluster's `community-operators` catalog lists about 70 ACK controllers (`oc get packagemanifests -n openshift-marketplace \| grep ^ack-`), among them RDS, DynamoDB, SQS, SNS, Lambda, ECR, IAM, KMS and Secrets Manager. This demo only covers S3. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| `oc wait` times out | Show `oc get bucket hello-bucket -n ack-demo -o yaml` and its status conditions, and explain; investigate afterwards |
| The controller pod is not Running | Check the README's step 1 afterwards: the ConfigMap must exist before the controller starts |

## After the talk

Reset for another run by deleting the bucket (it is empty, so ACK deletes it
in AWS) and the namespace (README [Clean Up](README.md#clean-up), first two
commands):

```bash
oc delete bucket hello-bucket -n ack-demo
oc delete namespace ack-demo
```

If this was the last run, run the rest of the README's Clean Up to remove the
controller, then set `deploy_ack_s3 = false` and re-apply Terraform. On the
all-in-one test cluster with AutoNode enabled, keep that apply targeted (see
[demo-autonode-on-rosa](../demo-autonode-on-rosa/README.md) step 2).
