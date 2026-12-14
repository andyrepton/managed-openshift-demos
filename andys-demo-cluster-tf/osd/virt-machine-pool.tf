# One bare-metal worker for OpenShift Virtualization (demo-openshift-virt-on-osd),
# labelled node_type=metal. It is not tainted: a taint would also keep the VMs
# off it, since OpenShift Virtualization does not add tolerations to VM pods,
# and VMs can only run where /dev/kvm exists anyway (only bare metal on GCP).
# Machine pools go through OCM; OSD does not let a customer create
# MachineSets directly. The instance type cannot be changed in place: replace
# the pool (see demo-openshift-virt-on-osd).
resource "osdgoogle_machine_pool" "virt" {
  count         = var.deploy_virt_machine_pool ? 1 : 0
  cluster_id    = osdgoogle_cluster.cluster.id
  name          = "virt"
  instance_type = var.virt_machine_type
  replicas      = 1
  labels        = { node_type = "metal" }
}
