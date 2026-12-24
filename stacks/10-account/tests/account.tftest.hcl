mock_provider "databricks" {}

variables {
  databricks_account_id    = "44444444-4444-4444-4444-444444444444"
  location                 = "westeurope"
  entra_groups             = { engineers = "33333333-3333-3333-3333-333333333333" }
  infra_service_principals = { dev = "55555555-5555-5555-5555-555555555555" }
}

run "existing_metastore_by_default" {
  command = plan
  assert {
    condition     = length(databricks_metastore.this) == 0 && output.metastore_id == null
    error_message = "No metastore must be created by default."
  }
  assert {
    condition     = databricks_group.entra["engineers"].external_id == "33333333-3333-3333-3333-333333333333"
    error_message = "Groups must be linked to Entra ID."
  }
}

run "new_metastore" {
  command = plan
  variables {
    create_metastore = true
  }
  assert {
    condition     = databricks_metastore.this[0].storage_root == null && length(databricks_group_member.metastore_admins) == 1
    error_message = "The metastore must have no shared storage and be administered by the infra identity."
  }
}
