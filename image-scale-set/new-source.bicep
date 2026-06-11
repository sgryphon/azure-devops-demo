/*
Creates, idempotently via Azure Resource Manager:
  - Subnet `snet-demo-temp-003`
  - Network security group `nsg-demo-temp-003`, allowing inbound ICMP and SSH
  - NAT gateway `ng-demo-temp-003`
  - Egress IP `pip-ng-demo-temp-003`
  - Virtual machine `vm-demo-temp-003`
  - Disk `vm-demo-temp-003_OsDisk_1_...`
  - Network interface `nic-vm-demo-temp-003`
  - Public IPv6 `pip-vm-demo-temp-003-v6-01`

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
@description('40-bit (10 hex) ULA Global ID, e.g. 123456789a. Defaults to derive from the subscription ID.')
param ulaGlobalId string?

@description('Address range to use for IPv4. Default to 10.0.0.0/8')
param addressRangeV4 string = '10.0.0.0/8'

@description('Vnet length (bits). Default 8, which gives IPv6 a /56 and IPv4 a /16.')
param vnetLengthBits int = 8

@description('Vnet index.')
param vnetIndex int = 13

@description('Subnet length (bits) for IPv4. Default 8, which gives IPv4 a /24. IPv6 subnets are always /64.')
param subnetLengthBitsV4 int = 8

@description('Subnet index.')
param subnetIndex int = 255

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

var tags = {
  DataClassification: dataClassification
  Criticality: criticality
  BusinessUnit: purpose
  Env: environment
}

var region = resourceGroup().location
var vnetName = toLower('vnet-${purpose}-agent-${region}-${instance}')
var subnetName = toLower('snet-${purpose}-temp-${instance}')
var natGatewayName = toLower('ng-${purpose}-temp-${instance}')
var natPipName = toLower('pip-ng-${purpose}-temp-${instance}')
var nsgName = toLower('nsg-${purpose}-temp-${instance}')
var vmName = toLower('vm-${purpose}-temp-${instance}')
var vmPipV6Name = toLower('pip-${vmName}-v6-01')

// Generate ULA Global ID based off the subscription unique string
var uniqueSubscription = uniqueString(subscription().subscriptionId)
var subscriptionGlobalIdChars = [
  for i in range(0, 10): base32CharToHex(substring(uniqueSubscription, i, 1))
]
var subscriptionGlobalId = join(subscriptionGlobalIdChars, '')
var ulaGlobal = toLower(ulaGlobalId ?? subscriptionGlobalId)

// IPv6 subnet, always /64: e.g. fd<gg>:<gggg>:<gggg>:<vv><ss>::/64
var globalPrefixV6 = 'fd${substring(ulaGlobal, 0, 2)}:${substring(ulaGlobal, 2, 4)}:${substring(ulaGlobal, 6, 4)}::/48'
var globalAddressV6 = parseCidr(globalPrefixV6)
var vnetPrefixV6 = cidrSubnet(globalPrefixV6, globalAddressV6.cidr + vnetLengthBits, vnetIndex)
var subnetPrefixV6 = cidrSubnet(vnetPrefixV6, 64, subnetIndex)

// IPv4 subnet: e.g. 10.<vv>.<ss>.0/24
var globalAddressV4 = parseCidr(addressRangeV4)
var vnetPrefixV4 = cidrSubnet(addressRangeV4, globalAddressV4.cidr + vnetLengthBits, vnetIndex)
var subnetPrefixV4 = cidrSubnet(vnetPrefixV4, globalAddressV4.cidr + vnetLengthBits + subnetLengthBitsV4, subnetIndex)

module subnet 'new-source.subnet.bicep' = {
  params: {
    location: region
    vnetName: vnetName
    subnetName: subnetName
    nsgName: nsgName
    natGatewayName: natGatewayName
    natPipName: natPipName
    subnetPrefixV6: subnetPrefixV6
    subnetPrefixV4: subnetPrefixV4
    tags: tags
  }
}

module vm 'new-source.vm.bicep' = {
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
output subnetPrefixV6 string = subnetPrefixV6
output subnetPrefixV4 string = subnetPrefixV4
output natGatewayName string = natGatewayName
output natPublicIpName string = natPipName
output vmPublicIpv6Name string = vmPipV6Name
output vmName string = vmName
output vmId string = vm.outputs.vmId
