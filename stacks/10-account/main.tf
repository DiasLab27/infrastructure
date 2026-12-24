# Run once per region by a Databricks account admin. Environments share this layer.

resource "databricks_metastore" "this" {
  count = var.create_metastore ? 1 : 0

  name   = coalesce(var.metastore_name, "metastore-${var.location}")
  region = var.location
  owner  = databricks_group.metastore_admins[0].display_name

  # No storage_root: each catalog has its own location, so environments never share storage.

  lifecycle {
    prevent_destroy = true
  }
}

resource "databricks_group" "metastore_admins" {
  count = var.create_metastore ? 1 : 0

  display_name = "metastore-admins-${var.location}"
}

resource "databricks_group_member" "metastore_admins" {
  for_each = var.create_metastore ? var.infra_service_principals : {}

  group_id  = databricks_group.metastore_admins[0].id
  member_id = databricks_service_principal.this["infra-${each.key}"].id
}

resource "databricks_service_principal" "this" {
  for_each = merge(
    { for name, id in var.infra_service_principals : "infra-${name}" => id },
    { for name, id in var.data_service_principals : "data-${name}" => id },
  )

  application_id = each.value
  display_name   = each.key
  force          = true # adopt it if Entra synchronisation already created it
}

resource "databricks_group" "entra" {
  for_each = var.entra_groups

  display_name = each.key
  external_id  = each.value # Entra object ID: links the group to its Entra membership
  force        = true
}
