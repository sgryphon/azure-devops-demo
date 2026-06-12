# Azure DevOps lab

## Prerequisites

- Azure CLI (`az`) and PowerShell 7+.
- Logged in to the target subscription:

```pwsh
az login
az account set --subscription <subscription id>
```

## Agent scale set

- Azure Virtual Machine Scale Set agents: https://learn.microsoft.com/en-us/azure/devops/pipelines/agents/scale-set-agents
- General information on scale sets: https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/virtual-machine-scale-sets-deploy-app

### SSH key for the agent VMs

The VMSS deployment needs an SSH public key to install as the admin user's
`authorized_keys`.

If needed, generate one and place it inside the `agent-scale-set/` folder 
(or reference the path) so the deployment script picks it up by default.
Copy the private key and set permissions (SSH will refuse to use the key
with open permissions).

```pwsh
cd agent-scale-set
ssh-keygen -t ed25519 -f ./agent-ssh.key -N '' -C 'ado-agent-vmss'
Move-Item ./agent-ssh.key.pub ./agent-ssh.pub -Force
mkdir -p ~/.ssh
cp ./agent-ssh.key ~/.ssh/agent-ssh.key
chmod 600 ~/.ssh/agent-ssh.key
```

## Linux image scale set

High level process:
- Initialise the resource group and network (or have them provided to you)
- Create a new temporary virtual machine to use as the image, and test it works
- Publish the image
- Create a virtual machine scale set using the image
- Clean up and remove the temporary virtual machine

This uses an image from an Azure Computer Gallery:
- https://learn.microsoft.com/en-us/azure/virtual-machines/vm-generalized-image-version

### Initialise the resource group and network

Deploy at the subscription level to create:
- Resource group `rg-demo-agent-003`
- Virtual network `vnet-demo-agent-australiaeast-003`, dual-stack (IPv6 ULA + IPv4)

```pwsh
az deployment sub create `
  --name "init-agent-rg-$(Get-Date -Format 'yyyyMMddHHmmss')" `
  --location 'australiaeast' `
  --template-file 'init-agent-rg.bicep'
```

Addresses are derived deterministically with an IPv6 ULA Global ID 10-hex-character
prefix based on the subscription ID, plus the `vnetId` for a `/56` range. IPv4 assigns a
`10.vnetId.0.0/16` range.
  
This gives subscriptions unique but consistent ranges.

### Create a new temporary virtual machine

Deploy to the resource group to create:
- Subnet `snet-demo-temp-003`, with
  - Network security group `nsg-demo-temp-003`, allowing inbound ICMP and SSH
- NAT gateway `ng-demo-temp-003`, with
  - Egress IP `pip-ng-demo-temp-003`
- Virtual machine `vm-demo-temp-003`, with
  - Disk `vm-demo-temp-003_OsDisk_1_...`
  - Network interface `nic-vm-demo-temp-003`
  - Public IPv6 `pip-vm-demo-temp-003-v6-01`

```pwsh
az deployment group create `
  --resource-group 'rg-demo-agent-003' `
  --name "new-source-$(Get-Date -Format 'yyyyMMddHHmmss')" `
  --template-file 'new-source.bicep' `
  --parameters sshPublicKey="$(cat ./agent-ssh.pub)"
```

#### Redeploy

To redeploy, you need to remove the VM instance (but can keep the network interface and IP address).

```pwsh
az vm delete --resource-group 'rg-demo-agent-003' --name 'vm-demo-temp-003' --yes
```

### Test the machine works

Use Azure Portal Bastion to connect to the virtual machine (using `agent-ssh.key`), or connect via SSH:

```pwsh
$pip = az network public-ip show --resource-group 'rg-demo-agent-003' `
  --name 'pip-vm-demo-temp-003-v6-01' | ConvertFrom-Json
ping -c 1 $pip.ipAddress
ssh -v -i ~/.ssh/agent-ssh.key -o IdentitiesOnly=yes "azureuser@$($pip.ipAddress)"
```

On the machine you can check cloud init logs and other settings:

```sh
cloud-init status --long
grep -nE "error|failed" /var/log/cloud-init-output.log
tail -n 200 /var/log/cloud-init-output.log
ip addr
ping -6 -c 1 google.com
```

