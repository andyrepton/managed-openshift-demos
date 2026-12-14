# OpenShift Virtualization on OpenShift Dedicated (GCP)

This demo runs OpenShift Virtualization on Red Hat OpenShift Dedicated (OSD) on
Google Cloud. A bare-metal machine pool, added by Terraform through OpenShift
Cluster Manager, gives the cluster a node with `/dev/kvm`. A Hyperdisk storage
class holds the VM disks, because GCP bare-metal machines only attach
Hyperdisk volumes, and OpenShift Virtualization is pinned to the metal node.
Virtual machines are then created as in
[demo-deploying-a-vm-with-openshift-virt](../demo-deploying-a-vm-with-openshift-virt).
It is here to show that a managed OpenShift cluster on Google Cloud can run
virtual machines next to containers on dedicated bare-metal capacity. The
operator comes from `openshift-virt`.

Tested: 2026-12-14, OSD on GCP 4.22.13 (europe-west4-c), OpenShift Virtualization 4.22.18, one `c3-highcpu-192-metal` node: steps 1 to 5, with step 5 as the command-line path of demo-deploying-a-vm-with-openshift-virt (Fedora VM Ready with its guest agent connected, snapshot Succeeded). During the test the pool was first `c3-standard-192-metal` (out of stock), then replaced twice, which is how the replacement notes in step 1 were found. Clean Up was not run.

## What is in this folder

* `storageclass.yaml`: the `hyperdisk-balanced` StorageClass (GCP PD CSI
  driver, Hyperdisk Balanced), marked as the default class for virtual
  machines only. Other workloads keep the cluster default, `standard-csi`.
* `storageprofile.yaml`: the matching CDI StorageProfile (block and
  filesystem, ReadWriteOnce, 4 GiB minimum).
* `hyperconverged.yaml`: OpenShift Virtualization with its components on the
  `node_type=metal` node, and the golden boot images imported onto Hyperdisk.

## Prerequisites

* `oc` CLI with cluster-admin access, Terraform, and `gcloud` with a valid
  login for the capacity check.
* A Google Cloud project set up for OSD, as described in
  [andys-demo-cluster-tf](../andys-demo-cluster-tf).

## How to Run the Demo

### 1. Build the cluster with a bare-metal pool

GCP offers C3 bare metal only in some zones, and a single-zone OSD cluster can
only add pools in its own zone, so pin the cluster to a zone that offers the
metal type. List the zones:

```bash
gcloud compute machine-types list --project <your-gcp-project-id> \
  --filter="name=c3-highcpu-192-metal AND zone ~ ^europe-west4-" --format='value(zone)'
```

In `europe-west4` only `europe-west4-c` offers C3 metal. A zone that offers a
type can still be out of stock: on 2026-12-14 `c3-standard-192-metal` was, and
`c3-highcpu-192-metal` started in about 8 minutes, so the commands below use
it.

From [andys-demo-cluster-tf](../andys-demo-cluster-tf), with its two-phase OSD
apply (see "OSD on GCP: two-phase apply" in its README):

```bash
cd ../andys-demo-cluster-tf
terraform apply -var-file=basic_osd.tfvars -target='module.osd[0].osdgoogle_wif_config.wif'
terraform plan -var-file=basic_osd.tfvars -target='module.osd[0]' \
  -var osd_deploy_virt_machine_pool=true \
  -var osd_virt_machine_type=c3-highcpu-192-metal \
  -var 'osd_availability_zones=["europe-west4-c"]' -out=tfplan
terraform apply tfplan
```

Pass the same `-var` values to every later plan of this cluster. The cluster
takes about 50 minutes; the metal node joins about 10 minutes after that,
when GCP has capacity. Log in, then check the node:

```bash
oc get nodes -l node_type=metal
```

If the node does not appear, check the machine for a stockout
(`ZONE_RESOURCE_POOL_EXHAUSTED`):

