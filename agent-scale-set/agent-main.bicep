targetScope = 'resourceGroup'

@description('Azure region.')
param location string = resourceGroup().location

@description('4-hex-char suffix (first 4 hex chars of SHA256(subscription id)) used on globally-unique names per AGENTS.md.')
@minLength(4)
@maxLength(4)
param orgId string

@description('IPv4 vnet prefix, deterministic per AGENTS.md (10.<gg>.<vv>.0/24).')
param addressPrefixV4 string

@description('IPv6 vnet prefix, deterministic per AGENTS.md (fd<gg>:<gggg>:<gggg>:<vv>00::/56).')
param addressPrefixV6 string

@description('IPv4 subnet prefix inside the vnet (e.g. /27).')
param subnetPrefixV4 string

@description('IPv6 subnet prefix (always /64).')
param subnetPrefixV6 string

@description('Local admin username for each VM.')
param adminUsername string = 'azureuser'

@description('SSH public key authorised for the admin user.')
@secure()
param sshPublicKey string

@description('Initial VMSS instance count. Azure DevOps manages scaling.')
@minValue(0)
@maxValue(1000)
param instanceCount int = 0

@description('VM SKU; D-series with local SSD (\'ds\') required for ephemeral OS disk.')
param vmSku string = 'Standard_D4ds_v5'

var tags = {
  workload: 'ado-agents'
  managedBy: 'bicep'
}

var vnetName = 'vnet-ado-agents-001'
var subnetName = 'snet-ado-agents'
var nsgName = 'nsg-ado-agents'
var natGatewayName = 'ng-ado-agents'
var natPipName = 'pip-ado-agents-ng-0x${orgId}'
var vmssName = 'vmss-ado-agents'

var cloudInitBase64 = loadFileAsBase64('cloud-init.yaml')

module network 'agent-vnet.bicep' = {
  params: {
    location: location
    vnetName: vnetName
    subnetName: subnetName
    nsgName: nsgName
    natGatewayName: natGatewayName
    natPipName: natPipName
    addressPrefixV4: addressPrefixV4
    addressPrefixV6: addressPrefixV6
    subnetPrefixV4: subnetPrefixV4
    subnetPrefixV6: subnetPrefixV6
    tags: tags
  }
}

module vmss 'agent-vmss.bicep' = {
  params: {
    location: location
    vmssName: vmssName
    vmSku: vmSku
    instanceCount: instanceCount
    adminUsername: adminUsername
    sshPublicKey: sshPublicKey
    subnetId: network.outputs.subnetId
    cloudInitBase64: cloudInitBase64
    tags: tags
  }
}

output vmssName string = vmssName
output vmssId string = vmss.outputs.vmssId
output subnetId string = network.outputs.subnetId
