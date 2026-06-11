/*
Creates, idempotently via Azure Resource Manager:
  - Managed image `img-demo-agent-003-v1.0.0`

Notes:
  The source VM must already be generalized before deployment:
    az vm deallocate --resource-group <rg> --name <vm>
    az vm generalize --resource-group <rg> --name <vm>

  Follow standard naming conventions from Azure Cloud Adoption Framework,
  with deterministic naming from root parameters.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming

  Follow standard tagging conventions from Azure Cloud Adoption Framework.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-tagging

Example:
  az deployment group create `
    --resource-group 'rg-demo-agent-003' `
    --name "publish-image-$(Get-Date -Format 'yyyyMMddHHmmss')" `
    --template-file 'publish-image.bicep'
*/

targetScope = 'resourceGroup'

@description('Workload / business-unit identifier.')
param purpose string = 'Demo'

@description('Environment tag (e.g. Dev, Test, Prod).')
param environment string = 'Dev'

@description('Instance suffix for resource names.')
param instance string = '003'

@description('Image version (semantic versioning, e.g. 1.0.0).')
param imageVersion string = '1.0.0'

@description('Data classification, for tagging')
param dataClassification string = 'Non-business'

@description('Criticality, for tagging')
param criticality string = 'Low'

var tags = {
  DataClassification: dataClassification
  Criticality: criticality
  BusinessUnit: purpose
  Env: environment
}

var region = resourceGroup().location
var sourceVmName = toLower('vm-${purpose}-image-${instance}')
var targetVmName = toLower('vm-${purpose}-agent-${instance}')
var managedImageName = toLower('img-${targetVmName}-v${imageVersion}')

resource sourceVm 'Microsoft.Compute/virtualMachines@2024-07-01' existing = {
  name: sourceVmName
}

resource managedImage 'Microsoft.Compute/images@2024-07-01' = {
  name: managedImageName
  location: region
  tags: tags
  properties: {
    hyperVGeneration: 'V2'
    sourceVirtualMachine: {
      id: sourceVm.id
    }
    storageProfile: {
      osDisk: {
        osType: 'Linux'
        osState: 'Generalized'
      }
    }
  }
}

output sourceVmName string = sourceVmName
output managedImageName string = managedImage.name
output managedImageId string = managedImage.id
