locals {
  pull_secret = var.pull_secret_path != null && var.pull_secret_path != "" ? file(pathexpand(var.pull_secret_path)) : null
}

module "rosa" {
  count  = var.create_rosa ? 1 : 0
  source = "./rosa"

  cluster_name                  = coalesce(var.rosa_cluster_name, var.cluster_name)
  openshift_version             = var.rosa_openshift_version
  channel                       = var.rosa_channel
  upgrade_acknowledgements_for  = var.rosa_upgrade_acknowledgements_for
  create_vpc                    = var.create_vpc
  private_cluster               = var.private_cluster
  multi_az                      = var.multi_az
  machine_type                  = var.machine_type
  worker_node_replicas          = var.worker_node_replicas
  path                          = var.path
  aws_region                    = var.aws_region
  aws_subnet_ids                = var.aws_subnet_ids
  vpc_name                      = var.vpc_name
  vpc_cidr_block                = var.vpc_cidr_block
  private_subnet_cidrs          = var.private_subnet_cidrs
  public_subnet_cidrs           = var.public_subnet_cidrs
  single_nat_gateway            = var.single_nat_gateway
  default_aws_tags              = var.default_aws_tags
  deploy_ai_machine_pool        = var.deploy_ai_machine_pool
  ai_gpu_instance_type          = var.ai_gpu_instance_type
  ai_gpu_replicas               = var.ai_gpu_replicas
  ai_gpu_subnet_index           = var.ai_gpu_subnet_index
  deploy_graviton_machine_pool  = var.deploy_graviton_machine_pool
  deploy_lokistack_machine_pool = var.deploy_lokistack_machine_pool
  deploy_virt_machine_pool      = var.deploy_virt_machine_pool
  deploy_bgp                    = var.deploy_bgp
  deploy_bgp_test_instance      = var.deploy_bgp_test_instance
  deploy_cloudwatch_logging     = var.deploy_cloudwatch_logging
  deploy_ack_s3                 = var.deploy_ack_s3
  deploy_cloudwatch_metrics     = var.deploy_cloudwatch_metrics
  deploy_autonode               = var.deploy_autonode
  zero_egress                   = var.rosa_zero_egress
}

module "aro" {
  count             = var.create_aro ? 1 : 0
  source            = "./aro"
  subscription_id   = var.subscription_id
  domain            = var.domain
  cluster_name      = coalesce(var.aro_cluster_name, var.cluster_name)
  openshift_version = var.aro_openshift_version
  tags              = var.default_azure_tags
  pull_secret       = local.pull_secret
  location          = var.aro_location

  deploy_virt                   = var.aro_deploy_virt
  spoke_vm_admin_ssh_public_key = var.aro_spoke_vm_ssh_public_key
}

module "aro_hcp" {
  count  = var.create_aro_hcp ? 1 : 0
  source = "./aro-hcp"

  cluster_name         = coalesce(var.aro_hcp_cluster_name, var.cluster_name)
  location             = var.aro_hcp_location
  cluster_version      = var.aro_hcp_cluster_version
  node_pool_version    = var.aro_hcp_node_pool_version
  node_pools           = var.aro_hcp_node_pools
  api_visibility       = var.aro_hcp_api_visibility
  ingress_visibility   = var.aro_hcp_ingress_visibility
  enable_external_auth = var.aro_hcp_enable_external_auth
  pull_secret_path     = var.pull_secret_path != null ? var.pull_secret_path : ""
  tags                 = var.default_azure_tags
}

module "osd" {
  count                    = var.create_osd ? 1 : 0
  source                   = "./osd"
  cluster_name             = coalesce(var.osd_cluster_name, var.cluster_name)
  openshift_version        = var.osd_openshift_version
  gcp_project_id           = var.gcp_project_id
  cloud_region             = var.osd_cloud_region
  compute_nodes            = var.osd_compute_nodes
  compute_machine_type     = var.osd_compute_machine_type
  deploy_virt_machine_pool = var.osd_deploy_virt_machine_pool
  role_prefix              = var.osd_role_prefix
  virt_machine_type        = var.osd_virt_machine_type
  availability_zones       = var.osd_availability_zones
}
