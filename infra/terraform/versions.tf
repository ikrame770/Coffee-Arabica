terraform {
  required_version = ">= 1.5.0"

  # State is stored in Azure so GitHub Actions and your computer share it.
  # The storage account name is passed at init time (see docs/TERRAFORM_CI.md):
  #   terraform init -backend-config="storage_account_name=<name>"
  backend "azurerm" {
    resource_group_name = "rg-brewflow-tfstate"
    container_name      = "tfstate"
    key                 = "vm.tfstate"
  }

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}

  # Required by azurerm 4.x. Set via variable or the ARM_SUBSCRIPTION_ID env var.
  subscription_id = var.subscription_id
}
