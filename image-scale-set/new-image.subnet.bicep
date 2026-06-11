@description('Name of the existing virtual network to attach the subnet to.')
param vnetName string

@description('Subnet name for the image VM.')
param subnetName string

@description('IPv4 subnet prefix.')
param subnetPrefixV4 string

@description('IPv6 subnet prefix (always /64).')
param subnetPrefixV6 string

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: vnetName
}

resource subnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: vnet
  name: subnetName
  properties: {
    addressPrefixes: [
      subnetPrefixV4
      subnetPrefixV6
    ]
  }
}

output subnetId string = subnet.id
