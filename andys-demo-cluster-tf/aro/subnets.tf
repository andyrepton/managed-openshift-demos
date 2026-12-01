resource "azurerm_virtual_network" "aro" {
  name = "${var.cluster_name}-vnet"
  # 10.0.0.0/22 is fully used by the main and worker subnets. deploy_virt adds
  # 10.0.4.0/24 for RouteServerSubnet (and room for a later GatewaySubnet).
  address_space       = var.deploy_virt ? ["10.0.0.0/22", "10.0.4.0/24"] : ["10.0.0.0/22"]
  location            = azurerm_resource_group.aro.location
  resource_group_name = azurerm_resource_group.aro.name
  tags                = var.tags
}

resource "azurerm_subnet" "main_subnet" {
  name                 = "main-subnet"
  resource_group_name  = azurerm_resource_group.aro.name
  virtual_network_name = azurerm_virtual_network.aro.name
  address_prefixes     = ["10.0.0.0/23"]
  service_endpoints    = ["Microsoft.Storage", "Microsoft.ContainerRegistry"]
}

resource "azurerm_subnet" "worker_subnet" {
  name                 = "worker-subnet"
  resource_group_name  = azurerm_resource_group.aro.name
  virtual_network_name = azurerm_virtual_network.aro.name
  address_prefixes     = ["10.0.2.0/23"]
  service_endpoints    = ["Microsoft.Storage", "Microsoft.ContainerRegistry"]
}
