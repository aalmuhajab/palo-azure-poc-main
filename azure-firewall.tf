#--------------------------------------------------------------
# Palo Alto VM-Series Firewalls
#--------------------------------------------------------------

# Get the Palo Alto VM-Series image
data "azurerm_platform_image" "palo_alto" {
  location  = azurerm_resource_group.main.location
  publisher = "paloaltonetworks"
  offer     = "vmseries-flex"
  sku       = var.palo_sku
  version   = "latest"
}

# User-assigned managed identity for VM-Series
resource "azurerm_user_assigned_identity" "fw_identity" {
  name                = "${local.resource_prefix}-fw-identity"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = local.common_tags
}

# Role assignment for storage account access
resource "azurerm_role_assignment" "fw_storage_access" {
  scope                = azurerm_storage_account.bootstrap.id
  role_definition_name = "Storage File Data SMB Share Contributor"
  principal_id         = azurerm_user_assigned_identity.fw_identity.principal_id
}

# VM-Series firewall instances
resource "azurerm_linux_virtual_machine" "palo_alto_fw" {
  count                           = local.firewall_count
  name                            = "${local.resource_prefix}-fw-${count.index + 1}"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  size                            = var.palo_vm_size
  zone                            = local.azs[count.index]
  disable_password_authentication = false
  tags                            = local.common_tags

  # Network interface ordering is important for PAN-OS
  network_interface_ids = [
    azurerm_network_interface.fw_mgmt_nic[count.index].id,
    azurerm_network_interface.fw_private_nic[count.index].id,
    azurerm_network_interface.fw_public_nic[count.index].id
  ]

  # Primary network interface must be first
  primary_network_interface_id = azurerm_network_interface.fw_mgmt_nic[count.index].id

  admin_username = var.admin_username
  admin_password = var.admin_password != "" ? var.admin_password : random_password.palo_admin_password[0].result

  source_image_reference {
    publisher = data.azurerm_platform_image.palo_alto.publisher
    offer     = data.azurerm_platform_image.palo_alto.offer
    sku       = data.azurerm_platform_image.palo_alto.sku
    version   = data.azurerm_platform_image.palo_alto.version
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
    name                 = "${local.resource_prefix}-fw-${count.index + 1}-os-disk"
  }

  # Managed identity
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.fw_identity.id]
  }

  # Bootstrap configuration
  custom_data = base64encode(templatefile("${path.module}/bootstrap/init-cfg.txt.tpl", {
    hostname         = "${local.resource_prefix}-fw-${count.index + 1}"
    storage_account  = azurerm_storage_account.bootstrap.name
    file_share      = azurerm_storage_share.bootstrap.name
  }))

  # Plan information for marketplace image
  plan {
    name      = data.azurerm_platform_image.palo_alto.sku
    product   = data.azurerm_platform_image.palo_alto.offer
    publisher = data.azurerm_platform_image.palo_alto.publisher
  }

  depends_on = [
    azurerm_role_assignment.fw_storage_access,
    azurerm_storage_share_file.init_cfg,
    azurerm_storage_share_file.bootstrap_xml
  ]
}

#--------------------------------------------------------------
# Gateway Load Balancer
#--------------------------------------------------------------

resource "azurerm_lb" "gateway_lb" {
  name                = "${local.resource_prefix}-gateway-lb"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "Gateway"
  tags                = local.common_tags

  frontend_ip_configuration {
    name      = "gateway-lb-frontend"
    subnet_id = azurerm_subnet.gwlb_subnets[0].id
  }
}

# Backend pool for Gateway Load Balancer
resource "azurerm_lb_backend_address_pool" "gateway_lb_pool" {
  name            = "gateway-lb-backend-pool"
  loadbalancer_id = azurerm_lb.gateway_lb.id
  tunnel_interface {
    identifier = 800
    type       = "Internal"
    protocol   = "VXLAN"
    port       = 10800
  }
  tunnel_interface {
    identifier = 801
    type       = "External"
    protocol   = "VXLAN"  
    port       = 10801
  }
}

