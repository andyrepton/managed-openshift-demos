output "resource_group_name" {
  value = azurerm_resource_group.aro.name
}

output "route_server_name" {
  value = var.deploy_virt ? azurerm_route_server.aro[0].name : ""
}

output "spoke_vm_name" {
  value = var.deploy_virt ? azurerm_linux_virtual_machine.spoke[0].name : ""
}

output "spoke_vm_private_ip" {
  value = var.deploy_virt ? azurerm_linux_virtual_machine.spoke[0].private_ip_address : ""
}
