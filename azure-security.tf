#--------------------------------------------------------------
# Storage Account for Bootstrap Configuration
#--------------------------------------------------------------

resource "azurerm_storage_account" "bootstrap" {
  name                     = var.bootstrap_storage_account
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"
  
  tags = local.common_tags
}

resource "azurerm_storage_share" "bootstrap" {
  name                 = var.bootstrap_share_name
  storage_account_name = azurerm_storage_account.bootstrap.name
  quota                = 1
}

# Bootstrap directory structure
resource "azurerm_storage_share_directory" "config" {
  name                 = "config"
  share_name          = azurerm_storage_share.bootstrap.name
  storage_account_name = azurerm_storage_account.bootstrap.name
}

resource "azurerm_storage_share_directory" "content" {
  name                 = "content"
  share_name          = azurerm_storage_share.bootstrap.name
  storage_account_name = azurerm_storage_account.bootstrap.name
}

resource "azurerm_storage_share_directory" "license" {
  name                 = "license"
  share_name          = azurerm_storage_share.bootstrap.name
  storage_account_name = azurerm_storage_account.bootstrap.name
}

resource "azurerm_storage_share_directory" "software" {
  name                 = "software"
  share_name          = azurerm_storage_share.bootstrap.name
  storage_account_name = azurerm_storage_account.bootstrap.name
}

# Bootstrap configuration files
resource "azurerm_storage_share_file" "init_cfg" {
  name             = "init-cfg.txt"
  storage_account_name = azurerm_storage_account.bootstrap.name
  storage_share_name   = azurerm_storage_share.bootstrap.name
  path             = "config"
  source_content   = templatefile("${path.module}/bootstrap/init-cfg.txt", {
    hostname = "vm-series-fw"
  })
}

resource "azurerm_storage_share_file" "bootstrap_xml" {
  name             = "bootstrap.xml"
  storage_account_name = azurerm_storage_account.bootstrap.name
  storage_share_name   = azurerm_storage_share.bootstrap.name
  path             = "config"
  source           = "${path.module}/bootstrap/bootstrap.xml"
}

#--------------------------------------------------------------
# Network Security Groups
#--------------------------------------------------------------

# NSG for Management interfaces
resource "azurerm_network_security_group" "mgmt_nsg" {
  name                = "${local.resource_prefix}-mgmt-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  security_rule {
    name                       = "Allow-HTTPS"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-SSH"
    priority                   = 1002
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-ICMP"
    priority                   = 1003
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Icmp"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

# NSG for Dataplane interfaces (allow all)
resource "azurerm_network_security_group" "dataplane_nsg" {
  name                = "${local.resource_prefix}-dataplane-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  security_rule {
    name                       = "Allow-All-Inbound"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-All-Outbound"
    priority                   = 1001
    direction                  = "Outbound"
    access                     = "Allow"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

#--------------------------------------------------------------
# Public IP Addresses
#--------------------------------------------------------------

# Public IPs for VM-Series management interfaces
resource "azurerm_public_ip" "fw_mgmt_pip" {
  count               = local.firewall_count
  name                = "${local.resource_prefix}-fw-${count.index + 1}-mgmt-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = [local.azs[count.index]]
  tags                = local.common_tags
}

# Public IPs for VM-Series public dataplane interfaces
resource "azurerm_public_ip" "fw_public_pip" {
  count               = local.firewall_count
  name                = "${local.resource_prefix}-fw-${count.index + 1}-public-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = [local.azs[count.index]]
  tags                = local.common_tags
}

#--------------------------------------------------------------
# Network Interfaces for VM-Series
#--------------------------------------------------------------

# Management interfaces
resource "azurerm_network_interface" "fw_mgmt_nic" {
  count                         = local.firewall_count
  name                          = "${local.resource_prefix}-fw-${count.index + 1}-mgmt-nic"
  location                      = azurerm_resource_group.main.location
  resource_group_name           = azurerm_resource_group.main.name
  enable_ip_forwarding          = false
  enable_accelerated_networking = false
  tags                          = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.mgmt_subnets[count.index].id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.fw_mgmt_pip[count.index].id
  }
}

# Private dataplane interfaces (for Gateway Load Balancer)
resource "azurerm_network_interface" "fw_private_nic" {
  count                         = local.firewall_count
  name                          = "${local.resource_prefix}-fw-${count.index + 1}-private-nic"
  location                      = azurerm_resource_group.main.location
  resource_group_name           = azurerm_resource_group.main.name
  enable_ip_forwarding          = true
  enable_accelerated_networking = true
  tags                          = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.gwlb_subnets[count.index].id
    private_ip_address_allocation = "Dynamic"
  }
}

# Public dataplane interfaces
resource "azurerm_network_interface" "fw_public_nic" {
  count                         = local.firewall_count
  name                          = "${local.resource_prefix}-fw-${count.index + 1}-public-nic"
  location                      = azurerm_resource_group.main.location
  resource_group_name           = azurerm_resource_group.main.name
  enable_ip_forwarding          = true
  enable_accelerated_networking = true
  tags                          = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.public_subnets[count.index].id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.fw_public_pip[count.index].id
  }
}

# Associate NSGs with network interfaces
resource "azurerm_network_interface_security_group_association" "fw_mgmt_nsg_assoc" {
  count                     = local.firewall_count
  network_interface_id      = azurerm_network_interface.fw_mgmt_nic[count.index].id
  network_security_group_id = azurerm_network_security_group.mgmt_nsg.id
}

resource "azurerm_network_interface_security_group_association" "fw_private_nsg_assoc" {
  count                     = local.firewall_count
  network_interface_id      = azurerm_network_interface.fw_private_nic[count.index].id
  network_security_group_id = azurerm_network_security_group.dataplane_nsg.id
}

resource "azurerm_network_interface_security_group_association" "fw_public_nsg_assoc" {
  count                     = local.firewall_count
  network_interface_id      = azurerm_network_interface.fw_public_nic[count.index].id
  network_security_group_id = azurerm_network_security_group.dataplane_nsg.id
}