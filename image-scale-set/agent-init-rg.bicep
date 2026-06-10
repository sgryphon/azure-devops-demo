targetScope = 'subscription'

@description('Workload / business-unit identifier.')
param purpose string = 'Demo'

@description('Environment tag (e.g. Dev, Test, Prod).')
param environment string = 'Dev'

@description('Azure region for the resource group and vnet.')
param region string = 'australiaeast'

@description('Instance suffix for resource names.')
param instance string = '001'

@minLength(10)
@maxLength(10)
@description('10 hex chars ULA Global ID')
param ulaGlobalId string = '123456789a'

@minLength(2)
@maxLength(2)
@description('Two-hex-char vnet id (00-ff).')
param vnetId string = '0a'

// Parse a single lowercase hex character ('0'-'f') to its 0-15 integer value.
// Bicep's int() is decimal-only; indexOf on the hex alphabet gives us the value
// (and returns -1 for invalid input, which will surface as a deployment error).
func hexToInt(c string) int => indexOf('0123456789abcdef', c)

var tags = {
  DataClassification: 'Non-business'
  Criticality: 'Low'
  BusinessUnit: purpose
  Env: environment
}

var rgName = toLower('rg-${purpose}-agent-${instance}')
var vnetName = toLower('vnet-${purpose}-agent-${region}-${instance}')

var ulaGlobalLower = toLower(ulaGlobalId)
var vnetLower = toLower(vnetId)

// IPv6: fd<gg>:<gggg>:<gggg>:<vv>00::/56
var addressPrefixV6 = 'fd${substring(ulaGlobalLower, 0, 2)}:${substring(ulaGlobalLower, 2, 4)}:${substring(ulaGlobalLower, 6, 4)}:${vnetLower}00::/56'

// IPv4: 10.<prefixByte>.<decVnet>.0/20
var firstByte = (hexToInt(substring(ulaGlobalLower, 0, 1)) * 16) + hexToInt(substring(ulaGlobalLower, 1, 1))
// Low nibble of the byte, shifted into the high nibble == hex(last char) * 16.
var decVnet = hexToInt(substring(vnetLower, 1, 1)) * 16
var addressPrefixV4 = '10.${firstByte}.${decVnet}.0/20'

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: rgName
  location: region
  tags: tags
}

module vnet 'agent-init-vnet.bicep' = {
  scope: rg
  params: {
    location: region
    vnetName: vnetName
    addressPrefixV4: addressPrefixV4
    addressPrefixV6: addressPrefixV6
    tags: tags
  }
}

output resourceGroupName string = rg.name
output vnetName string = vnetName
output addressPrefixV4 string = addressPrefixV4
output addressPrefixV6 string = addressPrefixV6
