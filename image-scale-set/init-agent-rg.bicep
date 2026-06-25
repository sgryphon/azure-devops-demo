/*
Creates, idempotently via Azure Resource Manager:
  - Resource group `rg-demo-agent-003`
  - Virtual network `vnet-demo-agent-australiaeast-003`, dual-stack (IPv6 ULA + IPv4)

  Addresses are derived deterministically with an IPv6 ULA Global ID 10-hex-character
  prefix based on the subscription ID, plus the vnetId for a /56 range. IPv4 assigns a
  10.vnetId.0.0/16 range.
  
  This gives subscriptions unique but consistent ranges.

Notes:
  Running these scripts requires the following to be installed:
  - PowerShell, https://github.com/PowerShell/PowerShell
  - Azure CLI, https://docs.microsoft.com/en-us/cli/azure/

  You also need to connect to Azure (log in), and set the desired subscription context.

  Follow standard naming conventions from Azure Cloud Adoption Framework, 
  with an additional organisation or subscription identifier (after app name) in global names 
  to make them unique.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming

  Follow standard tagging conventions from  Azure Cloud Adoption Framework.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-tagging

Example:
  az deployment sub create `
    --name "init-agent-rg-$(Get-Date -Format 'yyyyMMddHHmmss')" `
    --location 'australiaeast' `
    --template-file 'init-agent-rg.bicep'
*/

targetScope = 'subscription'

@description('Workload / business-unit identifier.')
param purpose string = 'Demo'

@description('Environment tag (e.g. Dev, Test, Prod).')
param environment string = 'Dev'

@description('Azure region for the resource group and vnet.')
param region string = 'australiaeast'

@description('Instance suffix for resource names.')
param instance string = '003'

@minLength(10)
@maxLength(10)
@description('40-bit (10 hex) ULA Global ID, e.g. 123456789a. Defaults to derive from the subscription ID.')
param ulaGlobalId string?

@description('Address range to use for IPv4. Default to 10.0.0.0/8')
param addressRangeV4 string = '10.0.0.0/8'

@description('Vnet length (bits). Default 8, which gives IPv6 a /56 and IPv4 a /16.')
param vnetLengthBits int = 8

@description('Vnet index.')
param vnetIndex int = 13

@description('Data classification, for tagging')
param dataClassification string = 'Non-business'

@description('Criticality, for tagging')
param criticality string = 'Low'

// Maps one base32-like character used by uniqueString() to a hex nibble.
func base32CharToHex(c string) string =>
  substring(
    '0123456789abcdef',
    max(indexOf('abcdefghijklmnopqrstuvwxyz234567', toLower(c)), 0) % 16,
    1
  )

var tags = {
  DataClassification: dataClassification
  Criticality: criticality
  BusinessUnit: purpose
  Env: environment
}

var rgName = toLower('rg-${purpose}-agent-${instance}')
var vnetName = toLower('vnet-${purpose}-agent-${region}-${instance}')

// Generate ULA Global ID based off the subscription unique string
var uniqueSubscription = uniqueString(subscription().subscriptionId)
var subscriptionGlobalIdChars = [
  for i in range(0, 10): base32CharToHex(substring(uniqueSubscription, i, 1))
]
var subscriptionGlobalId = join(subscriptionGlobalIdChars, '')
var ulaGlobal = toLower(ulaGlobalId ?? subscriptionGlobalId)

// IPv6 vnet: e.g. fd<gg>:<gggg>:<gggg>:<vv>00::/56
// (Global is fd<gg>:<gggg>:<gggg>::/48)
var globalPrefixV6 = 'fd${substring(ulaGlobal, 0, 2)}:${substring(ulaGlobal, 2, 4)}:${substring(ulaGlobal, 6, 4)}::/48'
var globalAddressV6 = parseCidr(globalPrefixV6)
var vnetPrefixV6 = cidrSubnet(globalPrefixV6, globalAddressV6.cidr + vnetLengthBits, vnetIndex)

// IPv4 vnet: e.g. 10.<vv>.0.0/16
var globalAddressV4 = parseCidr(addressRangeV4)
var vnetPrefixV4 = cidrSubnet(addressRangeV4, globalAddressV4.cidr + vnetLengthBits, vnetIndex)

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: rgName
  location: region
  tags: tags
}

module vnet 'init-agent-rg.vnet.bicep' = {
  scope: rg
  params: {
    location: region
    vnetName: vnetName
    addressPrefixV6: vnetPrefixV6
    addressPrefixV4: vnetPrefixV4
    tags: tags
  }
}

output resourceGroupName string = rg.name
output vnetName string = vnetName
output addressPrefixV6 string = vnetPrefixV6
output addressPrefixV4 string = vnetPrefixV4
