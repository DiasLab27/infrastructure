locals {
  prefix = "${var.project}-${var.environment}"

  # Same keys as the Azure tags, so Azure costs and system.billing.usage can be joined.
  tags = merge(var.extra_tags, {
    Project            = var.project
    Environment        = var.environment
    Owner              = var.owner
    CostCenter         = var.cost_center
    DataClassification = var.data_classification
  })

  integration = local.platform.key_vault.integration
}

resource "databricks_metastore_assignment" "this" {
  provider = databricks.account
  count    = var.metastore_id == null ? 0 : 1

  metastore_id = var.metastore_id
  workspace_id = local.platform.workspace.workspace_id
}

module "serverless_connectivity" {
  source = "../../modules/serverless_connectivity"
  count  = var.serverless_private_connectivity.enabled ? 1 : 0

  providers = {
    databricks.account = databricks.account
  }

  name            = "ncc-${local.prefix}"
  location        = var.location
  workspace_id    = local.platform.workspace.workspace_id
  existing_ncc_id = var.serverless_private_connectivity.existing_ncc_id

  private_endpoint_targets = {
    dfs  = { resource_id = local.platform.data_lake.storage_account_id, group_id = "dfs" }
    blob = { resource_id = local.platform.data_lake.storage_account_id, group_id = "blob" }
  }
}

module "workspace_config" {
  source = "../../modules/workspace_config"

  admin_groups                      = var.admin_groups
  user_groups                       = var.user_groups
  service_principal_application_ids = var.data_deployer_application_id == null ? {} : { data-deployer = var.data_deployer_application_id }
  disable_legacy_features           = var.disable_legacy_features
  workspace_conf                    = var.workspace_conf
  ip_access_list                    = var.ip_access_list
  system_schemas                    = var.system_schemas
  cluster_policies = merge(var.cluster_policies, {
    job_service_principal = var.data_deployer_application_id == null ? [] : [var.data_deployer_application_id]
  })
  extra_cluster_policies = var.extra_cluster_policies
  sql_warehouses         = var.sql_warehouses
  tags                   = local.tags

  secret_scope = local.integration != "secret_scope" ? null : {
    name          = var.secret_scope_name
    key_vault_id  = local.platform.key_vault.id
    key_vault_uri = local.platform.key_vault.uri
    reader_groups = var.secret_reader_groups
  }

  depends_on = [databricks_metastore_assignment.this]
}

module "unity_catalog" {
  source = "../../modules/unity_catalog"

  name_prefix              = local.prefix
  access_connector_id      = local.platform.data_lake.access_connector_id
  container_urls           = local.platform.data_lake.container_urls
  file_events_enabled      = local.platform.data_lake.file_events_enabled
  catalogs                 = var.catalogs
  external_location_grants = var.external_location_grants
  deployer_application_id  = var.data_deployer_application_id
  force_destroy            = !var.is_production

  key_vault = local.integration != "unity_catalog" ? null : {
    vault_name          = local.platform.key_vault.name
    access_connector_id = local.platform.key_vault.access_connector_id
    secrets_schema = var.secrets_schema == null ? null : {
      catalog = var.secrets_schema.catalog
      name    = var.secrets_schema.name
      readers = var.secret_reader_groups
    }
  }

  depends_on = [databricks_metastore_assignment.this, module.workspace_config]
}

check "serverless_can_reach_the_lake" {
  assert {
    condition     = var.serverless_private_connectivity.enabled || alltrue([for w in values(var.sql_warehouses) : !try(w.serverless, true)])
    error_message = "A serverless SQL warehouse is declared while serverless_private_connectivity is disabled: the storage firewall will reject its queries."
  }
}
