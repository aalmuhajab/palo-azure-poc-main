#--------------------------------------------------------------
# General Azure Configuration
#--------------------------------------------------------------

variable "azure_region" {
  description = "Azure region to deploy resources (e.g., East US, West Europe)"
  type        = string
  
  validation {
    condition     = can(regex("^[A-Za-z ]+$", var.azure_region))
    error_message = "The azure_region must be a valid Azure region name."
  }
}

variable "availability_zones" {
  description = "List of availability zones to use for the deployment (e.g., [\"1\", \"2\", \"3\"])"
  type        = list(string)
  default     = ["1", "2"]
  
  validation {
    condition     = length(var.availability_zones) >= 2
    error_message = "At least 2 availability zones must be provided."
  }
}

#--------------------------------------------------------------
# Resource Group Configuration
#--------------------------------------------------------------

variable "resource_group_name" {
  description = "Name of the Azure resource group"
  type        = string
}

#--------------------------------------------------------------
# VNet Configuration
#--------------------------------------------------------------

variable "security_vnet_name" {
  description = "Name of the Security VNet (Hub VNet)"
  type        = string
  default     = "security-vnet"
}

variable "security_vnet_cidr" {
  description = "CIDR block for Security VNet (e.g., 10.11.0.0/16)"
  type        = string
  
  validation {
    condition     = can(cidrnetmask(var.security_vnet_cidr))
    error_message = "The security_vnet_cidr must be a valid CIDR block."
  }
}

variable "spoke_a_vnet_name" {
  description = "Name of Spoke VNet A"
  type        = string
  default     = "spoke-a-vnet"
}

variable "spoke_a_vnet_cidr" {
  description = "CIDR block for Spoke VNet A (e.g., 10.12.0.0/16)"
  type        = string
  
  validation {
    condition     = can(cidrnetmask(var.spoke_a_vnet_cidr))
    error_message = "The spoke_a_vnet_cidr must be a valid CIDR block."
  }
}

variable "spoke_b_vnet_name" {
  description = "Name of Spoke VNet B"
  type        = string
  default     = "spoke-b-vnet"
}

variable "spoke_b_vnet_cidr" {
  description = "CIDR block for Spoke VNet B (e.g., 10.13.0.0/16)"
  type        = string
  
  validation {
    condition     = can(cidrnetmask(var.spoke_b_vnet_cidr))
    error_message = "The spoke_b_vnet_cidr must be a valid CIDR block."
  }
}

#--------------------------------------------------------------
# Security VNet Subnet Configuration
#--------------------------------------------------------------

variable "security_vnet_mgmt_subnet_cidrs" {
  description = "CIDR blocks for management subnets in Security VNet"
  type        = list(string)
  
  validation {
    condition     = length(var.security_vnet_mgmt_subnet_cidrs) == 2
    error_message = "Exactly 2 management subnet CIDRs must be provided (one per AZ)."
  }
}

variable "security_vnet_gwlb_subnet_cidrs" {
  description = "CIDR blocks for Gateway Load Balancer subnets in Security VNet"
  type        = list(string)
  
  validation {
    condition     = length(var.security_vnet_gwlb_subnet_cidrs) == 2
    error_message = "Exactly 2 Gateway Load Balancer subnet CIDRs must be provided (one per AZ)."
  }
}

variable "security_vnet_public_subnet_cidrs" {
  description = "CIDR blocks for public subnets in Security VNet"
  type        = list(string)
  
  validation {
    condition     = length(var.security_vnet_public_subnet_cidrs) == 2
    error_message = "Exactly 2 public subnet CIDRs must be provided (one per AZ)."
  }
}

variable "security_vnet_gateway_subnet_cidr" {
  description = "CIDR block for Gateway subnet in Security VNet (for VPN/ExpressRoute gateway)"
  type        = string
  
  validation {
    condition     = can(cidrnetmask(var.security_vnet_gateway_subnet_cidr))
    error_message = "The gateway subnet CIDR must be a valid CIDR block."
  }
}

#--------------------------------------------------------------
# Spoke VNet Subnet Configuration
#--------------------------------------------------------------

variable "spoke_a_app_subnet_cidrs" {
  description = "CIDR blocks for app subnets in Spoke VNet A"
  type        = list(string)
  
  validation {
    condition     = length(var.spoke_a_app_subnet_cidrs) == 2
    error_message = "Exactly 2 app subnet CIDRs must be provided for Spoke VNet A (one per AZ)."
  }
}

variable "spoke_b_app_subnet_cidrs" {
  description = "CIDR blocks for app subnets in Spoke VNet B"
  type        = list(string)
  
  validation {
    condition     = length(var.spoke_b_app_subnet_cidrs) == 2
    error_message = "Exactly 2 app subnet CIDRs must be provided for Spoke VNet B (one per AZ)."
  }
}

#--------------------------------------------------------------
# Palo Alto Firewall Configuration
#--------------------------------------------------------------

variable "palo_vm_size" {
  description = "Azure VM size for Palo Alto VM-Series firewall (e.g., Standard_D3_v2, Standard_D4s_v3)"
  type        = string
  default     = "Standard_D3_v2"
  
  validation {
    condition = contains([
      "Standard_D3_v2", "Standard_D4_v2", "Standard_D5_v2",
      "Standard_D4s_v3", "Standard_D8s_v3", "Standard_D16s_v3"
    ], var.palo_vm_size)
    error_message = "The palo_vm_size must be one of the supported VM sizes for Palo Alto firewalls."
  }
}

variable "palo_version" {
  description = "Palo Alto VM-Series version (e.g., 10.2.3, 11.0.1)"
  type        = string
  default     = "10.2.3"
}

variable "palo_sku" {
  description = "Palo Alto VM-Series SKU (byol, bundle1, bundle2)"
  type        = string
  default     = "byol"
  
  validation {
    condition     = contains(["byol", "bundle1", "bundle2"], var.palo_sku)
    error_message = "The palo_sku must be one of: byol, bundle1, bundle2."
  }
}

variable "admin_username" {
  description = "Admin username for VM-Series firewalls"
  type        = string
  default     = "panadmin"
}

variable "admin_password" {
  description = "Admin password for VM-Series firewalls (leave empty to auto-generate)"
  type        = string
  default     = ""
  sensitive   = true
}

#--------------------------------------------------------------
# Bootstrap Configuration
#--------------------------------------------------------------

variable "bootstrap_storage_account" {
  description = "Azure Storage Account name for Palo Alto bootstrap configuration (must be globally unique)"
  type        = string
}

variable "bootstrap_share_name" {
  description = "File share name for bootstrap configuration"
  type        = string
  default     = "bootstrap"
}

#--------------------------------------------------------------
# Tags Configuration
#--------------------------------------------------------------

variable "common_tags" {
  description = "Map of common tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "environment" {
  description = "Environment name (e.g., dev, test, prod)"
  type        = string
  default     = "dev"
  
  validation {
    condition     = contains(["dev", "test", "stage", "prod"], var.environment)
    error_message = "The environment must be one of: dev, test, stage, prod."
  }
}

variable "project" {
  description = "Project name for resource naming and tagging"
  type        = string
  default     = "palo-azure-inspection"
}