You can also check the installed versions of:

```sh
git --version
node --version
npm --version
pwsh --version
dotnet --version
docker --version
zip
```

### Publish the image

First need to prepare (may take 5-10 mins, or longer, to run), deallocate and generalise the VM:

```pwsh
az vm run-command invoke -g rg-demo-agent-003 -n vm-demo-temp-003 --command-id RunShellScript `
  --scripts "cloud-init clean --logs --seed"
az vm run-command invoke -g rg-demo-agent-003 -n vm-demo-temp-003 --command-id RunShellScript `
  --scripts "waagent -force -deprovision+user" "shutdown -h now"
az vm deallocate --resource-group rg-demo-agent-003 --name vm-demo-temp-003
az vm generalize --resource-group rg-demo-agent-003 --name vm-demo-temp-003
```

Then run `publish-image.bicep` to create the gallery, image, image definition, and image version (may take a long time):
  - Managed image `img-demo-agent-003` (can be deleted later)
  - Image Gallery `gal_demo_agent_003`
  - Image definition `imgdefn-demo-agent-003`
  - Image version `1.0.0`

```pwsh
az deployment group create `
  --resource-group 'rg-demo-agent-003' `
  --name "publish-image-$(Get-Date -Format 'yyyyMMddHHmmss')" `
  --template-file 'publish-image.bicep' `
  --parameters imageVersion=1.0.0
```

#### Test the published image

Create a test VM using the image:

```pwsh
$imageList = az sig image-definition list --resource-group 'rg-demo-agent-003' `
  --gallery-name 'gal_demo_agent_003' | ConvertFrom-Json
az vm create `
  --resource-group 'rg-demo-agent-003' `
  --name 'vm-test-agent-003' `
  --image "$($imageList[0].id)/versions/1.0.0" `
  --admin-username 'azureuser' `
  --ssh-key-values agent-ssh.pub `
  --vnet-name 'vnet-demo-agent-australiaeast-003' `
  --subnet 'snet-demo-temp-003' `
  --size Standard_D4s_v6 `
  --public-ip-sku Standard
```

Then SSH and check it works:

```pwsh
$testIp = az network public-ip list --resource-group rg-demo-agent-003 `
  | ConvertFrom-Json | Where-Object { $_.name -match 'test' } | Select -First 1
ssh -v -i ~/.ssh/agent-ssh.key -o IdentitiesOnly=yes "azureuser@$($testIp.ipAddress)"
```

### Create a virtual machine scale set

Once the gallery is ready, the following creates the VMSS related resources:
  - Subnet `snet-demo-agent-003`, with
    - Network security group `nsg-demo-agent-003`, allowing inbound ICMP and SSH
  - NAT gateway `ng-demo-agent-003`, with
    - Egress IP `pip-ng-demo-agent-003`
  - Virtual machine scale set `vmss-demo-agent-003`, using the specified image version

```pwsh
az deployment group create `
  --resource-group 'rg-demo-agent-003' `
  --name "deploy-scaleset-$(Get-Date -Format 'yyyyMMddHHmmss')" `
  --template-file 'deploy-scaleset.bicep' `
  --parameters sshPublicKey="$(cat ./agent-ssh.pub)" imageVersion=1.0.0
```

See later for how to test the scale set machines, although the image has already been tested above.

### Clean up

Run the following to clean up the test virtual machine, source image, and temporary source virtual machine.

```pwsh
$rg = 'rg-demo-agent-003'

az vm delete -g $rg -n vm-test-agent-003 --yes
az resource list -g $rg --query "[?contains(name,'test-agent-003') && type!='Microsoft.Compute/virtualMachines'].id" -o tsv | % { az resource delete --ids $_ }
# Run again due to dependency order:
az resource list -g $rg --query "[?contains(name,'test-agent-003') && type!='Microsoft.Compute/virtualMachines'].id" -o tsv | % { az resource delete --ids $_ }

az image delete -g $rg -n img-demo-agent-003

