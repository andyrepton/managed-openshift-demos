# One bare-metal worker for OpenShift Virtualization (demo-openshift-virt-on-osd),
# labelled node_type=metal and tainted metal=true:PreferNoSchedule.
# - Not NoSchedule: OpenShift Virtualization does not add tolerations to VM
#   pods, so a hard taint would keep the VMs off the only node with /dev/kvm.
# - Not untainted: the scheduler favours this mostly empty 192-vCPU node, and
#   ordinary pods landing here fail to attach their pd-standard volumes (C3
#   metal only attaches Hyperdisk). PreferNoSchedule keeps them on the other
#   workers whenever those fit, while VMs, which can only run here, still do.
# Machine pools go through OCM; OSD does not let a customer create
# MachineSets directly. Any change to this pool needs a replacement (see
# demo-openshift-virt-on-osd).
resource "osdgoogle_machine_pool" "virt" {
  count         = var.deploy_virt_machine_pool ? 1 : 0
  cluster_id    = osdgoogle_cluster.cluster.id
  name          = "virt"
  instance_type = var.virt_machine_type
  replicas      = 1
  labels        = { node_type = "metal" }
  taints = [{
    key    = "metal"
    value  = "true"
    effect = "PreferNoSchedule"
  }]
}
