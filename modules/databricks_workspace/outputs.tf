output "id" {
  description = "Azure resource ID of the workspace."
  value       = azurerm_databricks_workspace.this.id
  depends_on  = [azurerm_private_endpoint.this]
}

output "workspace_id" {
  description = "Numeric Databricks workspace ID."
  value       = azurerm_databricks_workspace.this.workspace_id
}

output "url" {
  description = "Workspace URL, with scheme."
  value       = "https://${azurerm_databricks_workspace.this.workspace_url}"
  depends_on  = [azurerm_private_endpoint.this]
}

output "managed_resource_group_name" {
  description = "Managed resource group name."
  value       = azurerm_databricks_workspace.this.managed_resource_group_name
}
