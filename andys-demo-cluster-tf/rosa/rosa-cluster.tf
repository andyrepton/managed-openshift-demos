data "aws_availability_zones" "available" {}

locals {
  region_azs           = var.multi_az ? slice([for zone in data.aws_availability_zones.available.names : format("%s", zone)], 0, 3) : slice([for zone in data.aws_availability_zones.available.names : format("%s", zone)], 0, 1)
  path                 = coalesce(var.path, "/")
  worker_node_replicas = var.worker_node_replicas
  cluster_name         = coalesce(var.cluster_name, "rosa-${random_string.random_name.result}")
  private_subnet_id       = var.create_vpc ? module.vpc[0].private_subnets[0] : var.aws_subnet_ids[0]
  private_subnet_ids      = var.create_vpc ? module.vpc[0].private_subnets : var.aws_subnet_ids
  gpu_private_subnet_id   = var.create_vpc ? module.vpc[0].private_subnets[var.ai_gpu_subnet_index] : var.aws_subnet_ids[var.ai_gpu_subnet_index]
}

resource "random_string" "random_name" {
  length  = 6
  special = false
  upper   = false
}

module "rosa-hcp" {
  source                 = "terraform-redhat/rosa-hcp/rhcs"
  version                = "1.7.5"
  cluster_name           = local.cluster_name
  openshift_version      = var.openshift_version
  channel                = var.channel
  account_role_prefix    = local.account_role_prefix
  operator_role_prefix   = local.cluster_name
  replicas               = local.worker_node_replicas
  aws_availability_zones = local.region_azs
  create_oidc            = true
  private                = var.private_cluster
  aws_subnet_ids         = var.create_vpc ? var.private_cluster ? module.vpc[0].private_subnets : concat(module.vpc[0].public_subnets, module.vpc[0].private_subnets) : var.aws_subnet_ids
  create_account_roles   = !var.zero_egress # zero egress creates them first, in zero-egress.tf
  create_operator_roles  = true
  properties             = merge(var.properties, var.zero_egress ? { zero_egress = "true" } : {})
  # Cluster-level tags are what ROSA puts on everything it creates itself: the
  # default worker pools, EBS volumes for PVCs, load balancers, its security
  # groups and VPC endpoint. The provider's default_tags only reach resources
  # Terraform creates. ROSA accepts these only at cluster creation; changing
  # them on an existing cluster cannot be applied.
  tags = var.default_aws_tags

  # Null by default, as upstream: set by multi-cluster-demos/terraform.
  machine_cidr                              = var.machine_cidr
  upgrade_acknowledgements_for              = var.upgrade_acknowledgements_for
  aws_additional_compute_security_group_ids = length(aws_security_group.connected) > 0 ? [aws_security_group.connected[0].id] : null
}

output "cluster_id" {
  value       = module.rosa-hcp.cluster_id
  description = "Unique identifier of the cluster."
}

output "cluster_name" {
  value       = local.cluster_name
  description = "Name of the cluster."
}

output "api_url" {
  value       = module.rosa-hcp.cluster_api_url
  description = "URL of the cluster's API."
}

output "console_url" {
  value       = module.rosa-hcp.cluster_console_url
  description = "URL of the cluster's web console."
}

output "vpc_id" {
  value       = var.create_vpc ? module.vpc[0].vpc_id : null
  description = "VPC the module created (null with create_vpc = false)."
}

output "private_subnet_ids" {
  value       = local.private_subnet_ids
  description = "Private subnets of the cluster."
}

output "private_route_table_ids" {
  value       = var.create_vpc ? module.vpc[0].private_route_table_ids : []
  description = "Private route tables of the VPC the module created (for transit gateway routes)."
}
