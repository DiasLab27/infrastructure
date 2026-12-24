output "id" {
  description = "Key Vault resource ID."
  value       = azurerm_key_vault.this.id
  depends_on  = [azurerm_role_assignment.reader, azurerm_key_vault_access_policy.reader]
}

output "name" {
  description = "Key Vault name."
  value       = azurerm_key_vault.this.name
}

output "uri" {
  description = "Key Vault URI."
  value       = azurerm_key_vault.this.vault_uri
}
