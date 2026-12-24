resource "azurerm_log_analytics_workspace" "this" {
  count = var.log_analytics_workspace_id == null ? 1 : 0

  name                = "log-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = var.tags
}

locals {
  log_analytics_workspace_id = var.log_analytics_workspace_id == null ? azurerm_log_analytics_workspace.this[0].id : var.log_analytics_workspace_id
  has_recipients             = length(var.alert_emails) > 0
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  for_each = var.diagnostic_targets

  name                       = "diag-to-log-analytics"
  target_resource_id         = each.value.resource_id
  log_analytics_workspace_id = local.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = each.value.category_groups
    content {
      category_group = enabled_log.value
    }
  }

  dynamic "enabled_log" {
    for_each = each.value.categories
    content {
      category = enabled_log.value
    }
  }
}

resource "azurerm_monitor_action_group" "this" {
  count = local.has_recipients ? 1 : 0

  name                = "ag-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  short_name          = "lakehouse"
  tags                = var.tags

  dynamic "email_receiver" {
    for_each = toset(var.alert_emails)
    content {
      name                    = email_receiver.value
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

# Someone deleted (or tried to delete) a stateful resource
resource "azurerm_monitor_activity_log_alert" "deletion" {
  for_each = local.has_recipients ? {
    storage    = "Microsoft.Storage/storageAccounts/delete"
    key-vault  = "Microsoft.KeyVault/vaults/delete"
    databricks = "Microsoft.Databricks/workspaces/delete"
  } : {}

  name                = "alert-${var.name_prefix}-delete-${each.key}"
  resource_group_name = var.resource_group_name
  location            = "global"
  scopes              = [var.resource_group_id]
  description         = "Deletion of a critical lakehouse resource (${each.value})."
  tags                = var.tags

  criteria {
    category       = "Administrative"
    operation_name = each.value
  }

  action {
    action_group_id = azurerm_monitor_action_group.this[0].id
  }
}

resource "azurerm_consumption_budget_subscription" "this" {
  count = var.monthly_budget == null ? 0 : 1

  name            = "budget-${var.name_prefix}"
  subscription_id = "/subscriptions/${var.subscription_id}"
  amount          = var.monthly_budget
  time_grain      = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", plantimestamp())
  }

  filter {
    dimension {
      name   = "ResourceGroupName"
      values = var.budget_resource_group_names
    }
  }

  notification {
    operator       = "GreaterThan"
    threshold      = 80
    threshold_type = "Actual"
    contact_emails = var.alert_emails
  }

  notification {
    operator       = "GreaterThan"
    threshold      = 100
    threshold_type = "Forecasted"
    contact_emails = var.alert_emails
  }

  lifecycle {
    ignore_changes = [time_period] # the start date only matters at creation
  }
}
