/*
Creates, idempotently via Azure Resource Manager:

  * Resource group `rg-demo-agent-003`
  * Virtual network `vnet-demo-agent-australiaeast-003`, dual-stack (IPv6 ULA + IPv4)

  Addresses are derived deterministically with an IPv6 ULA Global ID 10-hex-character
  prefix based on the subscription ID, plus the vnetId for a /56 range. IPv4 assigns a
  10.vnetId.0.0/16 range.
  
  This gives subscriptions unique but consistent ranges.

Notes:
  Running these scripts requires the following to be installed:
  * PowerShell, https://github.com/PowerShell/PowerShell
  * Azure CLI, https://docs.microsoft.com/en-us/cli/azure/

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
@description('10 hex chars ULA Global ID, or defaults to derive from the subscription ID.')
param ulaGlobalId string?

@minLength(2)
@maxLength(2)
@description('Two-hex-char vnet id (00-ff).')
param vnetId string = '0c'

@description('For tagging')
param dataClassification string = 'Non-business'

@description('For tagging')
param criticality string = 'Low'

// Maps one base32-like character used by uniqueString() to a hex nibble.
func base32CharToHex(c string) string =>
  substring(
    '0123456789abcdef',
    max(indexOf('0123456789abcdefghijklmnopqrstuv', toLower(c)), 0) % 16,
    1
  )

// Parse a single lowercase hex character ('0'-'f') to its 0-15 integer value.
func hexToInt(c string) int => indexOf('0123456789abcdef', c)

var tags = {
  DataClassification: dataClassification
  Criticality: criticality
  BusinessUnit: purpose
  Env: environment
}

var rgName = toLower('rg-${purpose}-agent-${instance}')
var vnetName = toLower('vnet-${purpose}-agent-${region}-${instance}')
var builderIdentityName = toLower('id-${purpose}-builder-${region}-${instance}')

// Generate ULA Global ID based off the subscription unique string
var uniqueSubscription = uniqueString(subscription().subscriptionId)
var subscriptionGlobalIdChars = [
  for i in range(0, 10): base32CharToHex(substring(uniqueSubscription, i, 1))
]
var subscriptionGlobalId = join(subscriptionGlobalIdChars, '')
var ulaGlobal = toLower(ulaGlobalId ?? subscriptionGlobalId)

var vnetLower = toLower(vnetId)

// IPv6: fd<gg>:<gggg>:<gggg>:<vv>00::/56
var addressPrefixV6 = 'fd${substring(ulaGlobal, 0, 2)}:${substring(ulaGlobal, 2, 4)}:${substring(ulaGlobal, 6, 4)}:${vnetLower}00::/56'

// IPv4: 10.<decVnet>.0.0/16
var decVnet = hexToInt(substring(vnetLower, 0, 1)) * 16 + hexToInt(substring(vnetLower, 1, 1))
var addressPrefixV4 = '10.${decVnet}.0.0/16'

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
    addressPrefixV4: addressPrefixV4
    addressPrefixV6: addressPrefixV6
    tags: tags
  }
}

// module builderId 'init-agent-rg.builder-id.bicep' = {
//   scope: rg
//   params: {
//     location: region
//     managedIdentityName: builderIdentityName
//     tags: tags
//   }
// }

output resourceGroupName string = rg.name
output vnetName string = vnetName
output addressPrefixV4 string = addressPrefixV4
output addressPrefixV6 string = addressPrefixV6
// output imageBuilderIdentityName string = builderId.outputs.managedIdentityName
// output imageBuilderIdentityId string = builderId.outputs.managedIdentityId
// output imageBuilderIdentityPrincipalId string = builderId.outputs.managedIdentityPrincipalId
