#--------------------------------------------------------------
# Route Tables and User-Defined Routes
#--------------------------------------------------------------

# Route table for Spoke VNets to force traffic through firewall
resource "azurerm_route_table" "spoke_rt" {
  name                = "${local.resource_prefix}-spoke-rt"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  # Default route through Gateway Load Balancer
  route {
    name                   = "default-via-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_lb.gateway_lb.frontend_ip_configuration[0].private_ip_address
  }

  # Route to other spoke through firewall
  route {
    name                   = "spoke-a-via-firewall"
    address_prefix         = var.spoke_a_vnet_cidr
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_lb.gateway_lb.frontend_ip_configuration[0].private_ip_address
  }

  route {
    name                   = "spoke-b-via-firewall"
    address_prefix         = var.spoke_b_vnet_cidr
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_lb.gateway_lb.frontend_ip_configuration[0].private_ip_address
  }
}

# Associate route table with Spoke A subnets
resource "azurerm_subnet_route_table_association" "spoke_a_rt_assoc" {
  count          = length(azurerm_subnet.spoke_a_app_subnets)
  subnet_id      = azurerm_subnet.spoke_a_app_subnets[count.index].id
  route_table_id = azurerm_route_table.spoke_rt.id
}

# Associate route table with Spoke B subnets
resource "azurerm_subnet_route_table_association" "spoke_b_rt_assoc" {
  count          = length(azurerm_subnet.spoke_b_app_subnets)
  subnet_id      = azurerm_subnet.spoke_b_app_subnets[count.index].id
  route_table_id = azurerm_route_table.spoke_rt.id
}

#--------------------------------------------------------------
# NAT Gateway for Outbound Internet Access
#--------------------------------------------------------------

# Public IP for NAT Gateway
resource "azurerm_public_ip" "nat_gateway_pip" {
  name                = "${local.resource_prefix}-nat-gateway-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]  # Zone-redundant
  tags                = local.common_tags
}

# NAT Gateway
resource "azurerm_nat_gateway" "main" {
  name                = "${local.resource_prefix}-nat-gateway"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku_name            = "Standard"
  zones               = ["1", "2", "3"]  # Zone-redundant
  tags                = local.common_tags
}

# Associate public IP with NAT Gateway
resource "azurerm_nat_gateway_public_ip_association" "main" {
  nat_gateway_id       = azurerm_nat_gateway.main.id
  public_ip_address_id = azurerm_public_ip.nat_gateway_pip.id
}

# Associate NAT Gateway with public dataplane subnets
resource "azurerm_subnet_nat_gateway_association" "public_subnets" {
  count          = length(azurerm_subnet.public_subnets)
  subnet_id      = azurerm_subnet.public_subnets[count.index].id
  nat_gateway_id = azurerm_nat_gateway.main.id
}

#--------------------------------------------------------------
# Application Gateway (Optional - for advanced L7 load balancing)
#--------------------------------------------------------------

# Public IP for Application Gateway
resource "azurerm_public_ip" "app_gateway_pip" {
  name                = "${local.resource_prefix}-app-gateway-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

# Subnet for Application Gateway
resource "azurerm_subnet" "app_gateway_subnet" {
  name                 = "AppGatewaySubnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.security_vnet.name
  address_prefixes     = [cidrsubnet(var.security_vnet_cidr, 8, 250)]  # Use last /24 in the VNet
}

# Application Gateway
resource "azurerm_application_gateway" "main" {
  name                = "${local.resource_prefix}-app-gateway"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = local.common_tags

  sku {
    name     = "Standard_v2"
    tier     = "Standard_v2"
    capacity = 2
  }

  gateway_ip_configuration {
    name      = "app-gateway-ip-config"
    subnet_id = azurerm_subnet.app_gateway_subnet.id
  }

  frontend_port {
    name = "app-gateway-frontend-port-80"
    port = 80
  }

  frontend_port {
    name = "app-gateway-frontend-port-443"
    port = 443
  }

  frontend_ip_configuration {
    name                 = "app-gateway-frontend-ip"
    public_ip_address_id = azurerm_public_ip.app_gateway_pip.id
  }

  backend_address_pool {
    name = "app-gateway-backend-pool"
  }

  backend_http_settings {
    name                  = "app-gateway-backend-http-settings"
    cookie_based_affinity = "Disabled"
    port                  = 80
    protocol              = "Http"
    request_timeout       = 20
  }

  http_listener {
    name                           = "app-gateway-http-listener"
    frontend_ip_configuration_name = "app-gateway-frontend-ip"
    frontend_port_name             = "app-gateway-frontend-port-80"
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = "app-gateway-routing-rule"
    rule_type                  = "Basic"
    http_listener_name         = "app-gateway-http-listener"
    backend_address_pool_name  = "app-gateway-backend-pool"
    backend_http_settings_name = "app-gateway-backend-http-settings"
    priority                   = 10
  }
}

# Chain Application Gateway with Gateway Load Balancer
resource "azurerm_application_gateway_backend_address_pool_address" "gateway_lb_chaining" {
  name                    = "gateway-lb-chain"
  backend_address_pool_id = azurerm_application_gateway.main.backend_address_pool[0].id
  ip_address              = azurerm_lb.gateway_lb.frontend_ip_configuration[0].private_ip_address
}