# Local values for computed variables and resource naming
locals {
  # Resource naming
  resource_prefix = "${var.project}-${var.environment}"
  
  # Consolidated tags
  common_tags = merge(
    var.common_tags,
    {
      Environment = var.environment
      Project     = var.project
      ManagedBy   = "Terraform"
      CreatedDate = formatdate("YYYY-MM-DD", timestamp())
    }
  )
  
  # Availability zones
  azs = var.availability_zones
  
  # Firewall instances count (one per AZ)
  firewall_count = length(local.azs)
}

# Random password generation for VM-Series if not provided
resource "random_password" "palo_admin_password" {
  count   = var.admin_password == "" ? 1 : 0
  length  = 16
  special = true
  upper   = true
  lower   = true
  numeric = true
}

# Resource Group
resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.azure_region
  tags     = local.common_tags
}

#--------------------------------------------------------------
# Security VNet (Hub VNet)
#--------------------------------------------------------------

resource "azurerm_virtual_network" "security_vnet" {
  name                = var.security_vnet_name
  address_space       = [var.security_vnet_cidr]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

# Management subnets for VM-Series
resource "azurerm_subnet" "mgmt_subnets" {
  count                = length(var.security_vnet_mgmt_subnet_cidrs)
  name                 = "mgmt-subnet-${count.index + 1}"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.security_vnet.name
  address_prefixes     = [var.security_vnet_mgmt_subnet_cidrs[count.index]]
}

# Gateway Load Balancer subnets (private dataplane interfaces)
resource "azurerm_subnet" "gwlb_subnets" {
  count                = length(var.security_vnet_gwlb_subnet_cidrs)
  name                 = "gwlb-subnet-${count.index + 1}"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.security_vnet.name
  address_prefixes     = [var.security_vnet_gwlb_subnet_cidrs[count.index]]
}

# Public subnets for VM-Series public dataplane interfaces
resource "azurerm_subnet" "public_subnets" {
  count                = length(var.security_vnet_public_subnet_cidrs)
  name                 = "public-subnet-${count.index + 1}"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.security_vnet.name
  address_prefixes     = [var.security_vnet_public_subnet_cidrs[count.index]]
}

# Gateway subnet for VPN/ExpressRoute gateway
resource "azurerm_subnet" "gateway_subnet" {
  name                 = "GatewaySubnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.security_vnet.name
  address_prefixes     = [var.security_vnet_gateway_subnet_cidr]
}

#--------------------------------------------------------------
# Spoke VNets
#--------------------------------------------------------------

# Spoke VNet A
resource "azurerm_virtual_network" "spoke_a_vnet" {
  name                = var.spoke_a_vnet_name
  address_space       = [var.spoke_a_vnet_cidr]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

resource "azurerm_subnet" "spoke_a_app_subnets" {
  count                = length(var.spoke_a_app_subnet_cidrs)
  name                 = "app-subnet-${count.index + 1}"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.spoke_a_vnet.name
  address_prefixes     = [var.spoke_a_app_subnet_cidrs[count.index]]
}

# Spoke VNet B
resource "azurerm_virtual_network" "spoke_b_vnet" {
  name                = var.spoke_b_vnet_name
  address_space       = [var.spoke_b_vnet_cidr]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

resource "azurerm_subnet" "spoke_b_app_subnets" {
  count                = length(var.spoke_b_app_subnet_cidrs)
  name                 = "app-subnet-${count.index + 1}"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.spoke_b_vnet.name
  address_prefixes     = [var.spoke_b_app_subnet_cidrs[count.index]]
}

#--------------------------------------------------------------
# VNet Peering (Hub-Spoke Architecture)
#--------------------------------------------------------------

# Peering from Security VNet to Spoke A
resource "azurerm_virtual_network_peering" "security_to_spoke_a" {
  name                      = "security-to-spoke-a"
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.security_vnet.name
  remote_virtual_network_id = azurerm_virtual_network.spoke_a_vnet.id
  allow_forwarded_traffic   = true
  allow_gateway_transit     = true
}

# Peering from Spoke A to Security VNet
resource "azurerm_virtual_network_peering" "spoke_a_to_security" {
  name                      = "spoke-a-to-security"
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.spoke_a_vnet.name
  remote_virtual_network_id = azurerm_virtual_network.security_vnet.id
  allow_forwarded_traffic   = true
  use_remote_gateways       = false  # Set to true if using VPN/ExpressRoute gateway
}

# Peering from Security VNet to Spoke B
resource "azurerm_virtual_network_peering" "security_to_spoke_b" {
  name                      = "security-to-spoke-b"
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.security_vnet.name
  remote_virtual_network_id = azurerm_virtual_network.spoke_b_vnet.id
  allow_forwarded_traffic   = true
  allow_gateway_transit     = true
}

# Peering from Spoke B to Security VNet
resource "azurerm_virtual_network_peering" "spoke_b_to_security" {
  name                      = "spoke-b-to-security"
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.spoke_b_vnet.name
  remote_virtual_network_id = azurerm_virtual_network.security_vnet.id
  allow_forwarded_traffic   = true
  use_remote_gateways       = false  # Set to true if using VPN/ExpressRoute gateway
}