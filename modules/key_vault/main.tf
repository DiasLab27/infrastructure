resource "azurerm_key_vault" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = var.tenant_id
  sku_name            = "standard"
  tags                = var.tags

  rbac_authorization_enabled = var.rbac_authorization_enabled
  soft_delete_retention_days = var.soft_delete_retention_days
  purge_protection_enabled   = var.purge_protection_enabled

  # Default deny; "AzureServices" is what lets the Databricks control plane through.
  public_network_access_enabled = true
  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
    ip_rules       = var.allowed_ip_ranges
  }
}

# --- Model 1: Azure RBAC ---------------------------------------------------
resource "azurerm_role_assignment" "reader" {
  for_each = var.rbac_authorization_enabled ? var.secrets_reader_principal_ids : {}

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = each.value
}

resource "azurerm_role_assignment" "officer" {
  for_each = var.rbac_authorization_enabled ? var.secrets_officer_principal_ids : {}

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = each.value
}

# --- Model 2: access policies (Databricks secret scope) --------------------
# The policy of the AzureDatabricks application itself is added by Databricks when the
# scope is created. Policies are separate resources so Terraform never removes it.
resource "azurerm_key_vault_access_policy" "reader" {
  for_each = var.rbac_authorization_enabled ? {} : var.secrets_reader_principal_ids

  key_vault_id       = azurerm_key_vault.this.id
  tenant_id          = var.tenant_id
  object_id          = each.value
  secret_permissions = ["Get", "List"]
}

resource "azurerm_key_vault_access_policy" "officer" {
  for_each = var.rbac_authorization_enabled ? {} : var.secrets_officer_principal_ids

  key_vault_id       = azurerm_key_vault.this.id
  tenant_id          = var.tenant_id
  object_id          = each.value
  secret_permissions = ["Get", "List", "Set", "Delete", "Recover", "Backup", "Restore"]
}

resource "azurerm_private_endpoint" "this" {
  name                = "pe-${var.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.name}"
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }
}
