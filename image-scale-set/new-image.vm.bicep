@description('Azure region.')
param location string

@description('Virtual machine name.')
param vmName string

@description('Public IPv6 address resource name for the VM.')
param publicIpv6Name string

@description('VM size.')
param vmSize string = 'Standard_D4s_v6'

@description('Local admin username on the VM.')
param adminUsername string

@description('SSH public key (OpenSSH format) authorised for the admin user.')
@secure()
param sshPublicKey string

@description('Resource id of the dual-stack subnet the VM NIC attaches to.')
param subnetId string

@description('Base64-encoded cloud-init payload passed as customData.')
param cloudInitBase64 string

@description('Resource tags.')
param tags object

resource publicIpv6 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: publicIpv6Name
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAddressVersion: 'IPv6'
    publicIPAllocationMethod: 'Static'
    idleTimeoutInMinutes: 4
  }
}

resource nic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: 'nic-${vmName}'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig-v4'
        properties: {
          primary: true
          privateIPAddressVersion: 'IPv4'
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: subnetId
          }
        }
      }
      {
        name: 'ipconfig-v6'
        properties: {
          privateIPAddressVersion: 'IPv6'
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: subnetId
          }
          publicIPAddress: {
            id: publicIpv6.id
          }
        }
      }
    ]
  }
}

resource vm 'Microsoft.Compute/virtualMachines@2024-07-01' = {
  name: vmName
  location: location
  tags: tags
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: vmName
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
        publisher: 'Canonical'
        offer: 'ubuntu-24_04-lts'
        sku: 'server'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        caching: 'ReadWrite'
        managedDisk: {
          storageAccountType: 'StandardSSD_LRS'
        }
        deleteOption: 'Delete'
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nic.id
          properties: {
            primary: true
          }
        }
      ]
    }
  }
}

output vmId string = vm.id
output nicId string = nic.id
output publicIpv6Id string = publicIpv6.id
