# Azure Palo Alto VM-Series Centralized Inspection Architecture

This Terraform project provides a template for deploying a centralized security inspection architecture in Microsoft Azure using Palo Alto VM-Series firewalls. This is a conversion of the AWS centralized inspection architecture to Azure equivalent services.

## Architecture Overview

The architecture creates a hub-spoke topology with:

- **Hub VNet (Security VNet)**: Contains VM-Series firewalls, Gateway Load Balancer, and routing infrastructure
- **Spoke VNets**: Application workload networks that peer with the hub
- **Centralized Inspection**: All traffic (east-west, north-south) is inspected by firewalls in the hub

### Key Azure Components

| AWS Service | Azure Equivalent | Purpose |
|-------------|------------------|---------|
| VPC | Virtual Network (VNet) | Network isolation |
| Transit Gateway | VNet Peering + User-Defined Routes | Inter-VNet routing |
| Gateway Load Balancer | Azure Gateway Load Balancer | Load balancing to firewalls |
| EC2 Instance | Virtual Machine | VM-Series firewall instances |
| S3 Bucket | Storage Account (File Share) | Bootstrap configuration |
| Security Groups | Network Security Groups | Traffic filtering |

## Architecture Design

### Traffic Flows

#### Inbound Traffic (Internet to Applications)
```
Internet → Application Gateway → Gateway Load Balancer → VM-Series Firewall → Spoke VNet → Application
```

#### Outbound Traffic (Applications to Internet)
```
Application → Spoke VNet → Gateway Load Balancer → VM-Series Firewall → NAT Gateway → Internet
```

#### East-West Traffic (Between Applications)
```
App in Spoke A → Hub VNet → Gateway Load Balancer → VM-Series Firewall → Spoke VNet B → App in Spoke B
```

### Network Components

1. **Hub VNet (Security VNet)**:
   - Management subnets for VM-Series management interfaces
   - Gateway Load Balancer subnets for firewall private dataplane interfaces
   - Public subnets for firewall public dataplane interfaces
   - Gateway subnet for VPN/ExpressRoute connectivity (optional)

2. **Spoke VNets**:
   - Application subnets for workloads
   - Peered with Hub VNet with custom routing

3. **VM-Series Firewalls**:
   - Deployed across availability zones for high availability
   - Three network interfaces: management, private dataplane, public dataplane
   - Bootstrap configuration from Azure Storage Account

4. **Load Balancing**:
   - Gateway Load Balancer for transparent traffic inspection
   - Public Load Balancer for inbound internet traffic
   - Application Gateway for advanced L7 load balancing (optional)

## Prerequisites

1. Azure subscription with appropriate permissions
2. Terraform v1.0.0 or newer
3. Azure CLI installed and configured
4. Accept Palo Alto Networks VM-Series marketplace terms

## Pre-Deployment Setup

### 1. Azure CLI Authentication

```bash
# Login to Azure
az login

# Set your subscription (if you have multiple)
az account set --subscription "your-subscription-id"

# Verify your current subscription
az account show
```

### 2. Accept Marketplace Terms

Accept the Azure Marketplace terms for VM-Series images:

```bash
# For BYOL
az vm image terms accept --publisher paloaltonetworks --offer vmseries-flex --plan byol

# For Bundle 1 (if using)
az vm image terms accept --publisher paloaltonetworks --offer vmseries-flex --plan bundle1

# For Bundle 2 (if using) 
az vm image terms accept --publisher paloaltonetworks --offer vmseries-flex --plan bundle2
```

### 3. Create terraform.tfvars

Copy the example file and customize:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` with your specific values:

```hcl
# General Configuration
azure_region        = "East US"
availability_zones  = ["1", "2"]
resource_group_name = "palo-azure-inspection-rg"

# VNet Configuration
security_vnet_cidr = "10.11.0.0/16"
spoke_a_vnet_cidr  = "10.12.0.0/16" 
spoke_b_vnet_cidr  = "10.13.0.0/16"

# Subnet Configuration
security_vnet_mgmt_subnet_cidrs   = ["10.11.0.0/24", "10.11.1.0/24"]
security_vnet_gwlb_subnet_cidrs   = ["10.11.2.0/24", "10.11.3.0/24"]
security_vnet_public_subnet_cidrs = ["10.11.4.0/24", "10.11.5.0/24"]
security_vnet_gateway_subnet_cidr = "10.11.6.0/24"

spoke_a_app_subnet_cidrs = ["10.12.0.0/24", "10.12.1.0/24"]
spoke_b_app_subnet_cidrs = ["10.13.0.0/24", "10.13.1.0/24"]

# Palo Alto Configuration
palo_vm_size   = "Standard_D3_v2"
palo_sku      = "byol"
admin_username = "panadmin"
admin_password = ""  # Leave empty to auto-generate

# Bootstrap Configuration (must be globally unique)
bootstrap_storage_account = "palobootstrap12345"
bootstrap_share_name     = "bootstrap"

# Tags
environment = "dev"
project     = "palo-azure-inspection"

common_tags = {
  Owner         = "NetworkTeam"
  Department    = "Security"
  Application   = "Palo Alto Firewall"
  CostCenter    = "12345"
  BusinessUnit  = "IT Security"
}
```

## Deployment

### Standard Terraform Deployment

```bash
# Initialize Terraform
terraform init

# Review the deployment plan
terraform plan

