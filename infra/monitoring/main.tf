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

# ---------------------------------------------------------------------------
# Availability: Azure calls the site from several places every 5 minutes.
# This catches what the agent cannot: when the app or the whole VM is down,
# the agent sends nothing, but this test fails.
# ---------------------------------------------------------------------------

data "azurerm_public_ip" "vm" {
  name                = var.vm_public_ip_name
  resource_group_name = var.vm_resource_group
}

resource "azurerm_application_insights_standard_web_test" "site" {
  name                    = "webtest-brewflow-site"
  resource_group_name     = azurerm_resource_group.monitoring.name
  location                = azurerm_resource_group.monitoring.location
  application_insights_id = azurerm_application_insights.app.id
  description             = "Calls the API through the website every 5 minutes."
  frequency               = 300
  timeout                 = 30
  enabled                 = true
  retry_enabled           = true

  # 3 test locations in Europe (Amsterdam, Dublin, Paris)
  geo_locations = ["emea-nl-ams-azr", "emea-gb-db3-azr", "emea-fr-pra-edge"]

  request {
    # Goes through Nginx, the backend and MySQL: if this answers, the whole app works
    url = "http://${data.azurerm_public_ip.vm.ip_address}:3000/api/products"
  }

  validation_rules {
    expected_status_code = 200
    ssl_check_enabled    = false # the site uses plain HTTP
  }

  # Azure adds a "hidden-link" tag by itself; ignoring tags avoids a change on every plan
  lifecycle {
    ignore_changes = [tags]
  }
}

resource "azurerm_monitor_metric_alert" "site_down" {
  name                = "alert-brewflow-site-down"
  resource_group_name = azurerm_resource_group.monitoring.name
  scopes              = [azurerm_application_insights_standard_web_test.site.id, azurerm_application_insights.app.id]
  description         = "The site does not answer from at least 2 of the 3 test locations."
  severity            = 1
  frequency           = "PT1M"
  window_size         = "PT5M"

  application_insights_web_test_location_availability_criteria {
    web_test_id           = azurerm_application_insights_standard_web_test.site.id
    component_id          = azurerm_application_insights.app.id
    failed_location_count = 2
  }

  action {
    action_group_id = azurerm_monitor_action_group.email.id
  }
}

# ---------------------------------------------------------------------------
# The VM itself: CPU, memory and disk.
# ---------------------------------------------------------------------------

data "azurerm_virtual_machine" "vm" {
  name                = var.vm_name
  resource_group_name = var.vm_resource_group
}

# Total CPU of the VM. Azure measures it from outside, no agent needed.
resource "azurerm_monitor_metric_alert" "vm_cpu" {
  name                = "alert-brewflow-vm-cpu"
  resource_group_name = azurerm_resource_group.monitoring.name
  scopes              = [data.azurerm_virtual_machine.vm.id]
  description         = "VM CPU above 80% on average for 15 minutes."
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.Compute/virtualMachines"
    metric_name      = "Percentage CPU"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = azurerm_monitor_action_group.email.id
  }
}

# Disk usage can only be read from inside the VM: the Azure Monitor Agent
# reads it (with CPU and memory) every minute and sends it to log-brewflow.
# The agent signs in with the VM's managed identity (set in infra/terraform).
resource "azurerm_virtual_machine_extension" "monitor_agent" {
  name                       = "AzureMonitorLinuxAgent"
  virtual_machine_id         = data.azurerm_virtual_machine.vm.id
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = "AzureMonitorLinuxAgent"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
  automatic_upgrade_enabled  = true
}

# What the agent collects, and where it sends it
resource "azurerm_monitor_data_collection_rule" "vm" {
  name                = "dcr-brewflow-vm"
  resource_group_name = azurerm_resource_group.monitoring.name
  location            = azurerm_resource_group.monitoring.location
  kind                = "Linux"

  destinations {
    log_analytics {
      name                  = "logs"
      workspace_resource_id = azurerm_log_analytics_workspace.logs.id
    }
  }

  data_flow {
    streams      = ["Microsoft-Perf"]
    destinations = ["logs"]
  }

  data_sources {
    performance_counter {
      name                          = "vm-perf"
      streams                       = ["Microsoft-Perf"]
      sampling_frequency_in_seconds = 60
      counter_specifiers = [
        "Processor(*)\\% Processor Time",
        "Memory(*)\\% Used Memory",
        "Logical Disk(*)\\% Used Space",
      ]
    }
  }
}

resource "azurerm_monitor_data_collection_rule_association" "vm" {
  name                    = "dcra-brewflow-vm"
  target_resource_id      = data.azurerm_virtual_machine.vm.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.vm.id
}

# Disk of the VM ("/") more than 85% full
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "vm_disk" {
  name                 = "alert-brewflow-vm-disk"
  resource_group_name  = azurerm_resource_group.monitoring.name
  location             = azurerm_resource_group.monitoring.location
  scopes               = [azurerm_log_analytics_workspace.logs.id]
  description          = "The VM disk is more than 85% full."
  severity             = 2
  evaluation_frequency = "PT15M"
  window_duration      = "PT15M"

  criteria {
    query                   = <<-KQL
      Perf
      | where ObjectName == "Logical Disk" and CounterName == "% Used Space" and InstanceName == "/"
      | summarize UsedPercent = avg(CounterValue)
    KQL
    time_aggregation_method = "Maximum"
    metric_measure_column   = "UsedPercent"
    operator                = "GreaterThan"
    threshold               = 85

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  action {
    action_groups = [azurerm_monitor_action_group.email.id]
  }
}
