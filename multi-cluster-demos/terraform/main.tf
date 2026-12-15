# Several ROSA HCP clusters for one demo, each built by the shared
# andys-demo-cluster-tf/rosa module, so fixes there reach these clusters too.
# This root has its own state, with one workspace per demo, so it never
# touches the clusters of andys-demo-cluster-tf.

locals {
  primary   = { for k, c in var.clusters : k => c if !c.secondary_region }
  secondary = { for k, c in var.clusters : k => c if c.secondary_region }

  # Subnets inside each cluster's /16, in the same layout as the shared
  # defaults (10.0.1-3.0/24 private, 10.0.101-103.0/24 public).
  private_subnet_cidrs = { for k, c in var.clusters : k => [for i in [1, 2, 3] : cidrsubnet(c.vpc_cidr, 8, i)] }
  public_subnet_cidrs  = { for k, c in var.clusters : k => [for i in [101, 102, 103] : cidrsubnet(c.vpc_cidr, 8, i)] }
}

# Stops one demo's tfvars being applied in another demo's workspace, which
# would destroy that demo's clusters.
resource "terraform_data" "checks" {
  lifecycle {
    precondition {
      condition     = terraform.workspace == var.demo
      error_message = "This tfvars file is for the \"${var.demo}\" demo, but the workspace is \"${terraform.workspace}\". Run: terraform workspace select ${var.demo} (or terraform workspace new ${var.demo})."
    }
    precondition {
      condition     = length(local.secondary) == 0 || var.secondary_region != null
      error_message = "A cluster has secondary_region = true, so set var.secondary_region."
    }
  }
}

module "rosa" {
  source   = "../../andys-demo-cluster-tf/rosa"
  for_each = local.primary

  cluster_name                 = each.value.name
  openshift_version            = each.value.openshift_version
  upgrade_acknowledgements_for = each.value.upgrade_acknowledgements_for
  private_cluster              = each.value.private
  multi_az                     = each.value.multi_az
  worker_node_replicas         = each.value.replicas
  aws_region                   = var.aws_region
  default_aws_tags             = var.default_aws_tags

  create_vpc           = true
  vpc_name             = "${each.value.name}-vpc"
  vpc_cidr_block       = each.value.vpc_cidr
  machine_cidr         = each.value.vpc_cidr
  private_subnet_cidrs = local.private_subnet_cidrs[each.key]
  public_subnet_cidrs  = local.public_subnet_cidrs[each.key]
  single_nat_gateway   = true

  # With the transit gateway, let the other clusters' VPCs reach this
  # cluster's workers (ROSA's own worker security group only allows its VPC).
  connected_cidrs = var.connect_transit_gateway ? [for k, c in local.primary : c.vpc_cidr if k != each.key] : []

  deploy_ai_machine_pool        = false
  deploy_graviton_machine_pool  = false
  deploy_lokistack_machine_pool = false
  deploy_virt_machine_pool      = false
}

# The same for the secondary region. A module with for_each cannot switch
# providers per instance, hence the second block.
module "rosa_secondary" {
  source    = "../../andys-demo-cluster-tf/rosa"
  for_each  = local.secondary
  providers = { aws = aws.secondary }

  cluster_name                 = each.value.name
  openshift_version            = each.value.openshift_version
  upgrade_acknowledgements_for = each.value.upgrade_acknowledgements_for
  private_cluster              = each.value.private
  multi_az                     = each.value.multi_az
  worker_node_replicas         = each.value.replicas
  aws_region                   = var.secondary_region
  default_aws_tags             = var.default_aws_tags

  create_vpc           = true
  vpc_name             = "${each.value.name}-vpc"
  vpc_cidr_block       = each.value.vpc_cidr
  machine_cidr         = each.value.vpc_cidr
  private_subnet_cidrs = local.private_subnet_cidrs[each.key]
  public_subnet_cidrs  = local.public_subnet_cidrs[each.key]
  single_nat_gateway   = true

  deploy_ai_machine_pool        = false
  deploy_graviton_machine_pool  = false
  deploy_lokistack_machine_pool = false
  deploy_virt_machine_pool      = false
}

locals {
  all_clusters = merge(module.rosa, module.rosa_secondary)
}

module "transit_gateway" {
  source = "./modules/transit-gateway"
  count  = var.connect_transit_gateway ? 1 : 0

  name = "${var.demo}-tgw"
  vpc_attachments = {
    for k, m in module.rosa : k => {
      vpc_id                  = m.vpc_id
      subnet_ids              = m.private_subnet_ids
      vpc_cidr                = var.clusters[k].vpc_cidr
      private_route_table_ids = m.private_route_table_ids
    }
  }
}

module "irsa" {
  source   = "./modules/irsa"
  for_each = var.irsa_roles

  cluster_id       = local.all_clusters[each.value.cluster].cluster_id
  role_name_prefix = var.clusters[each.value.cluster].name
  role_name        = each.value.role_name
  namespace        = each.value.namespace
  service_account  = each.value.service_account
  policy_arns      = each.value.policy_arns
}
