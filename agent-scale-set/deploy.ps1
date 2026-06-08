#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Deploys the Azure DevOps agent VMSS (dual-stack vnet + Linux VMSS).

.DESCRIPTION
    Computes the deterministic UlaGlobalId from SHA256 of the current
    subscription id (per AGENTS.md), derives IPv4 and IPv6 prefixes, and
    runs an idempotent `az deployment group create` against agent-main.bicep.

    The resource group is NOT created here - run the snippet in
    ../README.md first.

    After the deployment finishes, register the scale set as an agent pool
    in Azure DevOps:
        Project Settings -> Agent pools -> New -> Azure VM scale set ->
        pick the `vmss-ado-agents` resource.

.NOTES
    Requires: Azure CLI (logged in to the target subscription), PowerShell 7+.
    Idempotent: re-running produces no changes.

.EXAMPLE
    ./deploy.ps1 -Verbose

.EXAMPLE
    ./deploy.ps1 -ResourceGroup rg-devops-agents-001 -InstanceCount 2
#>
[CmdletBinding()]
param(
    [string]$ResourceGroup = 'rg-devops-agents-001',
    [string]$Location = 'australiaeast',
    [string]$SshPublicKeyPath = "$HOME/.ssh/id_ed25519.pub",
    [ValidateRange(0, 1000)]
    [int]$InstanceCount = 0,
    [string]$VmSku = 'Standard_D4ds_v5',
    [string]$AdminUsername = 'azureuser',
    [ValidatePattern('^[0-9a-fA-F]{2}$')]
    [string]$VnetId = '01'
)

$ErrorActionPreference = 'Stop'

Write-Verbose "Querying current Azure subscription id"
$subscriptionId = az account show --query id -o tsv
if (-not $subscriptionId) {
    throw "Could not read subscription id from 'az account show'. Run 'az login' first."
}
Write-Verbose "Subscription id: $subscriptionId"

Write-Verbose "Computing UlaGlobalId = first 10 hex of SHA256(subscription id)"
$sha = [System.Security.Cryptography.SHA256]::Create()
try {
    $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($subscriptionId))
} finally {
    $sha.Dispose()
}
$hashHex = -join ($hashBytes | ForEach-Object { $_.ToString('x2') })
$ulaHex = $hashHex.Substring(0, 10)   # gg gggg gggg (10 hex chars = 40 bits)
$gg = $ulaHex.Substring(0, 2)
$g1 = $ulaHex.Substring(2, 4)
$g2 = $ulaHex.Substring(6, 4)
$orgId = $hashHex.Substring(0, 4)
$ggDec = [Convert]::ToInt32($gg, 16)
$vnetIdDec = [Convert]::ToInt32($VnetId, 16)
Write-Verbose "UlaGlobalId: $gg`:$g1`:$g2  (gg decimal = $ggDec)"
Write-Verbose "OrgId suffix: 0x$orgId"
Write-Verbose "VnetId: $VnetId (decimal $vnetIdDec)"

# Vnet prefixes per AGENTS.md
$addressPrefixV4 = "10.$ggDec.$vnetIdDec.0/24"
$addressPrefixV6 = "fd${gg}:${g1}:${g2}:${VnetId}00::/56"

# Subnet ss = 01 for the single agent subnet in this vnet
$subnetIdHex = '01'
$subnetPrefixV4 = "10.$ggDec.$vnetIdDec.0/27"
$subnetPrefixV6 = "fd${gg}:${g1}:${g2}:${VnetId}${subnetIdHex}::/64"

Write-Verbose "IPv4 vnet:   $addressPrefixV4"
Write-Verbose "IPv6 vnet:   $addressPrefixV6"
Write-Verbose "IPv4 subnet: $subnetPrefixV4"
Write-Verbose "IPv6 subnet: $subnetPrefixV6"

Write-Verbose "Reading SSH public key from $SshPublicKeyPath"
if (-not (Test-Path -LiteralPath $SshPublicKeyPath)) {
    throw "SSH public key not found at '$SshPublicKeyPath'. Generate one with 'ssh-keygen -t ed25519' or pass -SshPublicKeyPath."
}
$sshPublicKey = (Get-Content -LiteralPath $SshPublicKeyPath -Raw).Trim()

Write-Verbose "Verifying resource group '$ResourceGroup' exists"
$rgExists = az group exists --name $ResourceGroup
if ($rgExists -ne 'true') {
    throw "Resource group '$ResourceGroup' does not exist. Create it first (see ../README.md)."
}

$templateFile = Join-Path $PSScriptRoot 'agent-main.bicep'
$deploymentName = "ado-agents-$(Get-Date -Format 'yyyyMMddHHmmss')"

Write-Verbose "Starting deployment '$deploymentName' against '$ResourceGroup'"
az deployment group create `
    --name $deploymentName `
    --resource-group $ResourceGroup `
    --template-file $templateFile `
    --parameters `
        location=$Location `
        orgId=$orgId `
        addressPrefixV4=$addressPrefixV4 `
        addressPrefixV6=$addressPrefixV6 `
        subnetPrefixV4=$subnetPrefixV4 `
        subnetPrefixV6=$subnetPrefixV6 `
        adminUsername=$AdminUsername `
        sshPublicKey="$sshPublicKey" `
        instanceCount=$InstanceCount `
        vmSku=$VmSku `
    --output table

if ($LASTEXITCODE -ne 0) {
    throw "az deployment group create failed with exit code $LASTEXITCODE"
}

Write-Verbose "Deployment complete. Next step: register the VMSS as an ADO agent pool (see comment-based help)."
