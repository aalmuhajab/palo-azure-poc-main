# Let me analyze the AWS architecture and create the Azure equivalent
# First, let me create a mapping document showing the AWS to Azure resource mappings

architecture_mapping = {
    "AWS Resources": {
        "VPC": "Azure Virtual Network (VNet)",
        "Subnet": "Subnet",
        "Internet Gateway": "NAT Gateway or VNet Gateway", 
        "Transit Gateway": "Virtual WAN Hub or VNet Peering with routing",
        "Gateway Load Balancer (GWLB)": "Azure Gateway Load Balancer",
        "EC2 Instance": "Virtual Machine",
        "S3 Bucket": "Azure Storage Account (Blob)",
        "Security Group": "Network Security Group (NSG)",
        "Route Table": "Route Table",
        "Elastic IP": "Public IP Address"
    },
    "Architecture Components": {
        "Security VPC": "Hub VNet (containing firewalls and load balancer)",
        "Spoke VPCs": "Spoke VNets",
        "Transit Gateway": "Azure Virtual WAN Hub or Hub-Spoke with User-Defined Routes",
        "GWLB Endpoints": "Gateway Load Balancer with chaining",
        "VM-Series Management": "VM-Series with Azure managed identity",
        "Bootstrap from S3": "Bootstrap from Azure Storage Account"
    },
    "Traffic Flows": {
        "Inbound (Internet to Apps)": "Internet → Public Load Balancer → Gateway LB → Firewall → Spoke VNet → App",
        "Outbound (Apps to Internet)": "App → Hub VNet → Gateway LB → Firewall → NAT Gateway → Internet", 
        "East-West (Between Apps)": "App in Spoke A → Hub VNet → Gateway LB → Firewall → Spoke VNet B → App"
    }
}

print("AWS to Azure Architecture Mapping")
print("=" * 50)

for category, mappings in architecture_mapping.items():
    print(f"\n{category}:")
    print("-" * len(category))
    for aws_resource, azure_equivalent in mappings.items():
        print(f"  {aws_resource:<25} → {azure_equivalent}")