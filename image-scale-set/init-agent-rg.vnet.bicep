@description('Azure region.')
param location string

@description('Virtual network name.')
param vnetName string

@description('IPv4 address prefix for the vnet.')
param addressPrefixV4 string

@description('IPv6 address prefix for the vnet.')
param addressPrefixV6 string

@description('Resource tags.')
param tags object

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
  }
}

output vnetId string = vnet.id