az vm delete -g $rg -n vm-demo-temp-003 --yes
az network nic delete -g $rg -n nic-vm-demo-temp-003
az network public-ip delete -g $rg -n pip-vm-demo-temp-003-v6-01
az network vnet subnet delete -g $rg --vnet-name vnet-demo-agent-australiaeast-003 -n snet-demo-temp-003
az network nsg delete -g $rg -n nsg-demo-temp-003
az network nat gateway delete -g $rg -n ng-demo-temp-003
az network public-ip delete -g $rg -n pip-ng-demo-temp-003
```

## Linux cloud-init scale set

Can use `cloud-init.yaml` for the full setup, but can be unreliable if the init fails or takes too long.

### Initialise the resource group and network

```pwsh
$VerbosePreference = 'Continue'
./agent-scale-set/Initialize-AgentRg.ps1
```

This creates the resource group `rg-demo-agent-001` and a dual-stack vnet with
addressing derived from the subscription id.

### Deploy the agent scale set

```pwsh
./agent-scale-set/Deploy-AgentVmss.ps1
```

Each VM gets a per-instance public IPv6 address for outbound traffic, with a NAT
Gateway for IPv4 egress. Inbound is blocked by the subnet NSG.

## Test the machines

To test, start an instance by manually setting the scale capacity to 1.

```pwsh
az vmss scale `
  --resource-group rg-demo-agent-003 `
  --name vmss-demo-agent-003 `
  --new-capacity 1
```

You can also check the state; note that `Succeeded` just creates the machine, you
also need to wait for boot and initialisation.

To see the domain name that has been assigned (for the IPv6 address):

```pwsh
$publicIps = az vmss list-instance-public-ips `
  --resource-group rg-demo-agent-003 `
  --name vmss-demo-agent-003 | ConvertFrom-Json
$publicIps.dnsSettings.fqdn
```

You can then test the SSH connection (with verbose output)

```pwsh
ping -c 1 $publicIps.dnsSettings.fqdn
ssh -v -i ~/.ssh/agent-ssh.key -o IdentitiesOnly=yes "azureuser@$($publicIps.dnsSettings.fqdn)"
```

On the machine you can check applications are working:

```pwsh
ip addr
ping -6 -c 1 google.com
node --version
dotnet --version
docker --version
```

Note that from the machine you can ping IPv6, but IPv4 is more restricted through the network gateway.

### Connecting via Azure Portal

You can also provision instances and connect in Azure Portal via a bastion server.

- Open the scale set, then on the left hand menu select Instances, and click the instance.
- Use Connect > Bastion from the top menu.,
- Change Authentication Type to SSH Private Key from Local File, set Username to `azureuser`, and select the `agent-ssh.key` file.
- Click Connect (you may need to allow pop-ups in your browser; sometimes it may take a while, i.e. try again)

## Configure Azure DevOps

After deployment, register the scale set in Azure DevOps under
_Project Settings → Agent pools → New → Azure virtual machine scale set_ and
pick the VMSS named `vmss-demo-agent-001`. ADO installs and registers the agent
on each instance — the cloud-init only provisions tooling.

## Appendix: Configure podman for IPv6 (on Windows)

If your dev container can't reach the IPv6 address, you may need to check it is enabled (assuming you have IPv6).

To check, try a simple `ping6` from a `busybox` container:

```pwsh
podman run -it --rm --cap-add NET_RAW --name v6test docker.io/library/busybox sh -c "ping6 -c 4 google.com"
```

You can also check from the podman machine:

```pwsh
podman machine ssh -- "ping6 -c 1 google.com"
```

If your local Windows machine has IPv6, but podman running on WSL does not, then enabling mirrored networking may work.

This can be configured by adding `networkingMode=mirrored` to `.wslconfig`, and then restarting WSL. You may need to restart your Windows host as well.

```pwsh
Get-Content "$env:UserProfile\.wslconfig"
podman machine stop
Set-Content -Path "$env:UserProfile\.wslconfig" -Value "[wsl2]`nnetworkingMode=mirrored`n" -Encoding ASCII
wsl --shutdown
podman machine start
```

Then test as above. Your dev container should also then have IPv6 enabled.

```pwsh
ip addr show
ping6 -c 1 google.com
```
