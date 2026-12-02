# demo-bgp-on-aro: Azure Route Server for the BGP Cloud Connector, and a
# peered spoke VNet with a test VM that reaches cluster VMs at their own IPs.
#
# Route Server must sit in the cluster VNet (BGP Cloud Connector requirement),
# in a subnet named exactly RouteServerSubnet, /26 or larger. Creating it took
# 19 minutes when tested; Microsoft quotes 30 to 60.

locals {
  virt = var.deploy_virt ? 1 : 0
}

resource "azurerm_subnet" "route_server" {
  count                = local.virt
  name                 = "RouteServerSubnet"
  resource_group_name  = azurerm_resource_group.aro.name
  virtual_network_name = azurerm_virtual_network.aro.name
  address_prefixes     = ["10.0.4.0/26"]
}

# 10.0.4.64/27 is left free for a GatewaySubnet if the demo later adds a
# site-to-site VPN (Route Server branch-to-branch to on-premises).

resource "azurerm_public_ip" "route_server" {
  count               = local.virt
  name                = "${var.cluster_name}-route-server-pip"
  location            = azurerm_resource_group.aro.location
  resource_group_name = azurerm_resource_group.aro.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_route_server" "aro" {
  count                            = local.virt
  name                             = "${var.cluster_name}-route-server"
  location                         = azurerm_resource_group.aro.location
  resource_group_name              = azurerm_resource_group.aro.name
  sku                              = "Standard"
  public_ip_address_id             = azurerm_public_ip.route_server[0].id
  subnet_id                        = azurerm_subnet.route_server[0].id
  branch_to_branch_traffic_enabled = false
  tags                             = var.tags
}

# The connector uses the cluster service principal (Cloud Credential Operator
# passthrough) to add and remove Route Server peers, so it needs Network
# Contributor on the Route Server only.
resource "azurerm_role_assignment" "aro_route_server" {
  count                = local.virt
  scope                = azurerm_route_server.aro[0].id
  role_definition_name = "Network Contributor"
  principal_id         = azuread_service_principal.aro.object_id
}

resource "azurerm_virtual_network" "spoke" {
  count               = local.virt
  name                = "${var.cluster_name}-spoke-vnet"
  address_space       = var.spoke_address_space
  location            = azurerm_resource_group.aro.location
  resource_group_name = azurerm_resource_group.aro.name
  tags                = var.tags
}

resource "azurerm_subnet" "spoke" {
  count                = local.virt
  name                 = "spoke-subnet"
  resource_group_name  = azurerm_resource_group.aro.name
  virtual_network_name = azurerm_virtual_network.spoke[0].name
  address_prefixes     = [cidrsubnet(var.spoke_address_space[0], 8, 0)]
}

# Hub side offers its Route Server to the spoke.
resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  count                     = local.virt
  name                      = "hub-to-spoke"
  resource_group_name       = azurerm_resource_group.aro.name
  virtual_network_name      = azurerm_virtual_network.aro.name
  remote_virtual_network_id = azurerm_virtual_network.spoke[0].id
  allow_forwarded_traffic   = true
  allow_gateway_transit     = true

  # Create the peering only once Route Server exists, so the hub offers it to
  # the spoke from the start.
  depends_on = [azurerm_route_server.aro]
}

# Spoke side uses it ("Use the remote virtual network's gateway or Route
# Server"), so routes the cluster advertises reach VMs in the spoke. This needs
# the Route Server to exist first.
resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  count                     = local.virt
  name                      = "spoke-to-hub"
  resource_group_name       = azurerm_resource_group.aro.name
  virtual_network_name      = azurerm_virtual_network.spoke[0].name
  remote_virtual_network_id = azurerm_virtual_network.aro.id
  allow_forwarded_traffic   = true
  use_remote_gateways       = true

  depends_on = [azurerm_route_server.aro, azurerm_virtual_network_peering.hub_to_spoke]
}

resource "azurerm_network_interface" "spoke_vm" {
  count               = local.virt
  name                = "${var.cluster_name}-spoke-vm-nic"
  location            = azurerm_resource_group.aro.location
  resource_group_name = azurerm_resource_group.aro.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.spoke[0].id
    private_ip_address_allocation = "Dynamic"
  }
}

# No public IP: the demo reaches this VM with az vm run-command.
resource "azurerm_linux_virtual_machine" "spoke" {
  count                 = local.virt
  name                  = "${var.cluster_name}-spoke-vm"
  location              = azurerm_resource_group.aro.location
  resource_group_name   = azurerm_resource_group.aro.name
  size                  = "Standard_B2s"
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.spoke_vm[0].id]
  tags                  = var.tags

  # Azure turns VM agent platform updates on after create; do not fight it.
  lifecycle {
    ignore_changes = [vm_agent_platform_updates_enabled]
  }

  admin_ssh_key {
    username   = "azureuser"
    public_key = var.spoke_vm_admin_ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}
