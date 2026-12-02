# BGP Cloud Connector

This folder installs the BGP Cloud Connector operator on a managed OpenShift
cluster from the command line: it creates the `openshift-bgp-cloud-connector`
namespace, OperatorGroup and Subscription from the `redhat-operators` catalog.
The operator peers the cluster with the cloud's managed BGP service (VPC Route
Server on AWS, Azure Route Server on Azure) and advertises Cluster User-Defined
Network (CUDN) prefixes, so pods and virtual machines get IP addresses the rest
of the cloud network can reach directly, with no NAT, NodePort or load balancer.
It is here as the shared base for the repo's BGP demos, so the AWS and Azure
versions install the operator the same way.

Tested: 2026-12-02, ARO 4.22.24, BGP Cloud Connector 1.1.1 (install and remove, as part of demo-bgp-on-aro); ROSA HCP 4.22.12 through the demo-bgp-on-rosa overlay (install).

## Used by

| Demo | Platform | What it adds on top |
|:---|:---|:---|
| [demo-bgp-on-rosa](../demo-bgp-on-rosa) | ROSA HCP | A kustomize overlay that sets `ROLEARN` on the Subscription for AWS token-based authentication |
| [demo-bgp-on-aro](../demo-bgp-on-aro) | ARO (standard architecture, 4.22+) | Nothing: the Cloud Credential Operator copies the cluster service principal secret into the namespace |

On ROSA, apply this folder through the demo's overlay (see its README), not on
its own: the Subscription must carry `ROLEARN` from the first apply.

## Install

On ARO (from this folder):

```bash
oc apply -k .

until oc get csv -n openshift-bgp-cloud-connector 2>/dev/null | grep bgp-cloud-connector | grep -q Succeeded; do sleep 10; done
oc get pods -n openshift-bgp-cloud-connector
```

The operator's cloud credentials are not there yet. On ARO it asks the Cloud
Credential Operator for them once the demo creates its
`BGPCloudConfiguration`, and the secret
`bgp-cloud-connector-azure-credentials` appears then; the demo's README checks
it.

## Remove

Remove the demo's `BGPRouting` and `BGPCloudConfiguration` resources first (see
the demo's Clean Up), then:

```bash
oc delete subscription bgp-cloud-connector -n openshift-bgp-cloud-connector
oc delete csv -n openshift-bgp-cloud-connector \
  "$(oc get csv -n openshift-bgp-cloud-connector -o name | grep bgp-cloud-connector | cut -d/ -f2)"
oc delete namespace openshift-bgp-cloud-connector
```
