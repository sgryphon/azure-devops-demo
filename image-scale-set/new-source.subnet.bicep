@description('Azure region for networking resources.')
param location string

@description('Name of the existing virtual network to attach the subnet to.')
param vnetName string

@description('Subnet name for the image VM.')
param subnetName string

@description('Network security group name.')
param nsgName string

@description('NAT gateway name for outbound IPv4 egress.')
param natGatewayName string

@description('Public IP name used by the NAT gateway.')
param natPipName string

@description('IPv6 subnet prefix (always /64).')
param subnetPrefixV6 string

@description('IPv4 subnet prefix.')
param subnetPrefixV4 string

@description('Resource tags.')
param tags object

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
    securityRules: unsafeInboundRules
  }
}

resource subnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: vnet
  name: subnetName
  properties: {
    addressPrefixes: [
      subnetPrefixV6
      subnetPrefixV4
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
