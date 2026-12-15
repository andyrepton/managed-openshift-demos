output "clusters" {
  value = {
    for k, m in local.all_clusters : k => {
      name        = m.cluster_name
      id          = m.cluster_id
      region      = var.clusters[k].secondary_region ? var.secondary_region : var.aws_region
      api_url     = m.api_url
      console_url = m.console_url
    }
  }
  description = "The clusters by key: name, ID, region, API and console URLs."
}

output "transit_gateway_id" {
  value       = var.connect_transit_gateway ? module.transit_gateway[0].transit_gateway_id : null
  description = "Transit gateway joining the primary-region clusters, if any."
}

output "irsa_role_arns" {
  value       = { for k, m in module.irsa : k => m.role_arn }
  description = "IRSA role ARNs by key."
}