# Add VM-Series instances to the backend pool
resource "azurerm_lb_backend_address_pool_address" "gateway_lb_backend_addresses" {
  count                   = local.firewall_count
  name                    = "fw-${count.index + 1}-backend-address"
  backend_address_pool_id = azurerm_lb_backend_address_pool.gateway_lb_pool.id
  virtual_network_id      = azurerm_virtual_network.security_vnet.id
  ip_address              = azurerm_network_interface.fw_private_nic[count.index].private_ip_address
}

# Health probe for Gateway Load Balancer
resource "azurerm_lb_probe" "gateway_lb_probe" {
  name            = "tcp-probe"
  loadbalancer_id = azurerm_lb.gateway_lb.id
  protocol        = "Tcp"
  port            = 80
  interval_in_seconds = 5
  number_of_probes    = 2
}

# Load balancing rule
resource "azurerm_lb_rule" "gateway_lb_rule" {
  name                           = "gateway-lb-rule"
  loadbalancer_id                = azurerm_lb.gateway_lb.id
  protocol                       = "All"
  frontend_port                  = 0
  backend_port                   = 0
  frontend_ip_configuration_name = "gateway-lb-frontend"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.gateway_lb_pool.id]
  probe_id                       = azurerm_lb_probe.gateway_lb_probe.id
  load_distribution              = "Default"
}

#--------------------------------------------------------------
# Public Load Balancer for Inbound Traffic
#--------------------------------------------------------------

# Public IP for public load balancer
resource "azurerm_public_ip" "public_lb_pip" {
  name                = "${local.resource_prefix}-public-lb-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

# Public Load Balancer
resource "azurerm_lb" "public_lb" {
  name                = "${local.resource_prefix}-public-lb"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "Standard"
  tags                = local.common_tags

  frontend_ip_configuration {
    name                 = "public-lb-frontend"
    public_ip_address_id = azurerm_public_ip.public_lb_pip.id
  }
}

# Backend pool for public load balancer
resource "azurerm_lb_backend_address_pool" "public_lb_pool" {
  name            = "public-lb-backend-pool"
  loadbalancer_id = azurerm_lb.public_lb.id
}

# Add VM-Series public interfaces to public load balancer backend pool
resource "azurerm_lb_backend_address_pool_address" "public_lb_backend_addresses" {
  count                   = local.firewall_count
  name                    = "fw-${count.index + 1}-public-address"
  backend_address_pool_id = azurerm_lb_backend_address_pool.public_lb_pool.id
  virtual_network_id      = azurerm_virtual_network.security_vnet.id
  ip_address              = azurerm_network_interface.fw_public_nic[count.index].private_ip_address
}

# Health probe for public load balancer
resource "azurerm_lb_probe" "public_lb_probe" {
  name            = "http-probe"
  loadbalancer_id = azurerm_lb.public_lb.id
  protocol        = "Http"
  port            = 80
  request_path    = "/"
}

# Load balancing rule for HTTP traffic
resource "azurerm_lb_rule" "public_lb_http_rule" {
  name                           = "http-rule"
  loadbalancer_id                = azurerm_lb.public_lb.id
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 80
  frontend_ip_configuration_name = "public-lb-frontend"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.public_lb_pool.id]
  probe_id                       = azurerm_lb_probe.public_lb_probe.id
}

# Load balancing rule for HTTPS traffic
resource "azurerm_lb_rule" "public_lb_https_rule" {
  name                           = "https-rule"
  loadbalancer_id                = azurerm_lb.public_lb.id
  protocol                       = "Tcp"
  frontend_port                  = 443
  backend_port                   = 443
  frontend_ip_configuration_name = "public-lb-frontend"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.public_lb_pool.id]
  probe_id                       = azurerm_lb_probe.public_lb_probe.id
}