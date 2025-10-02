# Output values for the Azure deployment
output "resource_group_name" {
  description = "Name of the resource group"
  value       = azurerm_resource_group.main.name
}

output "security_vnet_id" {
  description = "ID of the Security VNet (Hub VNet)"
  value       = azurerm_virtual_network.security_vnet.id
}

output "spoke_a_vnet_id" {
  description = "ID of Spoke VNet A"
  value       = azurerm_virtual_network.spoke_a_vnet.id
}

output "spoke_b_vnet_id" {
  description = "ID of Spoke VNet B"
  value       = azurerm_virtual_network.spoke_b_vnet.id
}

output "palo_alto_firewall_management_ips" {
  description = "Management public IPs of the Palo Alto VM-Series firewalls"
  value       = azurerm_public_ip.fw_mgmt_pip[*].ip_address
}

output "palo_alto_firewall_management_urls" {
  description = "Management URLs for Palo Alto VM-Series firewalls"
  value       = [for ip in azurerm_public_ip.fw_mgmt_pip : "https://${ip.ip_address}"]
}

output "palo_alto_firewall_public_ips" {
  description = "Public dataplane IPs of the Palo Alto VM-Series firewalls"
  value       = azurerm_public_ip.fw_public_pip[*].ip_address
}

output "palo_alto_admin_username" {
  description = "Admin username for Palo Alto VM-Series firewalls"
  value       = var.admin_username
}

output "palo_alto_admin_password" {
  description = "Admin password for Palo Alto VM-Series firewalls"
  value       = var.admin_password != "" ? var.admin_password : random_password.palo_admin_password[0].result
  sensitive   = true
}

output "gateway_load_balancer_id" {
  description = "ID of the Gateway Load Balancer"
  value       = azurerm_lb.gateway_lb.id
}

output "gateway_load_balancer_frontend_ip" {
  description = "Frontend IP address of the Gateway Load Balancer"
  value       = azurerm_lb.gateway_lb.frontend_ip_configuration[0].private_ip_address
}

output "public_load_balancer_ip" {
  description = "Public IP address of the public load balancer"
  value       = azurerm_public_ip.public_lb_pip.ip_address
}

output "application_gateway_ip" {
  description = "Public IP address of the Application Gateway"
  value       = azurerm_public_ip.app_gateway_pip.ip_address
}

output "nat_gateway_ip" {
  description = "Public IP address of the NAT Gateway"
  value       = azurerm_public_ip.nat_gateway_pip.ip_address
}

output "bootstrap_storage_account_name" {
  description = "Name of the bootstrap storage account"
  value       = azurerm_storage_account.bootstrap.name
}

output "bootstrap_file_share_name" {
  description = "Name of the bootstrap file share"
  value       = azurerm_storage_share.bootstrap.name
}

# Security-related outputs
output "management_nsg_id" {
  description = "ID of the management network security group"
  value       = azurerm_network_security_group.mgmt_nsg.id
}

output "dataplane_nsg_id" {
  description = "ID of the dataplane network security group"
  value       = azurerm_network_security_group.dataplane_nsg.id
}

# Network information
output "security_vnet_subnets" {
  description = "Information about Security VNet subnets"
  value = {
    management_subnets = {
      for i, subnet in azurerm_subnet.mgmt_subnets : 
      "mgmt-subnet-${i + 1}" => {
        id            = subnet.id
        address_prefix = subnet.address_prefixes[0]
      }
    }
    gwlb_subnets = {
      for i, subnet in azurerm_subnet.gwlb_subnets :
      "gwlb-subnet-${i + 1}" => {
        id            = subnet.id
        address_prefix = subnet.address_prefixes[0]
      }
    }
    public_subnets = {
      for i, subnet in azurerm_subnet.public_subnets :
      "public-subnet-${i + 1}" => {
        id            = subnet.id
        address_prefix = subnet.address_prefixes[0]
      }
    }
  }
}

output "spoke_vnet_subnets" {
  description = "Information about Spoke VNet subnets"
  value = {
    spoke_a_subnets = {
      for i, subnet in azurerm_subnet.spoke_a_app_subnets :
      "app-subnet-${i + 1}" => {
        id            = subnet.id
        address_prefix = subnet.address_prefixes[0]
      }
    }
    spoke_b_subnets = {
      for i, subnet in azurerm_subnet.spoke_b_app_subnets :
      "app-subnet-${i + 1}" => {
        id            = subnet.id
        address_prefix = subnet.address_prefixes[0]
      }
    }
  }
}