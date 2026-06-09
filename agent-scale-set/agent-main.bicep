@description('Workload / business-unit identifier.')
param purpose string = 'Demo'

@description('Environment tag (e.g. Dev, Test, Prod).')
param environment string = 'Dev'

@description('For globally-unique names')
param orgId string = '0xDE30'

@description('Instance suffix for resource names.')
param instance string = '001'

@minLength(10)
@maxLength(10)
@description('10 hex chars ULA Global ID.')
param ulaGlobalId string = '123456789a'

@minLength(2)
@maxLength(2)
@description('Two-hex-char vnet id (00-ff). IPv4 only uses the last hex char.')
param vnetId string = '0a'

@minLength(2)
@maxLength(2)
@description('Two-hex-char subnet id (00-ff) inside the vnet. IPv4 only uses the last hex char.')
param subnetId string = '01'

@description('VM SKU.')
param vmSku string = 'Standard_D4s_v6'

@description('Local admin username.')
param adminUsername string = 'azureuser'

@description('SSH public key (OpenSSH format) authorised for the admin user.')
@secure()
param sshPublicKey string

@description('Initial VMSS instance count. Azure DevOps scales this.')
@minValue(0)
@maxValue(1000)
param instanceCount int = 0

@description('Open inbound ICMPv4, ICMPv6, and SSH on the agent subnet NSG. Disable for production.')
param unsafe bool = true

// Parse a single lowercase hex character ('0'-'f') to its 0-15 integer value.
func hexToInt(c string) int => indexOf('0123456789abcdef', c)

var tags = {
  DataClassification: 'Non-business'
  Criticality: 'Low'
  BusinessUnit: purpose
  Env: environment
}

var region = resourceGroup().location
var vnetName = toLower('vnet-${purpose}-agent-${region}-${instance}')
var subnetName = toLower('snet-${purpose}-agent-${instance}')
var nsgName = toLower('nsg-${purpose}-agent-${instance}')
var natGatewayName = toLower('ng-${purpose}-agent-${instance}')
var natPipName = toLower('pip-ng-${purpose}-agent-${instance}')
var vmssName = toLower('vmss-${purpose}-agent-${instance}')
var ipv6DomainNameLabel = toLower('vmss-${orgId}-${purpose}-agent')

var ulaGlobalLower = toLower(ulaGlobalId)
var vnetLower = toLower(vnetId)
var subnetLower = toLower(subnetId)

// IPv6 subnet: fd<gg>:<gggg>:<gggg>:<vv><ss>::/64
var subnetPrefixV6 = 'fd${substring(ulaGlobalLower, 0, 2)}:${substring(ulaGlobalLower, 2, 4)}:${substring(ulaGlobalLower, 6, 4)}:${vnetLower}${subnetLower}::/64'

// Vnet /20 IPv4 base is 10.<gg>.<decVnet>.0/20.
// Within that we carve a /24 per subnet using the subnet id
var firstByte = (hexToInt(substring(ulaGlobalLower, 0, 1)) * 16) + hexToInt(substring(ulaGlobalLower, 1, 1))
var decVnet = hexToInt(substring(vnetLower, 1, 1)) * 16
var decSubnet = hexToInt(substring(subnetLower, 1, 1))
var subnetPrefixV4 = '10.${firstByte}.${decVnet + decSubnet}.0/24'

module subnet 'agent-subnet.bicep' = {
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
    unsafe: unsafe
  }
}

module vmss 'agent-vmss.bicep' = {
  params: {
    location: region
    vmssName: vmssName
    vmSku: vmSku
    instanceCount: instanceCount
    adminUsername: adminUsername
    sshPublicKey: sshPublicKey
    subnetId: subnet.outputs.subnetId
    cloudInitBase64: loadFileAsBase64('cloud-init.yaml')
    ipv6DomainNameLabel: ipv6DomainNameLabel
    tags: tags
  }
}

output subnetId string = subnet.outputs.subnetId
output subnetName string = subnetName
output subnetPrefixV4 string = subnetPrefixV4
output subnetPrefixV6 string = subnetPrefixV6
output vmssId string = vmss.outputs.vmssId
output vmssPrincipalId string = vmss.outputs.vmssPrincipalId
