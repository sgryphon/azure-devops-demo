/*
Creates, idempotently via Azure Resource Manager:
  - Subnet `snet-demo-image-003`
  - Network security group `nsg-demo-image-003`, allowing inbound ICMP and SSH
  - NAT gateway `ng-demo-image-003`
  - Egress IP `pip-ng-demo-image-003`
  - Virtual machine `vm-demo-image-003`
  - Disk `vm-demo-image-003_OsDisk_1_...`
  - Network interface `nic-vm-demo-image-003`
  - Public IPv6 `pip-vm-demo-image-003-v6-01`

  Addressing is derived deterministically from ULA global id + vnet id, with subnet id fixed to `ff`.

Notes:
  Running this requires Azure CLI and an authenticated subscription context.

  Follow standard naming conventions from Azure Cloud Adoption Framework,
  with deterministic naming from root parameters.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming

  Follow standard tagging conventions from Azure Cloud Adoption Framework.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-tagging

Example:
  az deployment group create `
    --resource-group 'rg-demo-agent-003' `
    --name "new-image-$(Get-Date -Format 'yyyyMMddHHmmss')" `
    --template-file 'new-image.bicep' `
    --parameters sshPublicKey="$(cat ./agent-ssh.pub)"
*/

@description('Workload / business-unit identifier.')
param purpose string = 'Demo'

@description('Environment tag (e.g. Dev, Test, Prod).')
param environment string = 'Dev'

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

@minLength(2)
@maxLength(2)
@description('Two-hex-char subnet id (00-ff).')
param subnetId string = 'ff'

@description('VM size for the temporary machine.')
param vmSize string = 'Standard_D4s_v6'

@description('Local admin username.')
param adminUsername string = 'azureuser'

@description('SSH public key (OpenSSH format) authorised for the admin user.')
@secure()
param sshPublicKey string

@description('Data classification, for tagging')
param dataClassification string = 'Non-business'

@description('Criticality, for tagging')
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

var region = resourceGroup().location
var vnetName = toLower('vnet-${purpose}-agent-${region}-${instance}')
var subnetName = toLower('snet-${purpose}-image-${instance}')
var natGatewayName = toLower('ng-${purpose}-image-${instance}')
var natPipName = toLower('pip-ng-${purpose}-image-${instance}')
var nsgName = toLower('nsg-${purpose}-image-${instance}')
var vmName = toLower('vm-${purpose}-image-${instance}')
var vmPipV6Name = toLower('pip-${vmName}-v6-01')

// Generate ULA Global ID based off the subscription unique string
var uniqueSubscription = uniqueString(subscription().subscriptionId)
var subscriptionGlobalIdChars = [
  for i in range(0, 10): base32CharToHex(substring(uniqueSubscription, i, 1))
]
var subscriptionGlobalId = join(subscriptionGlobalIdChars, '')
var ulaGlobal = toLower(ulaGlobalId ?? subscriptionGlobalId)

var vnetLower = toLower(vnetId)
var subnetLower = toLower(subnetId)

// IPv6 subnet: fd<gg>:<gggg>:<gggg>:<vv><ss>::/64
var subnetPrefixV6 = 'fd${substring(ulaGlobal, 0, 2)}:${substring(ulaGlobal, 2, 4)}:${substring(ulaGlobal, 6, 4)}:${vnetLower}${subnetLower}::/64'

// IPv4: 10.<decVnet>.<decSubnet>.0/16
var decVnet = hexToInt(substring(vnetLower, 0, 1)) * 16 + hexToInt(substring(vnetLower, 1, 1))
var decSubnet = hexToInt(substring(subnetLower, 0, 1)) * 16 + hexToInt(substring(subnetLower, 1, 1))
var subnetPrefixV4 = '10.${decVnet}.${decSubnet}.0/24'

module subnet 'new-image.subnet.bicep' = {
  params: {
    location: region
    vnetName: vnetName
    subnetName: subnetName
    nsgName: nsgName
    natGatewayName: natGatewayName
    natPipName: natPipName
    subnetPrefixV4: subnetPrefixV4
    subnetPrefixV6: subnetPrefixV6
    tags: tags
  }
}

module vm 'new-image.vm.bicep' = {
  params: {
    location: region
    vmName: vmName
    publicIpv6Name: vmPipV6Name
    vmSize: vmSize
    adminUsername: adminUsername
    sshPublicKey: sshPublicKey
    subnetId: subnet.outputs.subnetId
    cloudInitBase64: loadFileAsBase64('cloud-init.yaml')
    tags: tags
  }
}

output vnetName string = vnetName
output subnetName string = subnetName
output subnetId string = subnet.outputs.subnetId
output subnetPrefixV4 string = subnetPrefixV4
output subnetPrefixV6 string = subnetPrefixV6
output natGatewayName string = natGatewayName
output natPublicIpName string = natPipName
output vmPublicIpv6Name string = vmPipV6Name
output vmName string = vmName
output vmId string = vm.outputs.vmId
