module "rosa-graviton-machine-pool" {
  count   = var.deploy_graviton_machine_pool ? 1 : 0
  source  = "terraform-redhat/rosa-hcp/rhcs//modules/machine-pool"
  version = "1.6.3"

  # ROSA HCP caps machine pool names at 15 characters. Keep <cluster>-arm
  # when it fits, so existing pools are not replaced.
  cluster_id        = module.rosa-hcp.cluster_id
  name              = length("${local.cluster_name}-arm") <= 15 ? "${local.cluster_name}-arm" : "arm"
  openshift_version = var.openshift_version

  aws_node_pool = {
    instance_type = "m6g.xlarge"
    tags          = var.default_aws_tags
  }

  subnet_id = local.private_subnet_id
  autoscaling = {
    enabled      = false
    min_replicas = null
    max_replicas = null
  }
  replicas = 1
}
