@description('Azure region for networking resources.')
param location string

@description('Name of the existing virtual network to attach the subnet to.')
param vnetName string

@description('Subnet name for the image VM.')
param subnetName string

@description('NAT gateway name for outbound IPv4 egress.')
param natGatewayName string

@description('Public IP name used by the NAT gateway.')
param natPipName string

@description('IPv4 subnet prefix.')
param subnetPrefixV4 string

@description('IPv6 subnet prefix (always /64).')
param subnetPrefixV6 string

@description('Resource tags.')
param tags object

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

resource subnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: vnet
  name: subnetName
  properties: {
    addressPrefixes: [
      subnetPrefixV4
      subnetPrefixV6
    ]
    natGateway: {
      id: natGateway.id
    }
    defaultOutboundAccess: false
  }
}

output subnetId string = subnet.id
output natGatewayId string = natGateway.id