```bash
oc get machines -n openshift-machine-api | grep virt
gcloud compute operations list --project <your-gcp-project-id> \
  --filter="targetLink ~ virt AND operationType=insert" --limit=3 \
  --format='value(zone.basename(),error.errors[0].code)'
```

To change the metal type, replace the pool: OpenShift Cluster Manager does not
change a pool's instance type in place, and the Terraform provider sends the
instance type with every pool update, so any change to the pool needs a
replacement (`Attribute 'instance_type' is not allowed`). Add
`-replace='module.osd[0].osdgoogle_machine_pool.virt[0]'` to the plan. If the
apply then fails with `A machine pool with name 'virt' is being deleted`, wait
a minute and run the plan and apply again without `-replace`.

Stop the VMs before replacing the pool (`oc patch vm <name> -n <namespace>
--type merge -p '{"spec":{"runStrategy":"Halted"}}'`). Until the new node
joins, OpenShift Virtualization's own components have no node to run on
(step 4 pins them to the metal node), so creating or starting a VM fails with
`no endpoints available for service "kubemacpool-service"`. Set
`runStrategy: Always` again once the new node is Ready.

The pool has a soft taint, `metal=true:PreferNoSchedule`. A hard
`NoSchedule` taint would keep the VMs off the only node that can run them,
because OpenShift Virtualization does not add tolerations to VM pods. With no
taint at all, the scheduler favours the mostly empty metal node for ordinary
pods too, and those whose volumes are on `standard-csi` then fail to start
(`FailedAttachVolume`), because C3 metal only attaches Hyperdisk; a Dev Spaces
workspace did exactly that on 2026-12-14. The soft taint keeps ordinary pods on
the other workers whenever they fit, and VMs, which need `/dev/kvm`, still
land on the metal node.

### 2. Install OpenShift Virtualization

Follow [../openshift-virt](../openshift-virt), steps 1 to 3. On OSD the metal
node is the only one with `1k` in the `KVM` column.

### 3. Add the Hyperdisk storage class

Run these from this folder:

```bash
oc apply -f storageclass.yaml
oc apply -f storageprofile.yaml
oc get storageprofile hyperdisk-balanced -o jsonpath='{.status.storageClass}{"\n"}'
```

The last command prints `hyperdisk-balanced`. CDI keeps one StorageProfile per
StorageClass, with the same name, so the class has to exist first.

### 4. Pin OpenShift Virtualization to the metal node

```bash
oc apply -f hyperconverged.yaml
oc wait hyperconverged/kubevirt-hyperconverged -n openshift-cnv --for=condition=Available --timeout=20m
oc get datavolume -n openshift-virtualization-os-images
```

This replaces the default HyperConverged from `openshift-virt`. The golden
boot images (Fedora, CentOS Stream, RHEL) import onto `hyperdisk-balanced` in
a few minutes: wait until the `fedora-...` DataVolume shows `Succeeded`. Their
import pods run on the metal node, because it is the only node that can attach
Hyperdisk; the other workers are N1 machines.

### 5. Create a virtual machine

Follow [demo-deploying-a-vm-with-openshift-virt](../demo-deploying-a-vm-with-openshift-virt),
from the console or its command-line path. Its VM disk lands on
`hyperdisk-balanced` without any change, because that is the default class
for virtual machines. Check the disk and the node:

```bash
oc get pvc -n vm-demo
oc get vmi -n vm-demo -o wide
```

Live migration is not possible here: there is one metal node, and Hyperdisk
Balanced volumes are ReadWriteOnce.

## Clean Up

Delete the virtual machines first (that demo's Clean Up), then follow
[../openshift-virt](../openshift-virt)'s Clean Up, which deletes the
HyperConverged and the operator. Then:

```bash
oc delete -f storageprofile.yaml -f storageclass.yaml
```

To remove the metal node, plan and apply again with
`-var osd_deploy_virt_machine_pool=false`, keeping the other `-var` values.
