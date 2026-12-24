mock_provider "azurerm" {}

variables {
  name                       = "stdemo"
  resource_group_name        = "rg"
  resource_group_id          = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg"
  location                   = "westeurope"
  containers                 = ["bronze"]
  reader_writer_principal_id = "33333333-3333-3333-3333-333333333333"
  private_endpoint_subnet_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v/subnets/pe"
  private_dns_zone_ids = {
    dfs   = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/dfs"
    blob  = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/blob"
    queue = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/queue"
  }
}

run "closed_by_default" {
  command = plan
  assert {
    condition     = azurerm_storage_account.this.network_rules[0].default_action == "Deny"
    error_message = "The storage firewall must deny by default."
  }
  assert {
    condition     = !azurerm_storage_account.this.shared_access_key_enabled && !azurerm_storage_account.this.allow_nested_items_to_be_public
    error_message = "Account keys and anonymous access must be disabled."
  }
  assert {
    condition     = azurerm_storage_account.this.is_hns_enabled && azurerm_storage_account.this.min_tls_version == "TLS1_2"
    error_message = "ADLS Gen2 with TLS 1.2 is required."
  }
  assert {
    condition     = !coalesce(azurerm_storage_account.this.blob_properties[0].versioning_enabled, false) && !coalesce(azurerm_storage_account.this.blob_properties[0].change_feed_enabled, false)
    error_message = "Versioning and change feed are not supported with a hierarchical namespace."
  }
  assert {
    condition     = toset(keys(azurerm_private_endpoint.this)) == toset(["dfs", "blob", "queue"])
    error_message = "dfs, blob and queue private endpoints are expected."
  }
}

run "without_file_events_fewer_roles" {
  command = plan
  variables {
    file_events_enabled = false
  }
  assert {
    condition     = keys(azurerm_role_assignment.storage) == ["Storage Blob Data Contributor"] && length(azurerm_role_assignment.event_grid) == 0
    error_message = "Only the data role is needed without file events."
  }
}
