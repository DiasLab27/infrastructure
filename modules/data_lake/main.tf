resource "azurerm_storage_account" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = var.replication_type
  is_hns_enabled           = true # ADLS Gen2: required for atomic renames, cannot be changed later

  # Entra ID only: no account keys, no SAS, no anonymous access
  shared_access_key_enabled        = false
  default_to_oauth_authentication  = true
  local_user_enabled               = false
  allow_nested_items_to_be_public  = false
  cross_tenant_replication_enabled = false

  https_traffic_only_enabled        = true
  min_tls_version                   = "TLS1_2"
  infrastructure_encryption_enabled = true

  # Default deny. "Enabled" keeps the firewall (and its trusted-service exception for the
  # Access Connector and Event Grid) in charge; "Disabled" would ignore the rules below.
  public_network_access = "Enabled"
  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices", "Logging", "Metrics"]
    ip_rules       = var.allowed_ip_ranges
  }

  blob_properties {
    last_access_time_enabled = true

    delete_retention_policy {
      days = var.soft_delete_retention_days
    }
    container_delete_retention_policy {
      days = var.soft_delete_retention_days
    }
  }
}

# Uses the ARM API (storage_account_id), so it works from a runner that is outside the VNet.
resource "azurerm_storage_container" "this" {
  for_each = var.containers

  name                  = each.value
  storage_account_id    = azurerm_storage_account.this.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "this" {
  count = length(var.lifecycle_rules) > 0 ? 1 : 0

  storage_account_id = azurerm_storage_account.this.id

  dynamic "rule" {
    for_each = var.lifecycle_rules
    content {
      name    = rule.key
      enabled = true

      filters {
        blob_types   = ["blockBlob"]
        prefix_match = rule.value.prefixes
      }

      actions {
        base_blob {
          tier_to_cool_after_days_since_modification_greater_than    = rule.value.cool_after_days
          tier_to_cold_after_days_since_modification_greater_than    = rule.value.cold_after_days
          tier_to_archive_after_days_since_modification_greater_than = rule.value.archive_after_days
          delete_after_days_since_modification_greater_than          = rule.value.delete_after_days
        }
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Data access for Unity Catalog (Access Connector managed identity, no secret)
# ---------------------------------------------------------------------------
locals {
  storage_roles = concat(
    ["Storage Blob Data Contributor"],
    var.file_events_enabled ? ["Storage Queue Data Contributor", "Storage Account Contributor"] : [],
  )
}

resource "azurerm_role_assignment" "storage" {
  for_each = toset(local.storage_roles)

  scope                = azurerm_storage_account.this.id
  role_definition_name = each.value
  principal_id         = var.reader_writer_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "event_grid" {
  count = var.file_events_enabled ? 1 : 0

  scope                = var.resource_group_id
  role_definition_name = "EventGrid EventSubscription Contributor"
  principal_id         = var.reader_writer_principal_id
  principal_type       = "ServicePrincipal"
}

# ---------------------------------------------------------------------------
# Private endpoints: dfs (abfss), blob (used by several SDKs), queue (file events)
# ---------------------------------------------------------------------------
resource "azurerm_private_endpoint" "this" {
  for_each = toset(concat(["dfs", "blob"], var.file_events_enabled ? ["queue"] : []))

  name                = "pe-${var.name}-${each.value}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.name}-${each.value}"
    private_connection_resource_id = azurerm_storage_account.this.id
    subresource_names              = [each.value]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_ids[each.value]]
  }
}
