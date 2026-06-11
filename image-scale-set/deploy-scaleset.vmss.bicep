@description('Azure region.')
param location string

@description('VMSS resource name.')
param vmssName string

@description('VM SKU. D-series with local SSD (\'ds\') is required for ephemeral OS disk.')
param vmSku string = 'Standard_D4s_v6'

@description('Initial instance count. Azure DevOps manages scaling, so 0 is typical.')
@minValue(0)
@maxValue(1000)
param instanceCount int = 0

@description('Local admin username on every VM.')
param adminUsername string

@description('SSH public key (OpenSSH format) authorised for the admin user.')
@secure()
param sshPublicKey string

@description('Resource id of the dual-stack subnet the VMSS NICs attach to.')
param subnetId string

@description('Base64-encoded cloud-init payload passed as customData.')
param cloudInitBase64 string

@description('DNS label prefix for per-instance public IPv6 addresses. Must be unique within the region.')
param ipv6DomainNameLabel string

@description('Resource ID of the Shared Image Gallery image version to use for VM instances.')
param galleryImageVersionId string

@description('Resource tags.')
param tags object

resource vmss 'Microsoft.Compute/virtualMachineScaleSets@2024-07-01' = {
  name: vmssName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  sku: {
    name: vmSku
    capacity: instanceCount
  }
  properties: {
    overprovision: false
    singlePlacementGroup: true
    platformFaultDomainCount: 1
    upgradePolicy: {
      mode: 'Manual'
    }
    virtualMachineProfile: {
      osProfile: {
        computerNamePrefix: 'adoagent'
        adminUsername: adminUsername
        customData: cloudInitBase64
        linuxConfiguration: {
          disablePasswordAuthentication: true
          ssh: {
            publicKeys: [
              {
                path: '/home/${adminUsername}/.ssh/authorized_keys'
                keyData: sshPublicKey
              }
            ]
          }
        }
      }
      storageProfile: {
        imageReference: {
          id: galleryImageVersionId
        }
        osDisk: {
          createOption: 'FromImage'
          caching: 'ReadWrite'
          managedDisk: {
            storageAccountType: 'StandardSSD_LRS'
          }
        }
      }
      networkProfile: {
        networkInterfaceConfigurations: [
          {
            name: 'nic-ado-agent'
            properties: {
              primary: true
              ipConfigurations: [
                {
                  name: 'ipconfig-v4'
                  properties: {
                    primary: true
                    privateIPAddressVersion: 'IPv4'
                    subnet: {
                      id: subnetId
                    }
                  }
                }
                {
                  name: 'ipconfig-v6'
                  properties: {
                    privateIPAddressVersion: 'IPv6'
                    subnet: {
                      id: subnetId
                    }
                    // NAT Gateway is IPv4-only; per-instance public IPv6 gives the VMs IPv6 egress.
                    // Inbound is still blocked by the subnet NSG's implicit DenyAllInbound.
                    publicIPAddressConfiguration: {
                      name: 'pip-v6'
                      sku: {
                        name: 'Standard'
                      }
                      properties: {
                        publicIPAddressVersion: 'IPv6'
                        idleTimeoutInMinutes: 4
                        dnsSettings: {
                          domainNameLabel: ipv6DomainNameLabel
                          domainNameLabelScope: 'NoReuse'
                        }
                      }
                    }
                  }
                }
              ]
            }
          }
        ]
      }
    }
  }
}

output vmssId string = vmss.id
output vmssPrincipalId string = vmss.identity.principalId
