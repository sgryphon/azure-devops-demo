#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Deploys the Azure DevOps agent resource group and network.

.DESCRIPTION
  Creates, idempotently via Azure CLI:

    * Resource group `rg-demo-agent-001`
    * Virtual network `vnet-demo-agent-australiaeast-001`, dual-stack (IPv6 ULA + IPv4)

  Addresses are derived deterministically with an IPv6 ULA Global ID 10-hex-character
  SHA256 prefix of the subscription ID. IPv4 has a 10.x network using the first byte.
  
  This gives subscriptions unique but consistent ranges.

.NOTES
  This creates a core network in your Azure subscription.

  The network is dual stack with an IPv6 /56 Unique Local Address allocation,
  using a default Global ID based on a consistent unique hash of the
  subscription ID, with a default vnet ID, fdxx:xxxx:xxxx:yy00::/56.

  The -UlaGlobalId and -VnetId can also be passed in as parameters.
  For more information on ULAs see https://en.wikipedia.org/wiki/Unique_local_address

  IPv4 addresses use the first byte of the ULA global ID, and the vnet ID to
  generate a 10.x.y.0/20 virtual network.

  Running these scripts requires the following to be installed:
  * PowerShell, https://github.com/PowerShell/PowerShell
  * Azure CLI, https://docs.microsoft.com/en-us/cli/azure/

  You also need to connect to Azure (log in), and set the desired subscription context.

  Follow standard naming conventions from Azure Cloud Adoption Framework, 
  with an additional organisation or subscription identifier (after app name) in global names 
  to make them unique.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming

  Follow standard tagging conventions from  Azure Cloud Adoption Framework.
  https://docs.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-tagging

.EXAMPLE

  az login
  az account set --subscription <subscription id>
  $VerbosePreference = 'Continue'
  ./Deploy-AgentVmss.ps1

.EXAMPLE

  # To run the bicep file directly use:

  az deployment group create `
    --name "agent-vmss-$(Get-Date -Format 'yyyyMMddHHmmss')" `
    --resource-group 'rg-demo-agent-001' `
    --template-file 'agent-main.bicep' `
    --parameters `
        orgId=$("0x$((az account show --query id --output tsv).Substring(0,4))") `
        ulaGlobalId=$((Get-FileHash -InputStream ([IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes((az account show --query id --output tsv))))).Hash.Substring(0, 10)) `
        vnetId=0a `
        subnetId=01 `
        sshPublicKey=$((Get-Content 'agent-ssh.pub' -Raw).Trim()) `
        unsafe=true `
    --output table

#>
[CmdletBinding()]
param(
    ## Purpose prefix
    [string]$Purpose = $ENV:DEPLOY_PURPOSE ?? 'Demo',
    ## Deployment environment, e.g. Prod, Dev, QA, Stage, Test.
    [string]$Environment = $ENV:DEPLOY_ENVIRONMENT ?? 'Dev',
    ## Identifier for the organisation (or subscription) to make global names unique.
    [string]$OrgId = $ENV:DEPLOY_ORGID ?? "0x$((az account show --query id --output tsv).Substring(0,4))",
    ## The Azure region where the resource is deployed.
    [string]$Region = $ENV:DEPLOY_REGION ?? 'australiaeast',
    ## Instance number uniquifier
    [string]$Instance = $ENV:DEPLOY_INSTANCE ?? '001',
    ## Ten character IPv6 Unique Local Address GlobalID to use (default hash of subscription ID)
    [string]$UlaGlobalId = $ENV:DEPLOY_GLOBAL_ID ?? (Get-FileHash -InputStream ([IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes((az account show --query id --output tsv))))).Hash.Substring(0, 10),
    ## Two-hex-char vnet id (00-ff). IPv4 only uses the last hex char. (default 0a)
    [string]$VnetId = $ENV:DEPLOY_VNET_ID ?? ("0a"),
    ## Two-hex-char subnet id (00-ff) inside the vnet. IPv4 only uses the last hex char. (default 01)
    [string]$SubnetId = $ENV:DEPLOY_SUBNET_ID ?? ("01"),
    ## Scale set machine size
    [string]$VmSku = 'Standard_D4s_v6',
    ## Scale set admin user name
    [string]$AdminUsername = 'azureuser',
    ## Path to an SSH public key (OpenSSH format) authorised for the admin user. (default 'agent-ssh.pub')
    [string]$SshPublicKeyPath = $ENV:DEPLOY_SSH_PUBLIC_KEY_PATH ?? (Join-Path $PSScriptRoot 'agent-ssh.pub'),
    ## Default (starting) number of instances in the scale set
    [ValidateRange(0, 1000)]
    [int]$InstanceCount = 0,
    ## Open inbound ICMPv4, ICMPv6, and SSH on the agent subnet NSG. Enabled for this demo; disable for real usage.
    [bool]$Unsafe = $true
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$SubscriptionId = $(az account show --query id --output tsv)
Write-Verbose "Deploying $Purpose agent virtual machine scale set in subscription '$SubscriptionId'"

$sshPublicKey = (Get-Content -LiteralPath $SshPublicKeyPath -Raw).Trim()
$rgName = "rg-${Purpose}-agent-${Instance}".ToLower()
$templateFile = Join-Path $PSScriptRoot 'agent-main.bicep'
$deploymentName = "agent-vmss-$(Get-Date -Format 'yyyyMMddHHmmss')"

Write-Verbose "Starting deployment '$deploymentName' in resource group '$rgName'"
az deployment group create `
    --name $deploymentName `
    --resource-group $rgName `
    --template-file $templateFile `
    --parameters `
        purpose=$Purpose `
        environment=$Environment `
        orgId=$OrgId `
        instance=$Instance `
        ulaGlobalId=$UlaGlobalId `
        vnetId=$VnetId `
        subnetId=$SubnetId `
        vmSku=$VmSku `
        adminUsername=$AdminUsername `
        sshPublicKey=$sshPublicKey `
        instanceCount=$InstanceCount `
        unsafe=$($Unsafe.ToString().ToLower()) `
    --output table

if ($LASTEXITCODE -ne 0) {
    throw "az deployment group create failed with exit code $LASTEXITCODE"
}

Write-Verbose "Deployment complete."
