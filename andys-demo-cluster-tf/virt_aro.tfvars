# ARO with OpenShift Virtualization and BGP routing (demo-bgp-on-aro).
#
# Adds Azure Route Server, a peered spoke VNet and a small test VM in the
# spoke. Applying basic_aro.tfvars to a cluster built from this preset sets
# aro_deploy_virt = false and destroys the Route Server, spoke and test VM.
#
# ARO cannot install 4.22 yet (az aro get-versions tops out at 4.21.x), and the
# BGP Cloud Connector needs 4.22 or later. Install 4.21.22 here, then upgrade
# in the cluster on the fast-4.22 channel as demo-bgp-on-aro/README.md shows.
# The aro module ignores later version drift, so the upgrade does not make
# Terraform plan a cluster replacement.
#
# The spoke VM needs an SSH public key (not used by the demo, which reaches the
# VM with az vm run-command, but Azure requires one):
#   export TF_VAR_aro_spoke_vm_ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)"

create_rosa    = false
create_aro     = true
create_aro_hcp = false
create_osd     = false

aro_location          = "westeurope"
aro_openshift_version = "4.21.22"
aro_deploy_virt       = true
