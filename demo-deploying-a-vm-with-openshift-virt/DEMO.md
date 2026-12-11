# Stage Script: Deploying a VM with OpenShift Virtualization

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to click and what to say. Setup, the
command-line path and clean up are in the [README](README.md), and the
preparation in [before-your-demo.md](before-your-demo.md).

Live part: about 4 minutes (2026-12-11: the command-line parts were timed and
take a few seconds in all; the console steps are estimates, since they were not
run in a browser). A new Fedora VM takes about eight minutes to first boot
(measured: 7.5 minutes to Ready, most of it cloning its 30 GiB disk, then
30 seconds until the guest agent connects), and a snapshot takes about a minute
(measured twice: 68 seconds) while EBS copies the disk. So the VM
you show, `fedora-demo`, and one snapshot of it are made before you go on with
the README's command-line path. On stage you start a second VM from the
console wizard to show how it is done, but you do not wait for it.

The point of the demo: a virtual machine runs on managed OpenShift next to
containers, and is created, watched and managed with the same console and the
same tools.

## The day before

1. Build the cluster with [andys-demo-cluster-tf](../andys-demo-cluster-tf)
   and `deploy_virt_machine_pool = true` (one `m5.metal` node, labelled
   `node_type=metal`; it takes 15 minutes or more to join). The all-in-one
   test build, `test_all_rosa.tfvars`, sets it.
2. Install OpenShift Virtualization with [openshift-virt](../openshift-virt),
   including its verify step: the metal node shows `1k` in the `KVM` column.
3. Follow [before-your-demo.md](before-your-demo.md): wait for the Fedora
   golden image, and run the README's [Clean Up](README.md#clean-up) if the
   demo has run on this cluster before.
4. Create the VM and its snapshot with the README's
   [command-line path](README.md#command-line-path) (about eight minutes for
   the VM, about one more for the snapshot):

   ```bash
   oc apply -f vm.yaml
   oc wait vm/fedora-demo -n vm-demo --for=condition=Ready --timeout=20m
   oc wait vmi/fedora-demo -n vm-demo --for=condition=AgentConnected --timeout=10m
   oc apply -f snapshot.yaml
   oc wait vmsnapshot/fedora-demo-snap-1 -n vm-demo --for=condition=Ready --timeout=10m
   ```

