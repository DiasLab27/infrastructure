mock_provider "databricks" {}

variables {
  name_prefix         = "demo-dev"
  access_connector_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Databricks/accessConnectors/ac"
  container_urls = {
    bronze          = "abfss://bronze@stdemo.dfs.core.windows.net/"
    "unity-catalog" = "abfss://unity-catalog@stdemo.dfs.core.windows.net/"
  }
  catalogs = {
    demo = {
      grants  = { engineers = ["USE_CATALOG"] }
      schemas = { bronze = { managed_container = "bronze", volumes = { landing = { container = "bronze", path = "raw" } } } }
    }
  }
}

run "isolated_from_other_environments" {
  command = plan
  assert {
    condition     = databricks_catalog.this["demo"].isolation_mode == "ISOLATED" && databricks_storage_credential.lake.isolation_mode == "ISOLATION_MODE_ISOLATED" && alltrue([for l in databricks_external_location.this : l.isolation_mode == "ISOLATION_MODE_ISOLATED"])
    error_message = "Catalogs, credentials and locations must be bound to this workspace only."
  }
  assert {
    condition     = databricks_catalog.this["demo"].storage_root == "abfss://unity-catalog@stdemo.dfs.core.windows.net/demo" && databricks_schema.this["demo.bronze"].storage_root == "abfss://bronze@stdemo.dfs.core.windows.net/managed/demo/bronze"
    error_message = "Unexpected managed storage location."
  }
  assert {
    condition     = databricks_volume.this["demo.bronze.landing"].storage_location == "abfss://bronze@stdemo.dfs.core.windows.net/raw" && !databricks_catalog.this["demo"].force_destroy
    error_message = "Unexpected volume location, or catalog destroyable by default."
  }
  assert {
    condition     = length(databricks_grants.catalog["demo"].grant) == 1
    error_message = "Only the declared principal must have access."
  }
}

run "deployer_gets_build_rights" {
  command = plan
  variables {
    deployer_application_id = "55555555-5555-5555-5555-555555555555"
  }
  assert {
    condition     = length(databricks_grants.catalog["demo"].grant) == 2 && length(databricks_grants.external_location) == 2
    error_message = "The deployer must be added to the declared grants."
  }
}

run "rejects_half_defined_volume" {
  command = plan
  variables {
    catalogs = { demo = { schemas = { bronze = { volumes = { landing = { container = "bronze" } } } } } }
  }
  expect_failures = [var.catalogs]
}