# Deploy the infrastructure
terraform apply
```

The deployment takes approximately 15-20 minutes to complete.

### Terraform Cloud Deployment

1. Create a workspace in Terraform Cloud
2. Connect to your repository
3. Set variables in the Terraform Cloud workspace:
   - Add all variables from terraform.tfvars as Terraform variables
   - Add Azure authentication as environment variables:
     - `ARM_CLIENT_ID`
     - `ARM_CLIENT_SECRET` 
     - `ARM_SUBSCRIPTION_ID`
     - `ARM_TENANT_ID`
4. Queue and apply the plan

## Post-Deployment Configuration

### 1. Access VM-Series Management

Get management IPs:
```bash
terraform output palo_alto_firewall_management_ips
terraform output palo_alto_firewall_management_urls
```

Access via HTTPS: `https://<management-ip>`

Get credentials:
```bash
terraform output palo_alto_admin_username
terraform output -raw palo_alto_admin_password
```

### 2. Verify Bootstrap Configuration

- Check that interfaces are correctly mapped:
  - `ethernet1/1`: Private dataplane (connects to Gateway Load Balancer)
  - `ethernet1/2`: Public dataplane 
  - Management: Dedicated management interface

### 3. Configure Security Policies

The bootstrap includes basic configuration:
- Allow-all security rule (customize as needed)
- Outbound NAT rule for internet access
- Interface and zone configuration

### 4. Test Traffic Flows

Deploy test VMs in spoke VNets and verify:
- East-west communication between spokes
- Outbound internet access through firewalls
- Inbound access through load balancers

## Key Differences from AWS Version

### Architecture Changes

1. **Routing**: Uses VNet peering with User-Defined Routes instead of Transit Gateway
2. **Load Balancing**: Azure Gateway Load Balancer with VXLAN tunneling
3. **Bootstrap**: Uses Azure Storage Account File Shares instead of S3
4. **NAT**: Uses Azure NAT Gateway instead of Internet Gateway
5. **Zones**: Azure Availability Zones for high availability

### Service Mappings

| Function | AWS | Azure |
|----------|-----|-------|
| Network Isolation | VPC | Virtual Network |
| Inter-network Routing | Transit Gateway | VNet Peering + UDRs |
| Transparent Load Balancing | Gateway Load Balancer | Gateway Load Balancer |
| Firewall Bootstrap | S3 Bucket | Storage Account File Share |
| Internet Access | Internet Gateway | NAT Gateway |
| Public Load Balancing | ALB/NLB | Load Balancer/App Gateway |

### Configuration Differences

1. **Interface Mapping**: Similar 3-interface design but uses Azure network interface resources
2. **Bootstrap Method**: Uses Azure File Shares with managed identity access
3. **Availability**: Uses Azure Availability Zones instead of AWS AZs
4. **Security**: Uses Network Security Groups instead of Security Groups

## Monitoring and Management

### Built-in Monitoring
- Azure Monitor integration for VM-Series metrics
- Network Security Group flow logs
- Load Balancer health probe monitoring

### Centralized Management
- Deploy Panorama for centralized firewall management
- Use Azure Sentinel for SIEM integration
- Implement Azure Policy for compliance

## Troubleshooting

### Common Issues

1. **Bootstrap Failures**:
   - Verify storage account permissions
   - Check managed identity role assignments
   - Ensure bootstrap files are correctly uploaded

2. **Connectivity Issues**:
   - Verify route tables and User-Defined Routes
   - Check Network Security Group rules
   - Confirm Gateway Load Balancer health probes

3. **Marketplace Terms**:
   - Ensure VM-Series marketplace terms are accepted
   - Verify correct publisher/offer/sku combination

### Debugging Commands

```bash
# Check resource status
az resource list --resource-group <resource-group-name> --output table

# View route tables
az network route-table route list --resource-group <rg> --route-table-name <rt-name>

# Check VM status
az vm list --resource-group <rg> --show-details --output table

# View load balancer status
az network lb show --resource-group <rg> --name <lb-name>
```

## Clean Up

```bash
# Destroy all resources
terraform destroy

# Force deletion if needed
az group delete --resource-group <resource-group-name> --yes --no-wait
```

## Security Considerations

1. **Network Security Groups**: Restrict management access to specific IP ranges
2. **Key Management**: Use Azure Key Vault for sensitive configuration
3. **Bootstrap Security**: Secure storage account access with managed identities
4. **Monitoring**: Enable Azure Monitor and Security Center recommendations

## Cost Optimization

1. **VM Sizing**: Start with Standard_D3_v2 and scale based on performance needs
2. **Storage**: Use Standard LRS for bootstrap storage
3. **Load Balancer**: Gateway Load Balancer pricing is based on processed data
4. **Licensing**: Consider Bundle SKUs vs BYOL based on usage patterns

## Support and Documentation

- [Palo Alto Networks VM-Series on Azure Documentation](https://docs.paloaltonetworks.com/vm-series/10-1/vm-series-deployment/set-up-the-vm-series-firewall-on-azure)
- [Azure Gateway Load Balancer Documentation](https://learn.microsoft.com/en-us/azure/load-balancer/gateway-overview)
- [Azure Virtual Network Documentation](https://learn.microsoft.com/en-us/azure/virtual-network/)

This architecture provides a robust, scalable, and secure foundation for centralized security inspection in Azure environments.