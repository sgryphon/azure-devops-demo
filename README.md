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

Deploy with (after the resource group above exists and an SSH key is on disk):

```pwsh
./agent-scale-set/deploy.ps1 -ResourceGroup $rgName -Location $Region -Verbose
```
After deployment, register the scale set in Azure DevOps under *Project Settings → Agent pools → New → Azure virtual machine scale set* and pick `vmss-ado-agents`. ADO installs and registers the agent on each instance — the cloud-init only provisions tooling.