5. Rehearse the live part once in the console, then reset as in
   [After the talk](#after-the-talk). The rehearsal's wizard VM is also the
   first clone of the golden image in the console, so you see how long it
   takes.

TODO(executor, console): the README's test (README.md line 12) ran the command-line
path only; the console steps (wizard, **Console** tab, **Snapshots** tab,
pause and resume) were not run. Check each on the rehearsal and fix the names
of tabs, templates and menu items below to match the console.

## 15 minutes before you go on

```bash
export KUBECONFIG=~/.kube/<cluster>
cd demo-deploying-a-vm-with-openshift-virt
```

Run these and check each result:

```bash
# You are logged in: prints cluster-admin.
oc whoami

# The metal node is Ready, and it is the node with 1k in the KVM column.
oc get nodes -l node_type=metal
oc get nodes -o custom-columns='NAME:.metadata.name,TYPE:.metadata.labels.node\.kubernetes\.io/instance-type,KVM:.status.allocatable.devices\.kubevirt\.io/kvm'

# OpenShift Virtualization is on: prints "condition met".
oc wait hyperconverged/kubevirt-hyperconverged -n openshift-cnv --for=condition=Available --timeout=1m

# The Fedora golden image is there: the fedora-... DataVolume shows Succeeded
# (next to centos-stream9, centos-stream10, rhel8, rhel9 and rhel10).
oc get datavolume -n openshift-virtualization-os-images

# The demo VM runs on the metal node, with its guest agent connected:
# Running, READY True, PAUSED empty, LIVE-MIGRATABLE False (one metal node,
# EBS storage).
oc wait vm/fedora-demo -n vm-demo --for=condition=Ready --timeout=1m
oc wait vmi/fedora-demo -n vm-demo --for=condition=AgentConnected --timeout=1m
oc get vmi fedora-demo -n vm-demo -o wide

# The snapshot is ready: Succeeded, READYTOUSE true.
oc get vmsnapshot -n vm-demo
```

These take about 6 seconds in all (each command under a second).

If the VM is not Ready, start it from the console (**Actions > Start**) and
wait; if it is missing, there is not enough time left to create it (about eight
minutes), so present from the README instead.

Also check:

* You are logged in to the OpenShift console in the browser, and the session
  will not expire during the talk.
* No VM from the last rehearsal's wizard is left in `vm-demo`.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | OpenShift console, **Virtualization > VirtualMachines**, project `vm-demo` | `fedora-demo`, Running |
| 2 | OpenShift console, **Virtualization > VirtualMachines > fedora-demo**, **Overview** | Running, its node, CPU and memory use |
| 3 | Terminal in `demo-deploying-a-vm-with-openshift-virt` | |

Zoom the browser and terminal so the back row can read them.

## Running it

### 1. Create a VM from a template (tab 1)

Go to **Virtualization > VirtualMachines > Create VirtualMachine**, pick the
**Fedora** template and follow the wizard, in project `vm-demo`. Create it.

> "This is OpenShift Virtualization on ROSA. Creating a VM is a form: pick an
> operating system, a size, and go. Its disk is cloned from a golden image
> that OpenShift Virtualization imports for us. A first boot takes about
> eight minutes while the disk is copied, so here is one I made earlier."

Do not wait for it: switch to tab 2.

<!-- time: about 45 s of clicking in the wizard and about 30 s of talk (estimated; console step, not run) -->

### 2. A running VM, managed like any workload (tab 2)

Show the **Overview** tab: status, the node, and CPU and memory use.

> "It runs on the bare-metal node, as a native Kubernetes workload next to
> containers. Same console, same monitoring, same access control as the
> rest of the cluster."

Open the **Console** tab and show the Fedora console.

> "And this is its console, in the browser. No separate hypervisor tools."

Show the login prompt only: `vm.yaml` has no cloud-init volume (the VM's only
volume is `rootdisk`), and the guest is Fedora Linux 45 Cloud Edition, which has
no default password, so there is no way to log in on `fedora-demo`.

TODO(executor, console): check the **Console** tab shows the Fedora login
prompt (the command-line equivalent, `virtctl console fedora-demo -n vm-demo`,
is interactive and was not run). If you want to log in on stage, check whether
the wizard's VM shows a user and generated password on its overview, and use
that VM instead.

<!-- time: about 60 s for the Overview and Console tabs, talk included (estimated; console step, not run) -->

### 3. Snapshots (tab 2)

Open the **Snapshots** tab: `fedora-demo-snap-1` is there and ready to use.
Take a new snapshot from this tab.

> "A snapshot of the running VM, taken through the storage driver. Here EBS
> copies the disk in the background, which takes about a minute, so there is
> one from earlier, ready to use."

<!-- time: about 15 s of clicking and about 25 s of talk (estimated; console step). CLI equivalent: 1 s command (measured 2026-12-11), snapshot ready after 68 s -->

The command-line equivalent was timed instead of the console: creating a
second `VirtualMachineSnapshot` (`snapshot.yaml` with the name changed) takes
1 second, shows `InProgress`, and reaches `Succeeded`, `READYTOUSE true` after
68 seconds, so it is usually done by step 5.

### 4. Pause and resume (tab 2)

From the **Actions** menu, pause the VM, show the status, then resume it.

> "Day-two operations are the ones you know from any hypervisor: start, stop,
> pause, snapshot."

The command-line equivalent was timed instead of the console:
`virtctl pause vm fedora-demo -n vm-demo` returns in under a second and the VMI
shows `Paused` (READY `False`) at once; `virtctl unpause vm fedora-demo -n vm-demo`
is just as quick and READY goes back to `True`.

<!-- time: about 15 s of clicking and about 20 s of talk (estimated; console step). CLI equivalent: under 1 s each for pause and unpause (measured 2026-12-11) -->

### 5. The same VM from the command line (tab 3)

```bash
oc get vm,vmi -n vm-demo -o wide
oc get vmsnapshot -n vm-demo
```

> "And it is all Kubernetes underneath: the VM and its snapshots are
> resources you can manage with `oc`, YAML and GitOps, the same as your
> applications. The VM we started at the beginning is in the list too,
> still being provisioned."

`fedora-demo` shows `Running`, READY `True`, on the metal node, and both
snapshots show `Succeeded`, `READYTOUSE true` if the stage snapshot has had a
minute. Each command takes under a second.

TODO(executor, console): check how the wizard's VM shows here (name, and
`Provisioning` or `Starting` status) after about 3 minutes.

<!-- time: 1 s command (measured 2026-12-11), about 30 s of talk (estimated) -->

## Questions you may get

| Question | Answer |
|:---|:---|
| What about live migration? | It needs a second metal node and ReadWriteMany storage. This setup has one metal node and EBS `gp3-csi`, which is ReadWriteOnce only, so live migration is not part of it. |
| Why a metal node on ROSA? | Only bare metal has `/dev/kvm` on AWS. OpenShift Virtualization runs on every worker, but only the metal node offers KVM to VMs. |
| Can I bring my VMware VMs? | Yes, with the Migration Toolkit for Virtualization. [demo-mtv-migration-multi-cloud](../demo-mtv-migration-multi-cloud) migrates a VM between clusters. |
| Does this work on ARO and OSD too? | Yes. On ARO it runs on supported Azure VM sizes without a metal pool (see [openshift-virt](../openshift-virt)); [demo-openshift-virt-on-osd](../demo-openshift-virt-on-osd) covers OSD on GCP. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| The wizard fails or the template is missing | Skip step 1 and go to tab 2: the demo's point is the running VM |
| `fedora-demo` is stopped | Start it from **Actions > Start**. It boots from its existing disk; take questions while it does |
| The **Console** tab stays black | Show the **Overview** and use step 5 instead |
| The new snapshot does not finish | EBS usually takes about a minute. Point at `fedora-demo-snap-1` instead |

## After the talk

To reset for another run, keep `fedora-demo` and `fedora-demo-snap-1` and
delete what the live part added: the wizard's VM from its **Actions** menu
(or `oc delete vm <vm-name> -n vm-demo`), and the snapshot you took on stage
from the **Snapshots** tab. Check the VM runs, not paused.

If this was the last run, run the README's [Clean Up](README.md#clean-up).
Before deleting or replacing the metal machine pool, stop every VM on it
first, as [openshift-virt](../openshift-virt) explains.
