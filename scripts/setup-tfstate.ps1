# One-time setup for automated Terraform (run once, from the project root, after `az login`).
#
# Creates:
#   1. a resource group + storage account + container that hold the Terraform state
#   2. a service principal that GitHub Actions uses to log in to Azure
#
# It prints the values to put in GitHub (Settings > Secrets and variables > Actions).
# Copy the secret values straight into GitHub and do not paste them anywhere else.

param(
    [string]$ResourceGroup = "rg-brewflow-tfstate",
    [string]$Location = "francecentral",
    [string]$Container = "tfstate",
    [string]$ServicePrincipal = "sp-brewflow-github"
)

$ErrorActionPreference = "Stop"

$subscriptionId = az account show --query id -o tsv
$tenantId = az account show --query tenantId -o tsv
Write-Host "Subscription: $subscriptionId"

# Storage account names are global, 3-24 lowercase letters and digits
$suffix = -join ((97..122) + (48..57) | Get-Random -Count 6 | ForEach-Object { [char]$_ })
$storageAccount = "stbrewflowtf$suffix"

az group create --name $ResourceGroup --location $Location --output none
az storage account create `
    --name $storageAccount `
    --resource-group $ResourceGroup `
    --location $Location `
    --sku Standard_LRS `
    --min-tls-version TLS1_2 `
    --allow-blob-public-access false `
    --output none

$key = az storage account keys list --resource-group $ResourceGroup --account-name $storageAccount --query "[0].value" -o tsv
az storage container create --name $Container --account-name $storageAccount --account-key $key --output none

# Service principal for GitHub Actions: Contributor on this subscription only
$sp = az ad sp create-for-rbac `
    --name $ServicePrincipal `
    --role Contributor `
    --scopes "/subscriptions/$subscriptionId" | ConvertFrom-Json

Write-Host ""
Write-Host "=== GitHub repository variables (not secret) ==="
Write-Host "TFSTATE_STORAGE_ACCOUNT = $storageAccount"
Write-Host "AZURE_SUBSCRIPTION_ID   = $subscriptionId"
Write-Host "AZURE_TENANT_ID         = $tenantId"
Write-Host "AZURE_CLIENT_ID         = $($sp.appId)"
Write-Host ""
Write-Host "=== GitHub repository secret ==="
Write-Host "AZURE_CLIENT_SECRET     = $($sp.password)"
Write-Host ""
Write-Host "Next: move your existing local state to Azure, see docs/TERRAFORM_CI.md"
