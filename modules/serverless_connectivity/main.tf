resource "databricks_mws_network_connectivity_config" "this" {
  provider = databricks.account
  count    = var.existing_ncc_id == null ? 1 : 0

  name   = var.name
  region = var.location
}

locals {
  ncc_id = var.existing_ncc_id == null ? databricks_mws_network_connectivity_config.this[0].network_connectivity_config_id : var.existing_ncc_id
}

# Each rule creates a PENDING private endpoint request on the Azure resource.
# It carries no traffic until approved: scripts/approve-serverless-endpoints.sh
resource "databricks_mws_ncc_private_endpoint_rule" "this" {
  provider = databricks.account
  for_each = var.private_endpoint_targets

  network_connectivity_config_id = local.ncc_id
  resource_id                    = each.value.resource_id
  group_id                       = each.value.group_id
}

resource "databricks_mws_ncc_binding" "this" {
  provider = databricks.account

  network_connectivity_config_id = local.ncc_id
  workspace_id                   = var.workspace_id
}
