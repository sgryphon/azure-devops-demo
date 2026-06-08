@description('Azure region for all networking resources.')
param location string

@description('Virtual network name.')
param vnetName string

@description('Subnet name for the agent VMSS.')
param subnetName string

@description('Network security group name.')
param nsgName string

@description('NAT gateway name (provides IPv4 outbound egress).')
param natGatewayName string

@description('Public IP name used by the NAT gateway.')
param natPipName string

@description('IPv4 vnet address prefix, e.g. 10.<gg>.<vv>.0/24.')
param addressPrefixV4 string

@description('IPv6 vnet address prefix, e.g. fd<gg>:<gggg>:<gggg>:<vv>00::/56.')
param addressPrefixV6 string

@description('IPv4 subnet prefix, e.g. 10.<gg>.<vv>.0/27.')
param subnetPrefixV4 string

@description('IPv6 subnet prefix (always /64), e.g. fd<gg>:<gggg>:<gggg>:<vv><ss>::/64.')
param subnetPrefixV6 string

@description('Resource tags.')
param tags object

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
    // ADO agents are outbound-only; default deny on inbound is sufficient.
    securityRules: []
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: vnetName
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        addressPrefixV4
        addressPrefixV6
      ]
    }
    subnets: [
      {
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
    ]
  }
}

output subnetId string = vnet.properties.subnets[0].id
