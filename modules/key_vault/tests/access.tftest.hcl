mock_provider "azurerm" {}

variables {
  name                         = "kvdemo"
  resource_group_name          = "rg"
  location                     = "westeurope"
  tenant_id                    = "22222222-2222-2222-2222-222222222222"
  secrets_reader_principal_ids = { databricks = "33333333-3333-3333-3333-333333333333" }
  private_endpoint_subnet_id   = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v/subnets/pe"
  private_dns_zone_id          = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/kv"
}

run "rbac_by_default" {
  command = plan
  assert {
    condition     = azurerm_key_vault.this.network_acls[0].default_action == "Deny" && azurerm_key_vault.this.purge_protection_enabled
    error_message = "The vault must be closed and purge-protected."
  }
  assert {
    condition     = length(azurerm_role_assignment.reader) == 1 && length(azurerm_key_vault_access_policy.reader) == 0
    error_message = "RBAC mode must not create access policies."
  }
}

run "access_policies_for_secret_scopes" {
  command = plan
  variables {
    rbac_authorization_enabled = false
  }
  assert {
    condition     = length(azurerm_role_assignment.reader) == 0 && length(azurerm_key_vault_access_policy.reader) == 1
    error_message = "Access-policy mode must not create role assignments."
  }
}
