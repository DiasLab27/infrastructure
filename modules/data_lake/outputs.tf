# depends_on: consumers (external locations) must not be created before the role
# assignments exist, otherwise their validation fails with a 403.
output "storage_account_id" {
  description = "Storage account resource ID."
  value       = azurerm_storage_account.this.id
  depends_on  = [azurerm_role_assignment.storage, azurerm_role_assignment.event_grid]
}

output "storage_account_name" {
  description = "Storage account name."
  value       = azurerm_storage_account.this.name
  depends_on  = [azurerm_role_assignment.storage, azurerm_role_assignment.event_grid]
}

output "container_urls" {
  description = "Container name => abfss:// URL."
  value       = { for name, c in azurerm_storage_container.this : name => "abfss://${c.name}@${azurerm_storage_account.this.name}.dfs.core.windows.net/" }
}
