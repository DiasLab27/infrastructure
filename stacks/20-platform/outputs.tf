# Contract with 30-workspace. Changing an output here means changing its consumer.
output "resource_group_name" {
  description = "Resource group of the environment."
  value       = azurerm_resource_group.this.name
}

output "workspace" {
  description = "Databricks workspace identifiers."
  value = {
    url          = module.databricks_workspace.url
    workspace_id = module.databricks_workspace.workspace_id
    resource_id  = module.databricks_workspace.id
  }
}

output "data_lake" {
  description = "Data lake identifiers and abfss:// URLs."
  value = {
    storage_account_id   = module.data_lake.storage_account_id
    storage_account_name = module.data_lake.storage_account_name
    container_urls       = module.data_lake.container_urls
    access_connector_id  = azurerm_databricks_access_connector.lake.id
    file_events_enabled  = var.data_lake.file_events_enabled
  }
}

output "key_vault" {
  description = "Key Vault identifiers and Databricks integration mode."
  value = {
    id                  = module.key_vault.id
    name                = module.key_vault.name
    uri                 = module.key_vault.uri
    integration         = var.key_vault.integration
    access_connector_id = one(azurerm_databricks_access_connector.key_vault[*].id)
  }
}

output "egress_public_ip" {
  description = "Outbound IP of classic clusters (null with a hub firewall or an existing network)."
  value       = one(module.network[*].egress_public_ip)
}

output "log_analytics_workspace_id" {
  description = "Log Analytics workspace of the environment."
  value       = module.monitoring.log_analytics_workspace_id
}
