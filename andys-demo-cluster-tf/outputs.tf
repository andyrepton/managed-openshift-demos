output "rhoai_aws_iam_access_key" {
  value = var.create_rosa && var.deploy_ai_machine_pool ? module.rosa[0].aws_iam_access_key : ""
}

output "rhoai_aws_iam_secret_key" {
  value     = var.create_rosa && var.deploy_ai_machine_pool ? module.rosa[0].aws_iam_secret_key : ""
  sensitive = true
}

output "aro_hcp_api_url" {
  value = var.create_aro_hcp ? module.aro_hcp[0].api_url : ""
}

output "aro_hcp_console_url" {
  value = var.create_aro_hcp ? module.aro_hcp[0].console_url : ""
}

output "aro_hcp_cluster_id" {
  value = var.create_aro_hcp ? module.aro_hcp[0].cluster_id : ""
}

output "aro_resource_group" {
  value = var.create_aro ? module.aro[0].resource_group_name : ""
}

output "aro_route_server_name" {
  value = var.create_aro && var.aro_deploy_virt ? module.aro[0].route_server_name : ""
}

output "aro_route_server_resource_group" {
  value = var.create_aro && var.aro_deploy_virt ? module.aro[0].resource_group_name : ""
}

output "aro_spoke_vm_name" {
  value = var.create_aro && var.aro_deploy_virt ? module.aro[0].spoke_vm_name : ""
}

output "aro_spoke_vm_private_ip" {
  value = var.create_aro && var.aro_deploy_virt ? module.aro[0].spoke_vm_private_ip : ""
}

output "osd_api_url" {
  value = var.create_osd ? module.osd[0].api_url : ""
}

output "osd_console_url" {
  value = var.create_osd ? module.osd[0].console_url : ""
}

output "bgp_iam_role_arn" {
  value = var.create_rosa && var.deploy_bgp ? module.rosa[0].bgp_iam_role_arn : ""
}

output "bgp_route_server_id" {
  value = var.create_rosa && var.deploy_bgp ? module.rosa[0].bgp_route_server_id : ""
}

output "bgp_route_server_asn" {
  value = var.create_rosa && var.deploy_bgp ? module.rosa[0].bgp_route_server_asn : ""
}

output "bgp_endpoint_ips" {
  value = var.create_rosa && var.deploy_bgp ? module.rosa[0].bgp_endpoint_ips : []
}

output "cloudwatch_iam_role_arn" {
  value = var.create_rosa && var.deploy_cloudwatch_logging ? module.rosa[0].cloudwatch_iam_role_arn : ""
}

output "lokistack_bucket_name" {
  value = var.create_rosa && var.deploy_lokistack_machine_pool ? module.rosa[0].lokistack_bucket_name : ""
}

output "lokistack_iam_role_arn" {
  value = var.create_rosa && var.deploy_lokistack_machine_pool ? module.rosa[0].lokistack_iam_role_arn : ""
}

output "ack_s3_iam_role_arn" {
  value = var.create_rosa && var.deploy_ack_s3 ? module.rosa[0].ack_s3_iam_role_arn : ""
}

output "cloudwatch_metrics_iam_role_arn" {
  value = var.create_rosa && var.deploy_cloudwatch_metrics ? module.rosa[0].cloudwatch_metrics_iam_role_arn : ""
}

output "autonode_iam_role_arn" {
  value = var.create_rosa && var.deploy_autonode ? module.rosa[0].autonode_iam_role_arn : ""
}

output "zero_egress_bastion_id" {
  value       = var.create_rosa ? module.rosa[0].zero_egress_bastion_id : null
  description = "SSM bastion of a zero egress ROSA cluster (zero_egress_rosa.tfvars). See the README for the port-forward."
}

output "bgp_test_instance_id" {
  value       = var.create_rosa && var.deploy_bgp ? module.rosa[0].bgp_test_instance_id : null
  description = "BGP test instance for demo-bgp-on-rosa's reachability check (deploy_bgp_test_instance)."
}
