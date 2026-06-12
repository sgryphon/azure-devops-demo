/*
Creates, idempotently via Azure Resource Manager:
  - Image Gallery `gal_demo_agent_003`
  - Managed image `img-demo-agent-003`
  - Image definition `imgdefn-demo-agent-003`
  - Image version `1.0.0`

Notes:
  The source VM must already be generalized before deployment:
    az vm run-command invoke -g rg-demo-agent-003 -n vm-demo-temp-003 --command-id RunShellScript `
      --scripts "sudo cloud-init clean --logs --seed" "sudo waagent -force -deprovision+user" 'shutdown -h now'
    az vm deallocate --resource-group rg-demo-agent-003 --name vm-demo-temp-003
    az vm generalize --resource-group rg-demo-agent-003 --name vm-demo-temp-003

  Follow standard naming conventions from Azure Cloud Adoption Framework,
  with deterministic naming from root parameters.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming

  Follow standard tagging conventions from Azure Cloud Adoption Framework.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-tagging

Example:
  az deployment group create `
    --resource-group 'rg-demo-agent-003' `
    --name "publish-image-$(Get-Date -Format 'yyyyMMddHHmmss')" `
    --template-file 'publish-image.bicep' `
    --parameters imageVersion=1.0.0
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
var targetName = toLower('${purpose}-agent-${instance}')

var sourceVmName = toLower('vm-${purpose}-temp-${instance}')

var galleryName = toLower('gal_${purpose}_agent_${instance}')
var managedImageName = toLower('img-${targetName}')
var galleryImageDefinitionName = toLower('imgdef-${targetName}')
var galleryImagePublisher = toLower(replace(purpose, ' ', '-'))
var galleryImageOffer = '${purpose}-agent'
var galleryImageSku = 'linux'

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
  }
}

resource sharedGallery 'Microsoft.Compute/galleries@2024-03-03' = {
  name: galleryName
  location: region
  tags: tags
}

resource galleryImageDefinition 'Microsoft.Compute/galleries/images@2024-03-03' = {
  parent: sharedGallery
  name: galleryImageDefinitionName
  location: region
  tags: tags
  properties: {
    osType: 'Linux'
    osState: 'Generalized'
    hyperVGeneration: 'V2'
    architecture: 'x64'
    identifier: {
      publisher: galleryImagePublisher
      offer: galleryImageOffer
      sku: galleryImageSku
    }
    features: [
      {
        name: 'DiskControllerTypes'
        value: 'SCSI,NVMe'
      }
    ]
  }
}

resource galleryImageVersionResource 'Microsoft.Compute/galleries/images/versions@2024-03-03' = {
  parent: galleryImageDefinition
  name: imageVersion
  location: region
  tags: tags
  properties: {
    storageProfile: {
      source: {
        id: managedImage.id
      }
    }
    publishingProfile: {
      targetRegions: [
        {
          name: region
          regionalReplicaCount: 1
          storageAccountType: 'Standard_LRS'
        }
      ]
    }
  }
}

output sourceVmName string = sourceVmName
output managedImageName string = managedImage.name
output managedImageId string = managedImage.id
output galleryName string = sharedGallery.name
output galleryId string = sharedGallery.id
output galleryImageDefinitionName string = galleryImageDefinition.name
output galleryImageDefinitionId string = galleryImageDefinition.id
output galleryImageVersionName string = galleryImageVersionResource.name
output galleryImageVersionId string = galleryImageVersionResource.id
