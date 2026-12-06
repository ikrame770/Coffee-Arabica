# Azure monitoring for BrewFlow. Separate state from infra/terraform, so it never touches the VM.
terraform {
  required_version = ">= 1.5.0"

  # State is stored in Azure so GitHub Actions and your computer share it.
  # The storage account name is passed at init time (see docs/TERRAFORM_CI.md):
  #   terraform init -backend-config="storage_account_name=<name>"
  backend "azurerm" {
    resource_group_name = "rg-brewflow-tfstate"
    container_name      = "tfstate"
    key                 = "monitoring.tfstate"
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
  subscription_id = var.subscription_id
}

resource "azurerm_resource_group" "monitoring" {
  name     = "rg-brewflow-monitoring"
  location = var.location
}

resource "azurerm_log_analytics_workspace" "logs" {
  name                = "log-brewflow"
  location            = azurerm_resource_group.monitoring.location
  resource_group_name = azurerm_resource_group.monitoring.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.15 # stops ingestion for the day, to limit costs
}

resource "azurerm_application_insights" "app" {
  name                = "appi-brewflow"
  location            = azurerm_resource_group.monitoring.location
  resource_group_name = azurerm_resource_group.monitoring.name
  workspace_id        = azurerm_log_analytics_workspace.logs.id
  application_type    = "java"
}

resource "azurerm_monitor_action_group" "email" {
  name                = "ag-brewflow"
  resource_group_name = azurerm_resource_group.monitoring.name
  short_name          = "brewflow"

  email_receiver {
    name          = "owner"
    email_address = var.alert_email
  }
}

resource "azurerm_monitor_metric_alert" "failed_requests" {
  name                = "alert-brewflow-failed-requests"
  resource_group_name = azurerm_resource_group.monitoring.name
  scopes              = [azurerm_application_insights.app.id]
  description         = "More than 5 failed requests in 5 minutes."
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "requests/failed"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = 5
  }

  action {
    action_group_id = azurerm_monitor_action_group.email.id
  }
}
