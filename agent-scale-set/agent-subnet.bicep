@description('Azure region for all networking resources.')
param location string

@description('Name of the existing virtual network to attach the subnet to.')
param vnetName string

@description('Subnet name for the agent VMSS.')
param subnetName string

@description('Network security group name.')
param nsgName string

@description('NAT gateway name (provides IPv4 outbound egress).')
param natGatewayName string

@description('Public IP name used by the NAT gateway. Must be globally unique within the subscription.')
param natPipName string

@description('IPv4 subnet prefix, e.g. 10.<gg>.<vv>.<ss>/27.')
param subnetPrefixV4 string

@description('IPv6 subnet prefix (always /64), e.g. fd<gg>:<gggg>:<gggg>:<vv><ss>::/64.')
param subnetPrefixV6 string

@description('Resource tags.')
param tags object

@description('Open inbound ICMPv4, ICMPv6, and SSH from anywhere. Disable for production.')
param unsafe bool = true

var unsafeInboundRules = [
  {
    name: 'Allow-ICMPv4-In'
    properties: {
      description: 'Inbound ICMPv4 (ping, traceroute, PMTUD) from anywhere.'
      access: 'Allow'
      direction: 'Inbound'
      priority: 1000
      protocol: 'Icmp'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: '*'
      destinationPortRange: '*'
    }
  }
  {
    name: 'Allow-ICMPv6-In'
    properties: {
      description: 'Inbound ICMPv6 (ping, neighbour discovery, PMTUD) from anywhere.'
      access: 'Allow'
      direction: 'Inbound'
      priority: 1010
      protocol: 'Icmpv6'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: '*'
      destinationPortRange: '*'
    }
  }
  {
    name: 'Allow-SSH-In'
    properties: {
      description: 'Inbound SSH from anywhere.'
      access: 'Allow'
      direction: 'Inbound'
      priority: 1020
      protocol: 'Tcp'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: '*'
      destinationPortRange: '22'
    }
  }
]

var outboundRules = [
  {
    // Agent control-plane traffic to Azure DevOps services (TFS, Pipelines, artefacts, etc.).
    name: 'Allow-AzureDevOps-HTTPS-Out'
    properties: {
      description: 'Outbound HTTPS to Azure DevOps service tag (agent registration, job polling, log upload).'
      access: 'Allow'
      direction: 'Outbound'
      priority: 100
      protocol: 'Tcp'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: 'AzureDevOps'
      destinationPortRange: '443'
    }
  }
  {
    // General HTTPS to anywhere - package feeds, container registries, GitHub, etc.
    name: 'Allow-Internet-HTTPS-Out'
    properties: {
      description: 'Outbound HTTPS for package downloads (apt, npm, NuGet, pip, container registries, GitHub).'
      access: 'Allow'
      direction: 'Outbound'
      priority: 110
      protocol: 'Tcp'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: 'Internet'
      destinationPortRange: '443'
    }
  }
  {
    // HTTP fallback - many Ubuntu/Debian mirrors and CRL/OCSP endpoints still use port 80.
    name: 'Allow-Internet-HTTP-Out'
    properties: {
      description: 'Outbound HTTP for OS package mirrors, CRL/OCSP responders, and redirectors.'
      access: 'Allow'
      direction: 'Outbound'
      priority: 120
      protocol: 'Tcp'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: 'Internet'
      destinationPortRange: '80'
    }
  }
  {
    name: 'Allow-ICMPv4-Out'
    properties: {
      description: 'Outbound ICMPv4 (ping, traceroute, PMTUD) to anywhere.'
      access: 'Allow'
      direction: 'Outbound'
      priority: 1000
      protocol: 'Icmp'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: '*'
      destinationPortRange: '*'
    }
  }
  {
    name: 'Allow-ICMPv6-Out'
    properties: {
      description: 'Outbound ICMPv6 (ping, neighbour discovery, PMTUD) to anywhere.'
      access: 'Allow'
      direction: 'Outbound'
      priority: 1010
      protocol: 'Icmpv6'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: '*'
      destinationPortRange: '*'
    }
  }
  {
    name: 'Deny-All-Out'
    properties: {
      description: 'Override the default AllowInternetOutbound; only the explicit allows above may egress.'
      access: 'Deny'
      direction: 'Outbound'
      priority: 4000
      protocol: '*'
      sourceAddressPrefix: '*'
      sourcePortRange: '*'
      destinationAddressPrefix: '*'
      destinationPortRange: '*'
    }
  }
]

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: vnetName
}

resource natPip 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: natPipName
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAddressVersion: 'IPv4'
    publicIPAllocationMethod: 'Static'
    idleTimeoutInMinutes: 4
  }
}

resource natGateway 'Microsoft.Network/natGateways@2024-05-01' = {
  name: natGatewayName
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    idleTimeoutInMinutes: 4
    publicIpAddresses: [
      {
        id: natPip.id
      }
    ]
  }
}

resource nsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: nsgName
  location: location
  tags: tags
  properties: {
    securityRules: concat(outboundRules, unsafe ? unsafeInboundRules : [])
  }
}

resource subnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: vnet
  name: subnetName
  properties: {
    addressPrefixes: [
      subnetPrefixV4
      subnetPrefixV6
    ]
    networkSecurityGroup: {
      id: nsg.id
    }
    natGateway: {
      id: natGateway.id
    }
    defaultOutboundAccess: false
  }
}

output subnetId string = subnet.id
output nsgId string = nsg.id
output natGatewayId string = natGateway.id
