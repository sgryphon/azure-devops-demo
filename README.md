# Azure DevOps lab

## Set up resource group

- Login to Azure CLI:

```sh
az login
```

- Create resource group:

```
$Region = 'australiaeast'
$rgName = "rg-devops-agents-001"
az group create --name $rgName --location $Region
```

## Agent scale set

* Azure Virtual Machine Scale Set agents, https://learn.microsoft.com/en-us/azure/devops/pipelines/agents/scale-set-agents
* General information on scale sets, https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/virtual-machine-scale-sets-deploy-app


