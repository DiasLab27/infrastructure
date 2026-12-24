data "azurerm_client_config" "current" {}

locals {
  prefix = "${var.project}-${var.environment}"
  suffix = coalesce(var.unique_suffix, substr(sha1("${var.subscription_id}-${local.prefix}"), 0, 4))

  tags = merge(var.extra_tags, {
    Project            = var.project
    Environment        = var.environment
    Owner              = var.owner
    CostCenter         = var.cost_center
    DataClassification = var.data_classification
    ManagedBy          = "terraform"
  })

  containers   = setunion(var.data_lake.containers, ["unity-catalog"])
  delete_locks = coalesce(var.delete_locks_enabled, var.is_production)
  network      = var.existing_network != null ? var.existing_network : module.network[0].network

  # The Databricks zone is needed as soon as one workspace private endpoint exists.
  workspace_private_endpoints = var.workspace.private_link_enabled || var.workspace.browser_authentication_endpoint_enabled

  private_dns_zones = merge(
    {
      dfs   = "privatelink.dfs.core.windows.net"
      blob  = "privatelink.blob.core.windows.net"
      vault = "privatelink.vaultcore.azure.net"
    },
    var.data_lake.file_events_enabled ? { queue = "privatelink.queue.core.windows.net" } : {},
    local.workspace_private_endpoints ? { databricks = "privatelink.azuredatabricks.net" } : {},
  )
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.prefix}"
  location = var.location
  tags     = local.tags
}

module "network" {
  source = "../../modules/network"
  count  = var.existing_network == null ? 1 : 0

  name_prefix            = local.prefix
  resource_group_name    = azurerm_resource_group.this.name
  location               = var.location
  address_space          = var.network.address_space
  subnet_cidrs           = var.network.subnet_cidrs
  dns_servers            = var.network.dns_servers
  egress_mode            = var.network.egress_mode
  firewall_private_ip    = var.network.firewall_private_ip
  hub_virtual_network_id = var.network.hub_virtual_network_id
  tags                   = local.tags
}

module "private_dns" {
  source = "../../modules/private_dns"

  zones               = local.private_dns_zones
  existing_zone_ids   = var.existing_private_dns_zone_ids
  resource_group_name = azurerm_resource_group.this.name
  virtual_network_id  = local.network.vnet_id
  tags                = local.tags
}

# ---------------------------------------------------------------------------
# Identities used by Databricks. Two connectors, so the identity that reads
# secrets has no access to data, and the reverse.
# ---------------------------------------------------------------------------
resource "azurerm_databricks_access_connector" "lake" {
  name                = "ac-${local.prefix}-lake"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  tags                = local.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_databricks_access_connector" "key_vault" {
  count = var.key_vault.integration == "unity_catalog" ? 1 : 0

  name                = "ac-${local.prefix}-kv"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  tags                = local.tags

  identity {
    type = "SystemAssigned"
  }
}

module "data_lake" {
  source = "../../modules/data_lake"

  name                       = "st${var.project}${var.environment}${local.suffix}"
  resource_group_name        = azurerm_resource_group.this.name
  resource_group_id          = azurerm_resource_group.this.id
  location                   = var.location
  replication_type           = var.data_lake.replication_type
  containers                 = local.containers
  soft_delete_retention_days = var.data_lake.soft_delete_retention_days
  allowed_ip_ranges          = var.data_lake.allowed_ip_ranges
  lifecycle_rules            = var.data_lake.lifecycle_rules
  file_events_enabled        = var.data_lake.file_events_enabled
  reader_writer_principal_id = azurerm_databricks_access_connector.lake.identity[0].principal_id
  private_endpoint_subnet_id = local.network.private_endpoint_subnet_id
  private_dns_zone_ids       = module.private_dns.zone_ids
  tags                       = local.tags
}

module "key_vault" {
  source = "../../modules/key_vault"

  name                          = "kv${var.project}${var.environment}${local.suffix}"
  resource_group_name           = azurerm_resource_group.this.name
  location                      = var.location
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  rbac_authorization_enabled    = var.key_vault.integration != "secret_scope"
  purge_protection_enabled      = var.key_vault.purge_protection_enabled
  allowed_ip_ranges             = var.key_vault.allowed_ip_ranges
  secrets_reader_principal_ids  = var.key_vault.integration == "unity_catalog" ? { databricks = azurerm_databricks_access_connector.key_vault[0].identity[0].principal_id } : {}
  secrets_officer_principal_ids = var.key_vault.secrets_officer_principal_ids
  private_endpoint_subnet_id    = local.network.private_endpoint_subnet_id
  private_dns_zone_id           = module.private_dns.zone_ids["vault"]
  tags                          = local.tags
}

module "databricks_workspace" {
  source = "../../modules/databricks_workspace"

  name                                    = "dbw-${local.prefix}"
  resource_group_name                     = azurerm_resource_group.this.name
  managed_resource_group_name             = "rg-${local.prefix}-dbx-managed"
  location                                = var.location
  network                                 = local.network
  public_network_access_enabled           = var.workspace.public_network_access_enabled
  private_link_enabled                    = var.workspace.private_link_enabled
  browser_authentication_endpoint_enabled = var.workspace.browser_authentication_endpoint_enabled
  compliance_security_profile_standards   = var.workspace.compliance_security_profile_standards
  private_dns_zone_id                     = lookup(module.private_dns.zone_ids, "databricks", null)
  tags                                    = local.tags
}

module "monitoring" {
  source = "../../modules/monitoring"

  name_prefix                 = local.prefix
  resource_group_name         = azurerm_resource_group.this.name
  resource_group_id           = azurerm_resource_group.this.id
  subscription_id             = var.subscription_id
  location                    = var.location
  log_analytics_workspace_id  = var.monitoring.log_analytics_workspace_id
  log_retention_days          = var.monitoring.log_retention_days
  alert_emails                = var.monitoring.alert_emails
  monthly_budget              = var.monitoring.monthly_budget
  budget_resource_group_names = [azurerm_resource_group.this.name, module.databricks_workspace.managed_resource_group_name]
  tags                        = local.tags

  diagnostic_targets = {
    databricks = {
      resource_id = module.databricks_workspace.id
      categories  = ["accounts", "clusters", "jobs", "notebook", "secrets", "sqlPermissions", "unityCatalog", "workspace"]
    }
    key_vault = {
      resource_id     = module.key_vault.id
      category_groups = ["audit"]
    }
    data_lake = {
      # Data plane operations are logged at service level, not on the account.
      # Reads are left out: Spark makes them very voluminous. Unity Catalog audits table access.
      resource_id = "${module.data_lake.storage_account_id}/blobServices/default"
      categories  = ["StorageWrite", "StorageDelete"]
    }
  }
}

# Locks stop everybody, including Owners and Terraform, until they are removed.
resource "azurerm_management_lock" "critical" {
  for_each = local.delete_locks ? {
    storage   = module.data_lake.storage_account_id
    key-vault = module.key_vault.id
    workspace = module.databricks_workspace.id
  } : {}

  name       = "lock-${local.prefix}-${each.key}"
  scope      = each.value
  lock_level = "CanNotDelete"
  notes      = "Set by Terraform (delete_locks_enabled)."
}
