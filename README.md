# Azure DevOps lab

## Prerequisites

- Azure CLI (`az`) and PowerShell 7+.
- Logged in to the target subscription:

```pwsh
az login
az account set --subscription <subscription id>
```

## SSH key for the agent VMs

The VMSS deployment needs an SSH public key to install as the admin user's
`authorized_keys`.

If needed, generate one and place it inside the `agent-scale-set/` folder 
(or reference the path) so the deployment script picks it up by default:

```pwsh
cd agent-scale-set
ssh-keygen -t ed25519 -f ./agent-ssh.key -N '' -C 'ado-agent-vmss'
Move-Item ./agent-ssh.key.pub ./agent-ssh.pub -Force
```

## Initialise the resource group and network

```pwsh
$VerbosePreference = 'Continue'
./agent-scale-set/Initialize-AgentRg.ps1
```

This creates the resource group `rg-demo-agent-001` and a dual-stack vnet with
addressing derived from the subscription id.

## Deploy the agent scale set

- Azure Virtual Machine Scale Set agents: https://learn.microsoft.com/en-us/azure/devops/pipelines/agents/scale-set-agents
- General information on scale sets: https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/virtual-machine-scale-sets-deploy-app

Once the resource group exists and `agent-ssh.pub` is in place:

```pwsh
./agent-scale-set/Deploy-AgentVmss.ps1
```

Each VM gets a per-instance public IPv6 address for outbound traffic, with a NAT
Gateway for IPv4 egress. Inbound is blocked by the subnet NSG.

After deployment, register the scale set in Azure DevOps under
_Project Settings → Agent pools → New → Azure virtual machine scale set_ and
pick the VMSS named `vmss-demo-agent-001`. ADO installs and registers the agent
on each instance — the cloud-init only provisions tooling.
